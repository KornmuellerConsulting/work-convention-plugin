#!/usr/bin/env bash
# =============================================================================
# notification-push.sh — Notification + PreToolUse (MCP) (v2.2, v2.10.5 verzögert)
#
# Wartet eine Session auf ihren Menschen, geht ein Push aufs Handy des
# Operators (ntfy über notify.sh) – seit v2.10.5 (PLUGIN-039) erst, wenn sie
# nach WC_WARTEN_SEK (Standard 300 s) noch wartet. Höchstens 1 Push je
# Wartephase und Session.
#
# Zustand je Session in .claude/state/warten-<session>/ (jede Datei atomar per mv):
#   notif           Rückfrage (Notification: permission_prompt, idle_prompt …).
#                   Erledigt, sobald das Transkript nach ihr (+ WC_WARTEN_GNADE,
#                   Standard 10 s) wieder geschrieben wurde.
#   ids/<id>        offener MCP-/AskUserQuestion-Aufruf (PreToolUse). Die App
#                   fragt bei manchen MCP-Werkzeugen selbst um Freigabe, ohne
#                   Notification-Ereignis (MACP-007, 11.12.2026: 173 min im
#                   Bypass). Erledigt, sobald ein tool_result zur ID im
#                   Transkript steht – bei Subagenten in
#                   <transkript>/subagents/agent-<agent_id>.jsonl. *__build ist ausgenommen.
#   ids/<id>.gemeldet  schon gemeldet; nach 24 h ohne Ergebnis aufgeräumt.
#   lock/           Sperre des einen Prüfers: PID-Datei + Herzschlag (mtime,
#                   alle ≤ 30 s erneuert). Verwaist, wenn die PID nicht lebt
#                   oder der Herzschlag älter als 90 s ist.
# Ist eine Rückfrage oder eine ID ≥ Wartezeit offen, geht ein Push; danach
# gilt alles, was bis dahin offen war, als gemeldet (neue Wartephase erst mit
# einem neuen Ereignis). Bei Fehlern der Dateioperationen: kurz warten, nach
# 3 Versuchen exit 0.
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
HERZ=30; VERWAIST=90

# GNU zuerst: unter Linux ist `stat -f` die Dateisystem-Abfrage und liefert Unsinn.
_mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0; }
_zeile() { sed -n "${2}p" "$1" 2>/dev/null; }
_schreib() { # <ziel> <zeilen…>: atomar (Tmp-Datei mit Punkt davor, dann mv)
  local ziel="$1" tmp; shift
  tmp="$(dirname "$ziel")/.$(basename "$ziel").$$"
  printf '%s\n' "$@" > "$tmp" 2>/dev/null && mv -f "$tmp" "$ziel" 2>/dev/null && return 0
  rm -f "$tmp" 2>/dev/null; return 1
}

