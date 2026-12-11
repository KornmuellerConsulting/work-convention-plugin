#!/usr/bin/env bash
# =============================================================================
# notification-push.sh — Notification (v2.2, v2.10.6 verzögert)
#
# Wartet eine Session auf ihren Menschen (Rechte-Abfrage, Rückfrage, Leerlauf),
# geht ein Push aufs Handy des Operators (ntfy) – seit v2.10.6 (PLUGIN-039)
# nicht mehr sofort, sondern erst, wenn sie nach 5 Minuten noch wartet:
#   - Beim Ereignis startet ein abgekoppelter Prüfer (eigene Prozessgruppe,
#     höchstens einer je Session, Marker unter .claude/state/warten-<session>).
#   - Nach WC_WARTEN_SEK (Standard 300) schaut er aufs Transkript der Session:
#     Wurde es seit dem Ereignis (plus WC_WARTEN_GNADE, Standard 10 s, für
#     Nachzügler-Zeilen) nicht mehr geschrieben, wartet sie noch → genau ein Push.
#     Wurde inzwischen freigegeben oder geantwortet, läuft die Session weiter,
#     das Transkript wächst → kein Push.
# Schweigt, wenn:
#   - Plugin-Einstellung push_wenn_wartet = false
#   - notification_type = auth_success (kein Warten)
#   - kein ntfy-Topic konfiguriert ist (notify.sh)
# Blockt nie (exit 0), schreibt nichts in den Kontext. Erteilt nie etwas.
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

_mtime() { stat -f %m "$1" 2>/dev/null || stat -c %Y "$1" 2>/dev/null || echo 0; }

# --- Prüfer (läuft abgekoppelt, nach der Wartezeit) ---------------------------
if [ "${1:-}" = "--pruefen" ]; then
  MARKER="$2"; TOKEN="$3"; T0="$4"; TRANSKRIPT="$5"; TITEL="$6"; MSG="$7"
  sleep "$WARTEN_SEK"
  # Ein neuerer Prüfer für dieselbe Session hat übernommen → still.
  [ "$(head -1 "$MARKER" 2>/dev/null)" = "$TOKEN" ] || exit 0
  NOCH=1
  if [ -n "$TRANSKRIPT" ] && [ -f "$TRANSKRIPT" ]; then
    [ "$(_mtime "$TRANSKRIPT")" -gt $((T0 + GNADE)) ] && NOCH=0
  fi
  if [ "$NOCH" -eq 1 ]; then
    MIN=$(( (WARTEN_SEK + 59) / 60 ))
    bash "$SCRIPTS/notify.sh" warten "$TITEL" "$MSG (seit $MIN min)" --no-rate-limit >/dev/null 2>&1 || true
  fi
  rm -f "$MARKER"
  exit 0
fi

# --- Ereignis ---------------------------------------------------------------
INPUT=$(cat 2>/dev/null || echo '{}')
MSG=$(echo "$INPUT" | jq -r '.message // "Claude wartet auf dich"' 2>/dev/null)
TYP=$(echo "$INPUT" | jq -r '.notification_type // empty' 2>/dev/null)
SID=$(echo "$INPUT" | jq -r '.session_id // empty' 2>/dev/null)
TRANSKRIPT=$(echo "$INPUT" | jq -r '.transcript_path // empty' 2>/dev/null)
[ "$TYP" = "auth_success" ] && exit 0

PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
PROJEKT=$(basename "$PROJECT_DIR")
TITEL="Claude wartet: $PROJEKT"
[ -n "$TYP" ] && TITEL="$TITEL ($TYP)"

case "$SID" in ""|*[!A-Za-z0-9_-]*) SID="ohne-id" ;; esac
STATE_DIR="$PROJECT_DIR/.claude/state"
mkdir -p "$STATE_DIR" 2>/dev/null || exit 0
MARKER="$STATE_DIR/warten-$SID"

# Läuft für diese Session schon ein Prüfer (Marker jünger als Wartezeit + 60 s)?
# Dann zählt dessen Startzeit – ein erneutes Ereignis verschiebt den Push nicht.
if [ -f "$MARKER" ] && [ $(( $(date +%s) - $(_mtime "$MARKER") )) -lt $((WARTEN_SEK + 60)) ]; then
  exit 0
fi

T0=$(date +%s)
TOKEN="$T0-$$-${RANDOM:-0}"
printf '%s\n' "$TOKEN" > "$MARKER" 2>/dev/null || exit 0

# Abkoppeln: eigene Sitzung/Prozessgruppe (perl setsid, macOS und Linux),
# damit das Ende des Hooks den Prüfer nicht mitnimmt. Ohne perl: nohup.
if command -v perl >/dev/null 2>&1; then
  nohup perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV' bash "$SELBST" --pruefen \
    "$MARKER" "$TOKEN" "$T0" "$TRANSKRIPT" "$TITEL" "$MSG" </dev/null >/dev/null 2>&1 &
else
  nohup bash "$SELBST" --pruefen "$MARKER" "$TOKEN" "$T0" "$TRANSKRIPT" "$TITEL" "$MSG" \
    </dev/null >/dev/null 2>&1 &
fi
exit 0
