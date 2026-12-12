#!/usr/bin/env bash
# =============================================================================
# notify-test.sh — End-to-End-Test aller Notification-Channels
# =============================================================================
set -uo pipefail

CHANNEL="${1:-all}"
PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"

# Load .env
[ -f "$PROJECT_DIR/.env" ] && { set -a; source "$PROJECT_DIR/.env"; set +a; }

SUBJECT="🧪 Notification-Test"
BODY="Test vom $(date) — wenn du das siehst funktioniert der Channel."

case "$CHANNEL" in
  slack)
    bash "$(dirname "$0")/notify-slack.sh" \
      "${SLACK_CHANNEL_STATUS:-empire-status}" "$SUBJECT" "$BODY" "info"
    ;;
  all)
    echo "Testing Slack..."
    bash "$(dirname "$0")/notify-slack.sh" \
      "${SLACK_CHANNEL_STATUS:-empire-status}" "$SUBJECT" "$BODY" "info" \
      && echo "  ✅ Slack ok" || echo "  ❌ Slack fail"
    ;;
  *)
    echo "Usage: notify-test.sh [slack|all]"
    exit 1
    ;;
esac
