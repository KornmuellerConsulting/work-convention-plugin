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
#     Wartet noch, wenn das Transkript nach der Wartezeit kein tool_result zu
#     dieser tool_use_id enthält. Ausgenommen: *__build (darf lange laufen).
#
# Je Session läuft höchstens ein abgekoppelter Prüfer (eigene Prozessgruppe).
# Ein neues Ereignis überschreibt den Marker .claude/state/warten-<session>;
# der Prüfer wartet dann bis „neuer Zeitpunkt + Wartezeit“. Genau ein Push je
# Wartefall. Schweigt bei push_wenn_wartet = false, auth_success und ohne
# ntfy-Topic (notify.sh). Blockt nie (exit 0), schreibt nichts in den Kontext,
# erteilt nie etwas.
# =============================================================================
set -uo pipefail

case "${CLAUDE_PLUGIN_OPTION_PUSH_WENN_WARTET:-true}" in
  false|0|nein|no) exit 0 ;;
esac

SELBST="${BASH_SOURCE[0]}"
SCRIPTS="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "$SELBST")/.." && pwd)}/scripts"
WARTEN_SEK="${WC_WARTEN_SEK:-300}"
GNADE="${WC_WARTEN_GNADE:-10}"
case "$WARTEN_SEK" in ''|*[!0-9]*) WARTEN_SEK=300 ;; esac
case "$GNADE" in ''|*[!0-9]*) GNADE=10 ;; esac

# GNU zuerst: unter Linux ist `stat -f` die Dateisystem-Abfrage und liefert Unsinn.
_mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0; }
_zeile() { sed -n "${2}p" "$1" 2>/dev/null; }

# --- Prüfer (abgekoppelt) -----------------------------------------------------
# Marker: Z1 Zeitpunkt, Z2 Art (notif|tool), Z3 tool_use_id, Z4 Transkript, Z5 Titel, Z6 Text
if [ "${1:-}" = "--pruefen" ]; then
  MARKER="$2"; PIDF="$MARKER.pid"
  trap 'rm -f "$PIDF"' EXIT
  while :; do
    [ -f "$MARKER" ] || exit 0
    T0="$(_zeile "$MARKER" 1)"; case "$T0" in ''|*[!0-9]*) rm -f "$MARKER"; exit 0 ;; esac
    REST=$(( T0 + WARTEN_SEK - $(date +%s) ))
    if [ "$REST" -gt 0 ]; then sleep "$REST"; continue; fi
    ART="$(_zeile "$MARKER" 2)"; ID="$(_zeile "$MARKER" 3)"; TR="$(_zeile "$MARKER" 4)"
    TITEL="$(_zeile "$MARKER" 5)"; MSG="$(_zeile "$MARKER" 6)"
    NOCH=1
    if [ -n "$TR" ] && [ -f "$TR" ]; then
      if [ "$ART" = "tool" ]; then
        # Ergebnis da (auch Fehler/Abbruch)? data-flow-records nennen die ID schon beim Start.
        # Ein Durchlauf ohne Pipe (grep | grep -q unter pipefail: SIGPIPE-Wettlauf, SC2337).
        awk -v id="\"tool_use_id\":\"$ID\"" 'index($0, id) && index($0, "\"type\":\"tool_result\"") { f = 1; exit } END { exit !f }' "$TR" 2>/dev/null && NOCH=0
      else
        [ "$(_mtime "$TR")" -gt $((T0 + GNADE)) ] && NOCH=0
      fi
    fi
    # Kam während der Prüfung ein neues Ereignis, gilt dessen Zeitpunkt.
    [ "$(_zeile "$MARKER" 1)" = "$T0" ] || continue
    rm -f "$MARKER"   # vor dem Versand: ein Ereignis während des Pushs startet einen neuen Prüfer
    rm -f "$PIDF"
    if [ "$NOCH" -eq 1 ]; then
      MIN=$(( ( $(date +%s) - T0 + 59 ) / 60 ))
      bash "$SCRIPTS/notify.sh" warten "$TITEL" "$MSG (seit $MIN min)" --no-rate-limit >/dev/null 2>&1 || true
    fi
    exit 0
  done
fi

# --- Ereignis -----------------------------------------------------------------
INPUT=$(cat 2>/dev/null || echo '{}')
_j() { printf '%s' "$INPUT" | jq -r "$1" 2>/dev/null | head -1 | tr -d '\000-\037'; }
EVENT="$(_j '.hook_event_name // empty')"
SID="$(_j '.session_id // empty')"
TR="$(_j '.transcript_path // empty')"
CWD="$(_j '.cwd // empty')"
PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
# Worktree-Name (cwd, z. B. farb-007-…) sagt mehr als der Haupt-Checkout.
PROJEKT=$(basename "${CWD:-$PROJECT_DIR}")

if [ "$EVENT" = "PreToolUse" ]; then
  TOOL="$(_j '.tool_name // empty')"
  ID="$(_j '.tool_use_id // empty')"
  case "$TOOL" in mcp__*|AskUserQuestion) ;; *) exit 0 ;; esac
  case "$TOOL" in *__build) exit 0 ;; esac
  case "$ID" in ""|*[!A-Za-z0-9_-]*) exit 0 ;; esac
  ART=tool
  TITEL="Claude wartet: $PROJEKT"
  MSG="${TOOL#mcp__} läuft ohne Ergebnis – Freigabe in der App nötig?"
else
  TYP="$(_j '.notification_type // empty')"
  [ "$TYP" = "auth_success" ] && exit 0
  ART=notif; ID=""
  TITEL="Claude wartet: $PROJEKT"
  [ -n "$TYP" ] && TITEL="$TITEL ($TYP)"
  MSG="$(_j '.message // "Claude wartet auf dich"')"
fi

case "$SID" in ""|*[!A-Za-z0-9_-]*) SID="ohne-id" ;; esac
STATE_DIR="$PROJECT_DIR/.claude/state"
mkdir -p "$STATE_DIR" 2>/dev/null || exit 0
MARKER="$STATE_DIR/warten-$SID"

# Marker atomar ersetzen: das neueste Ereignis gilt.
TMP="$MARKER.$$"
if ! { printf '%s\n%s\n%s\n%s\n%s\n%s\n' "$(date +%s)" "$ART" "$ID" "$TR" "$TITEL" "$MSG" > "$TMP" && mv -f "$TMP" "$MARKER"; } 2>/dev/null; then
  rm -f "$TMP"; exit 0
fi

# Läuft schon ein Prüfer für diese Session, übernimmt er den neuen Marker.
PID="$(head -1 "$MARKER.pid" 2>/dev/null)"
case "$PID" in ''|*[!0-9]*) ;; *) kill -0 "$PID" 2>/dev/null && exit 0 ;; esac

# Abkoppeln: eigene Sitzung/Prozessgruppe (perl setsid, macOS und Linux),
# damit das Ende des Hooks den Prüfer nicht mitnimmt. Ohne perl: nohup.
if command -v perl >/dev/null 2>&1; then
  nohup perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV' bash "$SELBST" --pruefen "$MARKER" </dev/null >/dev/null 2>&1 &
else
  nohup bash "$SELBST" --pruefen "$MARKER" </dev/null >/dev/null 2>&1 &
fi
echo $! > "$MARKER.pid" 2>/dev/null
exit 0
