#!/usr/bin/env bash
# =============================================================================
# notification-push.sh — Notification (v2.2)
#
# Wartet eine Session auf ihren Menschen (Rechte-Abfrage, Rückfrage, Leerlauf),
# geht ein Push aufs Handy des Operators (ntfy). Gedacht für HQ-Sessions, die
# unbeaufsichtigt laufen. Schweigt, wenn:
#   - Plugin-Einstellung push_wenn_wartet = false
#   - kein ntfy-Topic konfiguriert ist
#   - dieselbe Meldung in den letzten 5 Minuten schon ging (Dedup in notify.sh)
# Blockt nie (exit 0), schreibt nichts in den Kontext.
# =============================================================================
set -uo pipefail

case "${CLAUDE_PLUGIN_OPTION_PUSH_WENN_WARTET:-true}" in
  false|0|nein|no) exit 0 ;;
esac

INPUT=$(cat 2>/dev/null || echo '{}')
MSG=$(echo "$INPUT" | jq -r '.message // "Claude wartet auf dich"' 2>/dev/null)
TYP=$(echo "$INPUT" | jq -r '.notification_type // empty' 2>/dev/null)
PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
PROJEKT=$(basename "$PROJECT_DIR")
# Worktree-Name (z. B. hq-bewerbung) ist aussagekräftiger als der Repo-Name.
case "$PROJECT_DIR" in */.claude/worktrees/*) PROJEKT=$(basename "$PROJECT_DIR") ;; esac

TITEL="Claude wartet: $PROJEKT"
[ -n "$TYP" ] && TITEL="$TITEL ($TYP)"

SCRIPTS="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}/scripts"
bash "$SCRIPTS/notify.sh" warten "$TITEL" "$MSG" >/dev/null 2>&1 || true
exit 0
