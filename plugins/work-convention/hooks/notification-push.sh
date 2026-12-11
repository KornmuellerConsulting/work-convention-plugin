#!/usr/bin/env bash
# =============================================================================
# notification-push.sh — Notification + PreToolUse (MCP) (v2.2, v2.10.5 verzögert)
#
# Wartet eine Session auf ihren Menschen, geht ein Push aufs Handy des
# Operators (ntfy über notify.sh). Seit v2.10.5 (PLUGIN-039) nicht mehr sofort,
# sondern erst, wenn sie nach WC_WARTEN_SEK (Standard 300 s) noch wartet.
#
# Zwei Auslöser:
#   Notification (permission_prompt, idle_prompt, elicitation_dialog …):
#     wartet noch, wenn das Transkript seit dem Ereignis (plus WC_WARTEN_GNADE,
#     Standard 10 s) nicht mehr geschrieben wurde.
#   PreToolUse auf MCP-Werkzeuge und AskUserQuestion: Die App fragt bei manchen
#     MCP-Werkzeugen (z. B. Claude_Browser preview_start) selbst um Freigabe.
#     Claude Code sieht dann nur einen laufenden Aufruf, ein Notification-
#     Ereignis kommt nie (so MACP-007 am 11.12.2026: 173 min im Bypass-Modus).
#     Wartet noch, wenn zu einer der offenen tool_use_ids (höchstens 20 je
#     Session) nach der Wartezeit kein tool_result im Transkript steht – bei
#     Subagenten in <transkript>/subagents/agent-<agent_id>.jsonl.
#     Ausgenommen: *__build (darf lange laufen).
#
# Je Session höchstens ein abgekoppelter Prüfer: Start nur mit der Sperre
# warten-<session>.lock (mkdir, atomar; Halter per PID + Kommandozeile geprüft,
# eine wiederverwendete PID zählt nicht). Ein neues Ereignis ersetzt den Marker
# warten-<session> (atomar per mv); der Prüfer wartet dann bis „neuer
# Zeitpunkt + Wartezeit“. Gepusht wird nur, wenn der Prüfer genau diesen Marker
# per mv übernommen hat – genau ein Push je Wartefall.
# Schweigt ohne jq, bei anderen Ereignissen, push_wenn_wartet = false,
# auth_success und ohne ntfy-Topic (notify.sh). Blockt nie (exit 0; in
# hooks.json zusätzlich „|| true“), schreibt nichts in den Kontext, erteilt nie etwas.
# =============================================================================
set -uo pipefail

case "${CLAUDE_PLUGIN_OPTION_PUSH_WENN_WARTET:-true}" in
  false|0|nein|no) exit 0 ;;
esac
command -v jq >/dev/null 2>&1 || exit 0

SELBST="${BASH_SOURCE[0]}"
SCRIPTS="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "$SELBST")/.." && pwd)}/scripts"
WARTEN_SEK="${WC_WARTEN_SEK:-300}"
GNADE="${WC_WARTEN_GNADE:-10}"
case "$WARTEN_SEK" in ''|*[!0-9]*) WARTEN_SEK=300 ;; esac
case "$GNADE" in ''|*[!0-9]*) GNADE=10 ;; esac
MAX_IDS=20

# GNU zuerst: unter Linux ist `stat -f` die Dateisystem-Abfrage und liefert Unsinn.
_mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0; }
_zeile() { sed -n "${2}p" "$1" 2>/dev/null; }

# Lebt der Halter der Sperre? PID muss laufen UND Prüfer für genau diesen Marker
# sein (wiederverwendete PID zählt nicht). Sperre ohne PID-Datei gilt 10 s lang
# als „im Aufbau“.
_halter_lebt() { # <lock> <marker>
  local pid cmd
  pid="$(head -1 "$1/pid" 2>/dev/null)"
  case "$pid" in
    ''|*[!0-9]*) [ $(( $(date +%s) - $(_mtime "$1") )) -lt 10 ]; return ;;
  esac
  kill -0 "$pid" 2>/dev/null || return 1
  cmd="$(ps -p "$pid" -o command= 2>/dev/null)"
  case "$cmd" in *"--pruefen $2"*) return 0 ;; esac
  return 1
}
# Sperre holen: mkdir ist atomar. Verwaiste Sperre erst atomar beiseite schieben.
_sperre_holen() { # <lock> <marker>
  mkdir "$1" 2>/dev/null && return 0
  _halter_lebt "$1" "$2" && return 1
  mv "$1" "$1.alt.$$" 2>/dev/null && rm -rf "$1.alt.$$"
  mkdir "$1" 2>/dev/null
}