# --- Prüfer (abgekoppelt, hält lock/) ---------------------------------------------
if [ "${1:-}" = "--pruefen" ]; then
  D="$2"; LOCK="$D/lock"; FEHLER=0
  printf '%s\n' "$$" > "$LOCK/pid" 2>/dev/null || exit 0
  _frei() { [ "$(head -1 "$LOCK/pid" 2>/dev/null)" = "$$" ] && rm -rf "$LOCK"; }
  _fehler() { FEHLER=$((FEHLER + 1)); [ "$FEHLER" -ge 3 ] && exit 0; sleep 1; }
  _neues_da() { # Rückfrage oder nicht gemeldete ID vorhanden?
    [ -f "$D/notif" ] && return 0
    local f; for f in "$D"/ids/*; do [ -f "$f" ] && case "$f" in *.gemeldet) ;; *) return 0 ;; esac; done
    return 1
  }
  trap _frei EXIT
  while :; do
    touch "$LOCK" 2>/dev/null || { _fehler; continue; }        # Herzschlag
    TR="$(head -1 "$D/transkript" 2>/dev/null)"
    JETZT=$(date +%s)
    # Alle ID-Dateien (offen und gemeldet) mit Ergebnis finden: ein awk-Lauf.
    IDS=""; AGS=""
    for f in "$D"/ids/*; do
      [ -f "$f" ] || continue
      n="$(basename "$f")"; n="${n%.gemeldet}"; IDS="$IDS $n"
      ag="$(_zeile "$f" 2)"; [ -n "$ag" ] && AGS="$AGS $ag"
    done
    FERTIG=" "
    if [ -n "$IDS" ] && [ -f "$TR" ]; then
      set -- "$TR"
      for ag in $(printf '%s\n' $AGS | sort -u); do
        [ -f "${TR%.jsonl}/subagents/agent-$ag.jsonl" ] && set -- "$@" "${TR%.jsonl}/subagents/agent-$ag.jsonl"
      done
      FERTIG=" $(awk -v ids="$IDS" 'BEGIN { n = split(ids, a, " ") }
        index($0, "\"type\":\"tool_result\"") { for (i = 1; i <= n; i++) if (!(a[i] in f) && index($0, "\"tool_use_id\":\"" a[i] "\"")) { f[a[i]] = 1; print a[i] } }' "$@" 2>/dev/null | tr '\n' ' ')"
    fi
    # Aktive Einträge: Rückfrage ohne neue Transkript-Zeilen, IDs ohne Ergebnis.
    FRUEH=""; TITEL=""; MSG=""; AKTIV=()
    if [ -f "$D/notif" ]; then
      T0="$(_zeile "$D/notif" 1)"; case "$T0" in ''|*[!0-9]*) T0=0 ;; esac
      if [ "$T0" -eq 0 ] || { [ -f "$TR" ] && [ "$(_mtime "$TR")" -gt $(( T0 + GNADE )) ]; }; then
        rm -f "$D/notif" 2>/dev/null          # erledigt (scheitert rm, bleibt sie inaktiv)
      else
        AKTIV+=("$D/notif"); FRUEH="$T0"; TITEL="$(_zeile "$D/notif" 2)"; MSG="$(_zeile "$D/notif" 3)"
      fi
    fi
    for f in "$D"/ids/*; do
      [ -f "$f" ] || continue
      n="$(basename "$f")"
      case "$FERTIG" in *" ${n%.gemeldet} "*) rm -f "$f" 2>/dev/null; continue ;; esac
      case "$n" in *.gemeldet) continue ;; esac
      T0="$(_zeile "$f" 1)"; case "$T0" in ''|*[!0-9]*) continue ;; esac
      AKTIV+=("$f")
      if [ -z "$FRUEH" ] || [ "$T0" -lt "$FRUEH" ]; then
        FRUEH="$T0"; TITEL="$(_zeile "$f" 3)"; MSG="$(_zeile "$f" 4)"
      fi
    done
    if [ "${#AKTIV[@]}" -eq 0 ]; then
      _frei
      # Kam beim Freigeben noch ein Ereignis, das uns für lebend hielt? Dann weiter.
      if _neues_da && mkdir "$LOCK" 2>/dev/null; then
        printf '%s\n' "$$" > "$LOCK/pid" 2>/dev/null || exit 0
        continue
      fi
      trap - EXIT; exit 0
    fi
    REST=$(( FRUEH + WARTEN_SEK - JETZT ))
    if [ "$REST" -gt 0 ]; then
      [ "$REST" -gt "$HERZ" ] && REST=$HERZ
      sleep "$REST"; continue
    fi
    # Fällig: ein Push für die ganze Wartephase, dann alles Offene als gemeldet.
    MIN=$(( (JETZT - FRUEH + 59) / 60 ))
    bash "$SCRIPTS/notify.sh" warten "$TITEL" "$MSG (seit $MIN min)" --no-rate-limit >/dev/null 2>&1 || true
    for f in "${AKTIV[@]}"; do
      if [ "$f" = "$D/notif" ]; then rm -f "$f" 2>/dev/null || exit 0
      else mv -f "$f" "$f.gemeldet" 2>/dev/null || exit 0; fi
      [ -e "$f" ] && exit 0                  # nicht abräumbar: lieber enden als doppelt pushen
    done
    FEHLER=0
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

case "$EVENT" in PreToolUse|Notification) ;; *) exit 0 ;; esac
PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
# Worktree-Name (cwd, z. B. farb-007-…) sagt mehr als der Haupt-Checkout.
PROJEKT=$(basename "${CWD:-$PROJECT_DIR}")
TITEL="Claude wartet: $PROJEKT"
case "$SID" in ""|*[!A-Za-z0-9_-]*) SID="ohne-id" ;; esac
D="$PROJECT_DIR/.claude/state/warten-$SID"
JETZT=$(date +%s)

if [ "$EVENT" = "PreToolUse" ]; then
  case "$TOOL" in mcp__*|AskUserQuestion) ;; *) exit 0 ;; esac
  case "$TOOL" in *__build) exit 0 ;; esac
  case "$ID" in ""|*[!A-Za-z0-9_-]*) exit 0 ;; esac
  case "$AGENT" in *[!A-Za-z0-9_-]*) AGENT="" ;; esac
  if [ "$TOOL" = "AskUserQuestion" ]; then MSG="AskUserQuestion wartet auf deine Antwort"
  else MSG="${TOOL#mcp__} läuft ohne Ergebnis – Freigabe in der App nötig?"; fi
  mkdir -p "$D/ids" 2>/dev/null || exit 0
  _schreib "$D/ids/$ID" "$JETZT" "$AGENT" "$TITEL" "$MSG" || exit 0
else
  [ "$TYP" = "auth_success" ] && exit 0
  [ -n "$TYP" ] && TITEL="$TITEL ($TYP)"
  [ -n "$MSG" ] || MSG="Claude wartet auf dich"
  mkdir -p "$D/ids" 2>/dev/null || exit 0
  _schreib "$D/notif" "$JETZT" "$TITEL" "$MSG" || exit 0
fi
_schreib "$D/transkript" "$TR" || exit 0
find "$D/ids" -name '*.gemeldet' -mmin +1440 -delete 2>/dev/null

# Prüfer nur mit der Sperre starten. Lebt ihr Halter (PID läuft, Herzschlag
# jünger als 90 s; ohne PID: im Aufbau, 5 s), übernimmt er die neuen Einträge.
LOCK="$D/lock"
if ! mkdir "$LOCK" 2>/dev/null; then
  PID="$(head -1 "$LOCK/pid" 2>/dev/null)"; ALT=$(( JETZT - $(_mtime "$LOCK") ))
  case "$PID" in
    ''|*[!0-9]*) [ "$ALT" -lt 5 ] && exit 0 ;;
    *) kill -0 "$PID" 2>/dev/null && [ "$ALT" -lt "$VERWAIST" ] && exit 0 ;;
  esac
  mv "$LOCK" "$LOCK.alt.$$" 2>/dev/null && rm -rf "$LOCK.alt.$$"
  mkdir "$LOCK" 2>/dev/null || exit 0
fi

# Abkoppeln: eigene Sitzung/Prozessgruppe (perl setsid, macOS und Linux), damit
# das Ende des Hooks den Prüfer nicht mitnimmt. Lebt er nach 0,2 s nicht (perl
# kaputt o. Ä.), zweiter Versuch mit nohup. PID sofort in die Sperre.
P=""
if command -v perl >/dev/null 2>&1; then
  nohup perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV' bash "$SELBST" --pruefen "$D" </dev/null >/dev/null 2>&1 &
  P=$!; sleep 0.2
fi
if [ -z "$P" ] || ! kill -0 "$P" 2>/dev/null; then
  nohup bash "$SELBST" --pruefen "$D" </dev/null >/dev/null 2>&1 &
  P=$!
fi
[ -f "$LOCK/pid" ] || printf '%s\n' "$P" > "$LOCK/pid" 2>/dev/null
exit 0
