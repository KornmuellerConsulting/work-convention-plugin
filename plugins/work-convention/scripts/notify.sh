#!/usr/bin/env bash
# =============================================================================
# notify.sh — Master-Notification-Wrapper
# v1.2: Sub-Script-Lookup via ${CLAUDE_PLUGIN_ROOT} (mit $(dirname "$0") fallback).
#       Warn-loud auch bei status/info/warning (kein silent fail).
# =============================================================================
set -uo pipefail

SEVERITY="${1:-info}"
SUBJECT="${2:-(no subject)}"
BODY="${3:-(no body)}"
shift 3 || true

NO_RATE_LIMIT=0
TICKET=""
while [ $# -gt 0 ]; do
  case "$1" in
    --no-rate-limit) NO_RATE_LIMIT=1; shift ;;
    --ticket) TICKET="$2"; shift 2 ;;
    *) shift ;;
  esac
done

PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"

# Sub-script lookup: prefer CLAUDE_PLUGIN_ROOT (when called from hook), fallback to sibling-dir
if [ -n "${CLAUDE_PLUGIN_ROOT:-}" ] && [ -d "$CLAUDE_PLUGIN_ROOT/scripts" ]; then
  SCRIPT_DIR="$CLAUDE_PLUGIN_ROOT/scripts"
else
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi

# v2.2: Einstellungen laden. Vorrang: Plugin-Einstellung (userConfig,
# CLAUDE_PLUGIN_OPTION_*; Schlüssel liegen im Schlüsselbund) > App-.env.
if [ -f "$PROJECT_DIR/.env" ]; then
  for _k in SLACK_BOT_TOKEN SLACK_CHANNEL_BLOCKERS SLACK_USER_JUSTIN SLACK_USER_PATRICK \
            NTFY_TOPIC_JUSTIN NTFY_TOPIC_PATRICK NTFY_TOKEN APP_NAME CURRENT_OPERATOR \
            PUSHOVER_APP_TOKEN PUSHOVER_USER_JUSTIN PUSHOVER_USER_PATRICK \
            CALLMEBOT_PHONE_JUSTIN CALLMEBOT_APIKEY_JUSTIN CALLMEBOT_PHONE_PATRICK CALLMEBOT_APIKEY_PATRICK; do
    if [ -z "${!_k:-}" ]; then
      _v=$(grep -E "^${_k}=" "$PROJECT_DIR/.env" 2>/dev/null | tail -1 | cut -d= -f2- | sed -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//")
      [ -n "$_v" ] && export "$_k=$_v"
    fi
  done
fi
_opt() { local o="CLAUDE_PLUGIN_OPTION_$1"; [ -n "${!o:-}" ] && export "$2=${!o}"; return 0; }
_opt SLACK_BOT_TOKEN SLACK_BOT_TOKEN
_opt SLACK_KANAL SLACK_CHANNEL_BLOCKERS
_opt SLACK_USER_JUSTIN SLACK_USER_JUSTIN
_opt SLACK_USER_PATRICK SLACK_USER_PATRICK
_opt NTFY_TOPIC_JUSTIN NTFY_TOPIC_JUSTIN
_opt NTFY_TOPIC_PATRICK NTFY_TOPIC_PATRICK
_opt NTFY_TOKEN NTFY_TOKEN
_opt OPERATOR CURRENT_OPERATOR

STATE_DIR="$PROJECT_DIR/.claude/state"
mkdir -p "$STATE_DIR"
LOG="$STATE_DIR/notify.log"

# Dedup (5min) außer bei confirm/blocker
if [ "$NO_RATE_LIMIT" -ne 1 ] && [ "$SEVERITY" != "confirm" ] && [ "$SEVERITY" != "blocker" ]; then
  HASH=$(echo "$SEVERITY|$SUBJECT" | md5sum 2>/dev/null | cut -d' ' -f1)
  HASH=${HASH:-$(echo "$SEVERITY|$SUBJECT" | md5 2>/dev/null | awk '{print $NF}')}
  DEDUP_FILE="$STATE_DIR/notify-dedup-$HASH"
  if [ -f "$DEDUP_FILE" ]; then
    AGE=$(( $(date +%s) - $(stat -f %m "$DEDUP_FILE" 2>/dev/null || stat -c %Y "$DEDUP_FILE" 2>/dev/null || echo 0) ))
    if [ "$AGE" -lt 300 ]; then
      exit 0  # Dedup-suppressed
    fi
  fi
  touch "$DEDUP_FILE"
fi

# Channel-Routing
NTFY_PRIO=""
case "$SEVERITY" in
  status)
    CHANNEL="${SLACK_CHANNEL_STATUS:-empire-status}"
    PUSHOVER_PRIORITY=""; WHATSAPP=0
    ;;
  info)
    CHANNEL="${SLACK_CHANNEL_APP_BUILD:-${APP_NAME:-empire}-build}"
    PUSHOVER_PRIORITY=""; WHATSAPP=0
    ;;
  warning)
    CHANNEL="${SLACK_CHANNEL_APP_BUILD:-${APP_NAME:-empire}-build}"
    PUSHOVER_PRIORITY="0"; WHATSAPP=0
    ;;
  blocker)
    CHANNEL="${SLACK_CHANNEL_BLOCKERS:-empire-blockers}"
    PUSHOVER_PRIORITY="1"; WHATSAPP=1; NTFY_PRIO=5
    ;;
  confirm)
    CHANNEL="${SLACK_CHANNEL_BLOCKERS:-empire-blockers}"
    PUSHOVER_PRIORITY="2"; WHATSAPP=1; NTFY_PRIO=5
    ;;
  warten)
    # v2.2: eine Session wartet auf ihren Menschen (Notification-Hook) —
    # nur Push an den Operator, kein Slack.
    CHANNEL=""
    PUSHOVER_PRIORITY=""; WHATSAPP=0; NTFY_PRIO=4
    ;;
  *)
    CHANNEL="${SLACK_CHANNEL_APP_BUILD:-${APP_NAME:-empire}-build}"
    PUSHOVER_PRIORITY=""; WHATSAPP=0
    ;;