# Hat eine der IDs noch kein tool_result? <transkript> <"id@agent id@agent …">
_offen() {
  local tr="$1" eintrag id ag d
  d="${tr%.jsonl}/subagents"
  for eintrag in $2; do
    id="${eintrag%@*}"; ag="${eintrag#*@}"
    set -- "$tr"; [ -n "$ag" ] && set -- "$tr" "$d/agent-$ag.jsonl"
    # Ein Durchlauf ohne Pipe (grep | grep -q unter pipefail: SIGPIPE-Wettlauf, SC2337).
    awk -v id="\"tool_use_id\":\"$id\"" 'index($0, id) && index($0, "\"type\":\"tool_result\"") { f = 1; exit } END { exit !f }' "$@" 2>/dev/null \
      || return 0
  done
  return 1
}

# --- Prüfer (abgekoppelt, hält die Sperre) ---------------------------------------
# Marker: Z1 Zeitpunkt, Z2 Art (notif|tool), Z3 "id@agent …", Z4 Transkript, Z5 Titel, Z6 Text
if [ "${1:-}" = "--pruefen" ]; then
  MARKER="$2"; LOCK="$MARKER.lock"; CLAIM="$MARKER.claim.$$"
  printf '%s\n' "$$" > "$LOCK/pid" 2>/dev/null || exit 0
  _freigeben() { [ "$(head -1 "$LOCK/pid" 2>/dev/null)" = "$$" ] && rm -rf "$LOCK"; rm -f "$CLAIM"; }
  trap _freigeben EXIT
  while :; do
    if [ ! -f "$MARKER" ]; then
      _freigeben
      # Kam beim Freigeben noch ein Ereignis, das uns für lebend hielt? Dann weiter.
      if [ -f "$MARKER" ] && mkdir "$LOCK" 2>/dev/null; then printf '%s\n' "$$" > "$LOCK/pid"; continue; fi
      trap - EXIT; exit 0
    fi
    T0="$(_zeile "$MARKER" 1)"; case "$T0" in ''|*[!0-9]*) rm -f "$MARKER"; continue ;; esac
    REST=$(( T0 + WARTEN_SEK - $(date +%s) ))
    if [ "$REST" -gt 0 ]; then sleep "$REST"; continue; fi
    ART="$(_zeile "$MARKER" 2)"; IDS="$(_zeile "$MARKER" 3)"; TR="$(_zeile "$MARKER" 4)"
    TITEL="$(_zeile "$MARKER" 5)"; MSG="$(_zeile "$MARKER" 6)"
    NOCH=1
    if [ -n "$TR" ] && [ -f "$TR" ]; then
      if [ "$ART" = "tool" ]; then
        _offen "$TR" "$IDS" || NOCH=0
      else
        [ "$(_mtime "$TR")" -gt $((T0 + GNADE)) ] && NOCH=0
      fi
    fi
    # Marker atomar übernehmen. Nur wer ihn per mv bekommt, darf pushen.
    mv "$MARKER" "$CLAIM" 2>/dev/null || continue
    if [ "$(_zeile "$CLAIM" 1)" != "$T0" ]; then
      # Neueres Ereignis kam zwischen Lesen und Übernahme: zurücklegen (ln ist
      # no-clobber; liegt schon ein noch neuerer Marker da, gilt der) und neu prüfen.
      ln "$CLAIM" "$MARKER" 2>/dev/null; rm -f "$CLAIM"; continue
    fi
    rm -f "$CLAIM"
    if [ "$NOCH" -eq 1 ]; then
      MIN=$(( ( $(date +%s) - T0 + 59 ) / 60 ))
      bash "$SCRIPTS/notify.sh" warten "$TITEL" "$MSG (seit $MIN min)" --no-rate-limit >/dev/null 2>&1 || true
    fi
  done
