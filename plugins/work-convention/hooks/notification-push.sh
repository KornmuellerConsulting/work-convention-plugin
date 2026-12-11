#!/usr/bin/env bash
# =============================================================================
# notification-push.sh — Notification (v2.11)
#
# Wartet eine Session auf ihren Menschen (Rechte-Abfrage, Rückfrage), geht ein
# Push aufs Handy des Operators (ntfy). Gedacht für HQ-Sessions, die
# unbeaufsichtigt laufen.
#
# v2.11 (PLUGIN-041, Patrick 11.12.2026: „wenn irgendeine Session länger als
# 5 Minuten auf mich wartet, dann möchte ich eine Notification haben“):
#   - Verzögerung je Operator: Plugin-Einstellung push_nach_minuten; ohne
#     Einstellung Patrick 5 min, alle anderen 0 (sofort, wie bisher).
#   - Mit Verzögerung: nur echte Wartestellen (permission_prompt,
#     elicitation_*dialog, agent_needs_input, Typ leer). Der Hook schläft die
#     Zeit ab (async, Claude wartet nicht darauf) und pusht nur, wenn das
#     Transkript der Session in der Zeit nicht gewachsen ist. Jede Antwort,
#     Freigabe oder Ablehnung schreibt ins Transkript, dann bleibt es still.
#   - Ohne Verzögerung: alles wie in v2.2.
# Schweigt, wenn:
#   - Plugin-Einstellung push_wenn_wartet = false
#   - kein ntfy-Topic konfiguriert ist
#   - dieselbe Meldung in den letzten 5 Minuten schon ging (Dedup in notify.sh)
# Blockt nie (exit 0), schreibt nichts in den Kontext.
# Tests: WC_PUSH_WARTE_S / WC_PUSH_SETTLE_S ersetzen Minuten bzw. Anlaufzeit.
# =============================================================================
set -uo pipefail

case "${CLAUDE_PLUGIN_OPTION_PUSH_WENN_WARTET:-true}" in
  false|0|nein|no) exit 0 ;;
esac

INPUT=$(cat 2>/dev/null || echo '{}')
MSG=$(echo "$INPUT" | jq -r '.message // "Claude wartet auf dich"' 2>/dev/null)
TYP=$(echo "$INPUT" | jq -r '.notification_type // empty' 2>/dev/null)
TRANSKRIPT=$(echo "$INPUT" | jq -r '.transcript_path // empty' 2>/dev/null)
PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
PROJEKT=$(basename "$PROJECT_DIR")
# Worktree-Name (z. B. hq-bewerbung) ist aussagekräftiger als der Repo-Name.
case "$PROJECT_DIR" in */.claude/worktrees/*) PROJEKT=$(basename "$PROJECT_DIR") ;; esac

SCRIPTS="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}/scripts"

# Operator wie in notify.sh: Plugin-Einstellung > Umgebung > App-.env
OP="${CLAUDE_PLUGIN_OPTION_OPERATOR:-${CURRENT_OPERATOR:-}}"
if [ -z "$OP" ] && [ -f "$PROJECT_DIR/.env" ]; then
  OP=$(grep -E '^CURRENT_OPERATOR=' "$PROJECT_DIR/.env" 2>/dev/null | tail -1 | cut -d= -f2- | tr -d "\"' \r")
fi
OP=$(printf '%s' "$OP" | tr '[:upper:]' '[:lower:]')

MIN="${CLAUDE_PLUGIN_OPTION_PUSH_NACH_MINUTEN:-}"
if [ -z "$MIN" ]; then
  case "$OP" in patrick) MIN=5 ;; *) MIN=0 ;; esac
fi
case "$MIN" in ''|*[!0-9]*) MIN=0 ;; esac
[ "$MIN" -gt 120 ] && MIN=120
WARTE_S="${WC_PUSH_WARTE_S:-$((MIN * 60))}"
case "$WARTE_S" in ''|*[!0-9]*) WARTE_S=0 ;; esac

if [ "$WARTE_S" -eq 0 ]; then
  TITEL="Claude wartet: $PROJEKT"
  [ -n "$TYP" ] && TITEL="$TITEL ($TYP)"
  bash "$SCRIPTS/notify.sh" warten "$TITEL" "$MSG" >/dev/null 2>&1 || true
  exit 0
fi

# Verzögert: nur, wo die Session wirklich auf den Menschen wartet.
case "$TYP" in
  ""|permission_prompt|elicitation_dialog|elicitation_url_dialog|agent_needs_input) ;;
  *) exit 0 ;;
esac

groesse() { [ -n "$TRANSKRIPT" ] && [ -f "$TRANSKRIPT" ] && wc -c < "$TRANSKRIPT" 2>/dev/null | tr -d ' ' || echo "-"; }

# Anlaufzeit: was Claude Code rund um die Meldung selbst ins Transkript schreibt, zählt nicht als Antwort.
SETTLE="${WC_PUSH_SETTLE_S:-15}"
case "$SETTLE" in ''|*[!0-9]*) SETTLE=15 ;; esac
[ "$SETTLE" -gt "$WARTE_S" ] && SETTLE=0
sleep "$SETTLE"
VORHER=$(groesse)
sleep $((WARTE_S - SETTLE))
NACHHER=$(groesse)
# Transkript gewachsen = jemand hat geantwortet oder die Session arbeitet weiter.
[ "$VORHER" != "$NACHHER" ] && exit 0

if [ $((WARTE_S % 60)) -eq 0 ]; then DAUER="$((WARTE_S / 60)) min"; else DAUER="${WARTE_S} s"; fi
TITEL="Claude wartet seit $DAUER: $PROJEKT"
[ -n "$TYP" ] && TITEL="$TITEL ($TYP)"
bash "$SCRIPTS/notify.sh" warten "$TITEL" "$MSG" >/dev/null 2>&1 || true
exit 0
