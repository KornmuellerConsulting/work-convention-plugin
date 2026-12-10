#!/usr/bin/env bash
# =============================================================================
# hq-anker.sh — SessionStart (v2.3)
#
# In einer HQ-Session (Worktree bzw. Branch "hq-*" mit HQ.md) wird HQ.md beim
# Start, beim Fortsetzen und nach jeder Compaction in den Kontext geladen. So
# kennt die HQ sofort Ziel, Lage, offene Punkte und Unter-Sessions – ohne das
# ganze Memory neu zu lesen, und verliert ihren Stand nie.
#
# Lean Core: Außerhalb von HQs exakt null Ausgabe. Inhalt hart gekappt.
# =============================================================================
set -uo pipefail

INPUT="$(cat 2>/dev/null || true)"
# Arbeitsordner zuerst aus der Hook-Eingabe (cwd) – nach EnterWorktree mitten
# in der Session zeigt CLAUDE_PROJECT_DIR noch auf den Haupt-Checkout.
PROJECT_DIR="$(printf '%s' "$INPUT" | jq -r '.cwd // empty' 2>/dev/null || true)"
[ -n "$PROJECT_DIR" ] && [ -d "$PROJECT_DIR" ] || PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
HQ_MD="$PROJECT_DIR/HQ.md"
# Nur eine echte Datei, keinem Symlink folgen.
[ -f "$HQ_MD" ] && [ ! -L "$HQ_MD" ] || exit 0

BRANCH="$(git -C "$PROJECT_DIR" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
case "$(basename "$PROJECT_DIR")|$BRANCH" in
  hq-*|*"|hq-"*|*"|"*/hq-*) ;;
  *) exit 0 ;;
esac

SOURCE="$(printf '%s' "$INPUT" | jq -r '.source // empty' 2>/dev/null || true)"
MAX="${WORK_CONVENTION_HQ_ANKER_MAX:-8000}"
case "$MAX" in ''|*[!0-9]*|0) MAX=8000 ;; esac
GROESSE=$(wc -c < "$HQ_MD" | tr -d ' ')

echo "🏠 HQ-Anker${SOURCE:+ ($SOURCE)} – Stand aus HQ.md:"
echo "----"
# Control-Chars raus (Datei ist Input), hart gekappt.
head -c "$MAX" "$HQ_MD" | LC_ALL=C tr -d '\000-\010\013\014\016-\037\177'
echo ""
echo "----"
[ "$GROESSE" -gt "$MAX" ] && echo "(HQ.md gekürzt: $GROESSE Bytes, angezeigt $MAX Bytes – vollständig mit Read lesen.)"
echo "Du bist diese HQ. Arbeite vom obigen Stand aus weiter und halte HQ.md aktuell."
exit 0