esac

# Operator saskia (Bauerin ohne eigenen Menschen): weder ntfy noch Slack noch sonst ein Kanal; die HQ erfährt es über PR und Ticket
SAS=0
case "$(printf '%s' "${CURRENT_OPERATOR:-}" | tr '[:upper:]' '[:lower:]')" in
  saskia) SAS=1; CHANNEL=""; NTFY_PRIO=""; PUSHOVER_PRIORITY=""; WHATSAPP=0 ;;
esac

# Slack
SLACK_OK=0
SLACK_ERR=""
if [ -n "$CHANNEL" ] && [ -x "$SCRIPT_DIR/notify-slack.sh" ]; then
  SLACK_ERR=$(bash "$SCRIPT_DIR/notify-slack.sh" "$CHANNEL" "$SUBJECT" "$BODY" "$SEVERITY" 2>&1)
  if [ $? -eq 0 ]; then
    SLACK_OK=1
  fi
fi

# ntfy (v2.2): Handy-Push. Bei "warten" nur an den Operator, sonst an beide.
NTFY_OK=0
if [ -n "$NTFY_PRIO" ] && [ -x "$SCRIPT_DIR/notify-ntfy.sh" ]; then
  _an="beide"
  [ "$SEVERITY" = "warten" ] && _an="${CURRENT_OPERATOR:-beide}"
  if bash "$SCRIPT_DIR/notify-ntfy.sh" "$NTFY_PRIO" "$SUBJECT" "$BODY" "$_an" 2>/dev/null; then
    NTFY_OK=1
  fi
fi

# Pushover
PUSHOVER_OK=0
if [ -n "$PUSHOVER_PRIORITY" ] && [ -x "$SCRIPT_DIR/notify-pushover.sh" ]; then
  if bash "$SCRIPT_DIR/notify-pushover.sh" "$PUSHOVER_PRIORITY" "$SUBJECT" "$BODY" 2>/dev/null; then
    PUSHOVER_OK=1
  fi
fi

# WhatsApp
WA_OK=0
if [ "$WHATSAPP" -eq 1 ] && [ -x "$SCRIPT_DIR/notify-whatsapp.sh" ]; then
  if NO_DEDUP=1 bash "$SCRIPT_DIR/notify-whatsapp.sh" "$SUBJECT" "$BODY" 2>/dev/null; then
    WA_OK=1
  fi
fi

# Log
echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) | severity=$SEVERITY | app=${APP_NAME:-?} | operator=${CURRENT_OPERATOR:-?} | subject=$SUBJECT | slack=$SLACK_OK ntfy=$NTFY_OK pushover=$PUSHOVER_OK whatsapp=$WA_OK" >> "$LOG"

# Fail-loud bei blocker/confirm wenn ALLE Channels fail
if [ "$SAS" -eq 0 ] && { [ "$SEVERITY" = "blocker" ] || [ "$SEVERITY" = "confirm" ]; }; then
  if [ "$SLACK_OK" -eq 0 ] && [ "$NTFY_OK" -eq 0 ] && [ "$PUSHOVER_OK" -eq 0 ] && [ "$WA_OK" -eq 0 ]; then
    echo "🚨 KRITISCH: Notification ($SEVERITY) konnte über KEINEN Channel gesendet werden!" >&2
    echo "    Subject: $SUBJECT" >&2
    echo "    Slack-Fehler: $SLACK_ERR" >&2
    echo "    Prüfe Plugin-Einstellungen (/plugin → work-convention) bzw. .env: NTFY_TOPIC_*, SLACK_BOT_TOKEN, SLACK_CHANNEL_BLOCKERS" >&2
    exit 2
  fi
fi

# Warn (kein hard-fail) bei status/info/warning wenn Slack failed
if [ "$SLACK_OK" -eq 0 ] && [ -n "${SLACK_BOT_TOKEN:-}" ]; then
  echo "⚠️  notify.sh: Slack-Send fehlgeschlagen ($SEVERITY/$SUBJECT)" >&2
  [ -n "$SLACK_ERR" ] && echo "    $SLACK_ERR" >&2
fi

exit 0