fi

# --- Ereignis -----------------------------------------------------------------
INPUT=$(cat 2>/dev/null || echo '{}')
# Ein jq-Lauf; Steuerzeichen raus (keine Zeilen- oder Header-Verschiebung).
FELDER="$(printf '%s' "$INPUT" | jq -r '[.hook_event_name, .session_id, .transcript_path, .cwd, .tool_name,
  .tool_use_id, .agent_id, .notification_type, .message]
  | map(if . == null then "" else tostring end | gsub("[\u0000-\u001f\u007f]"; "")) | .[]' 2>/dev/null)" || exit 0
{ IFS= read -r EVENT; IFS= read -r SID; IFS= read -r TR; IFS= read -r CWD; IFS= read -r TOOL
  IFS= read -r ID; IFS= read -r AGENT; IFS= read -r TYP; IFS= read -r MSG; } <<<"$FELDER"

PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
# Worktree-Name (cwd, z. B. farb-007-…) sagt mehr als der Haupt-Checkout.
PROJEKT=$(basename "${CWD:-$PROJECT_DIR}")
TITEL="Claude wartet: $PROJEKT"
case "$SID" in ""|*[!A-Za-z0-9_-]*) SID="ohne-id" ;; esac
STATE_DIR="$PROJECT_DIR/.claude/state"
MARKER="$STATE_DIR/warten-$SID"

case "$EVENT" in
  PreToolUse)
    case "$TOOL" in mcp__*|AskUserQuestion) ;; *) exit 0 ;; esac
    case "$TOOL" in *__build) exit 0 ;; esac
    case "$ID" in ""|*[!A-Za-z0-9_-]*) exit 0 ;; esac
    case "$AGENT" in *[!A-Za-z0-9_-]*) AGENT="" ;; esac
    ART=tool
    if [ "$TOOL" = "AskUserQuestion" ]; then MSG="AskUserQuestion wartet auf deine Antwort"
    else MSG="${TOOL#mcp__} läuft ohne Ergebnis – Freigabe in der App nötig?"; fi
    # Offene IDs dieser Session mitnehmen (parallele Aufrufe), höchstens MAX_IDS.
    IDS="$ID@$AGENT"
    if [ "$(_zeile "$MARKER" 2)" = "tool" ]; then
      IDS="$(printf '%s %s' "$(_zeile "$MARKER" 3)" "$IDS" | tr ' ' '\n' | grep -E '^[A-Za-z0-9_-]+@[A-Za-z0-9_-]*$' | tail -n "$MAX_IDS" | tr '\n' ' ')"
      IDS="${IDS% }"
    fi
    ;;
  Notification)
    [ "$TYP" = "auth_success" ] && exit 0
    ART=notif; IDS=""
    [ -n "$TYP" ] && TITEL="$TITEL ($TYP)"
    [ -n "$MSG" ] || MSG="Claude wartet auf dich"
    ;;
  *) exit 0 ;;
esac

mkdir -p "$STATE_DIR" 2>/dev/null || exit 0
# Marker atomar ersetzen: das neueste Ereignis gilt.
TMP="$MARKER.tmp.$$"
if ! { printf '%s\n%s\n%s\n%s\n%s\n%s\n' "$(date +%s)" "$ART" "$IDS" "$TR" "$TITEL" "$MSG" > "$TMP" && mv -f "$TMP" "$MARKER"; } 2>/dev/null; then
  rm -f "$TMP"; exit 0
fi

# Prüfer nur starten, wenn wir die Sperre bekommen; sonst übernimmt der laufende.
_sperre_holen "$MARKER.lock" "$MARKER" || exit 0

# Abkoppeln: eigene Sitzung/Prozessgruppe (perl setsid, macOS und Linux),
# damit das Ende des Hooks den Prüfer nicht mitnimmt. Ohne perl: nohup.
if command -v perl >/dev/null 2>&1; then
  nohup perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV' bash "$SELBST" --pruefen "$MARKER" </dev/null >/dev/null 2>&1 &
else
  nohup bash "$SELBST" --pruefen "$MARKER" </dev/null >/dev/null 2>&1 &
fi
exit 0
