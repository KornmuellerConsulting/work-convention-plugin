#!/usr/bin/env bash
# =============================================================================
# notify-ntfy.sh — Push aufs Handy über ntfy (v2.2)
#
# Aufruf: notify-ntfy.sh <prioritaet 1-5> <titel> <text> [an: beide|justin|patrick]
# Topics/Token aus Plugin-Einstellungen (userConfig) oder .env:
#   NTFY_TOPIC_JUSTIN, NTFY_TOPIC_PATRICK  (Topic = Geheimnis: wer es kennt, kann pushen)
#   NTFY_TOKEN                             (optional, ntfy.sh-Konto, "tk_…")
#   NTFY_BASE                              (optional, Standard https://ntfy.sh)
# Exit 0, wenn mindestens ein Push von ntfy angenommen wurde (HTTP 200), sonst 1.
# Werte werden nie ausgegeben.
# =============================================================================
set -uo pipefail

PRIO="${1:-3}"
TITEL="${2:-Claude}"
TEXT="${3:-}"
AN="${4:-beide}"
BASE="${NTFY_BASE:-https://ntfy.sh}"

case "$PRIO" in 1|2|3|4|5) ;; *) PRIO=3 ;; esac

ok=0
for person in JUSTIN PATRICK; do
  case "$AN" in
    beide) ;;
    justin) [ "$person" = JUSTIN ] || continue ;;
    patrick) [ "$person" = PATRICK ] || continue ;;
  esac
  var="NTFY_TOPIC_$person"
  topic="${!var:-}"
  [ -z "$topic" ] && continue
  auth=()
  case "${NTFY_TOKEN:-}" in tk_*) auth=(-H "Authorization: Bearer $NTFY_TOKEN") ;; esac
  # Text über stdin (@-): ein führendes „@“ im Text liest sonst eine lokale Datei (PLUGIN-039).
  code=$(printf '%s' "$TEXT" | curl -s -o /dev/null -w '%{http_code}' --max-time 15 \
    -H "Title: $TITEL" -H "Priority: $PRIO" -H "Tags: robot" \
    ${auth[@]+"${auth[@]}"} \
    --data-binary @- "$BASE/$topic" 2>/dev/null || echo 000)
  [ "$code" = "200" ] && ok=1
done

[ "$ok" -eq 1 ] && exit 0
exit 1
