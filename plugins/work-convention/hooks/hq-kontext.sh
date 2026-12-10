#!/usr/bin/env bash
# =============================================================================
# hq-kontext.sh — UserPromptSubmit (v2.3)
#
# Frische HQ statt vollem Kontext: Schätzt in einer HQ-Session den Kontext-
# Füllstand aus dem Transcript (nur der Teil seit der letzten Compaction,
# ~4 Bytes je Token). Ab der Schwelle (Standard 60 % eines 1M-Fensters) kommt
# EINMAL je Session der Hinweis, HQ.md zu aktualisieren und mit
# "/hq <projekt> wechsel" an eine frische HQ zu übergeben.
#
# Einstellbar: WORK_CONVENTION_HQ_FENSTER (Tokens, Standard 1000000),
#              WORK_CONVENTION_HQ_SCHWELLE (Prozent, Standard 60).
# Lean Core: außerhalb von HQs und unter der Schwelle exakt null Ausgabe.
# =============================================================================
set -uo pipefail

INPUT="$(cat 2>/dev/null || true)"
PROJECT_DIR="$(printf '%s' "$INPUT" | jq -r '.cwd // empty' 2>/dev/null || true)"
[ -n "$PROJECT_DIR" ] && [ -d "$PROJECT_DIR" ] || PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
[ -f "$PROJECT_DIR/HQ.md" ] && [ ! -L "$PROJECT_DIR/HQ.md" ] || exit 0
BRANCH="$(git -C "$PROJECT_DIR" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
case "$(basename "$PROJECT_DIR")|$BRANCH" in
  hq-*|*"|hq-"*|*"|"*/hq-*) ;;
  *) exit 0 ;;
esac

TRANSCRIPT="$(printf '%s' "$INPUT" | jq -r '.transcript_path // empty' 2>/dev/null || true)"
SESSION="$(printf '%s' "$INPUT" | jq -r '.session_id // empty' 2>/dev/null || true)"
[ -n "$TRANSCRIPT" ] && [ -f "$TRANSCRIPT" ] || exit 0
# Ohne session_id: Transcript-Name als Kennung (je Session eindeutig).
[ -z "$SESSION" ] && SESSION="$(basename "$TRANSCRIPT" .jsonl)"
KENNUNG="hq-kontext-$(printf '%s' "$SESSION" | LC_ALL=C tr -cd 'A-Za-z0-9_-' | cut -c1-64)"

STATE_DIR="$PROJECT_DIR/.claude/state"
MARKER="$STATE_DIR/$KENNUNG"
# Ersatz-Merker im Temp, falls .claude/state nicht beschreibbar ist – sonst
# käme der Hinweis bei jedem Prompt statt einmal.
MARKER_TMP="${TMPDIR:-/tmp}/$KENNUNG"
[ -f "$MARKER" ] || [ -f "$MARKER_TMP" ] && exit 0

# Bytes seit der letzten Compaction (Compact-Grenze bzw. Zusammenfassung).
LETZTE=$(grep -nE '"compact_boundary"|"isCompactSummary":[[:space:]]*true' "$TRANSCRIPT" 2>/dev/null | tail -1 | cut -d: -f1)
if [ -n "$LETZTE" ]; then
  BYTES=$(tail -n +"$LETZTE" "$TRANSCRIPT" | wc -c | tr -d ' ')
else
  BYTES=$(wc -c < "$TRANSCRIPT" | tr -d ' ')
fi

FENSTER="${WORK_CONVENTION_HQ_FENSTER:-1000000}"
SCHWELLE="${WORK_CONVENTION_HQ_SCHWELLE:-60}"
case "$FENSTER" in ''|*[!0-9]*|0) exit 0 ;; esac
case "$SCHWELLE" in ''|*[!0-9]*|0) exit 0 ;; esac
TOKENS=$((BYTES / 4))
GRENZE=$((FENSTER * SCHWELLE / 100))
[ "$TOKENS" -ge "$GRENZE" ] || exit 0

{ mkdir -p "$STATE_DIR" 2>/dev/null && : > "$MARKER" 2>/dev/null; } || : > "$MARKER_TMP" 2>/dev/null || true
PROZENT=$((TOKENS * 100 / FENSTER))
cat <<MSG
🔄 HQ-Kontext ca. ${PROZENT} % (Schätzung). Zeit für eine frische HQ:
   1. HQ.md vollständig aktualisieren (Lage, offene Punkte, Unter-Sessions mit IDs, nächste Schritte).
   2. "/hq <projekt> wechsel" ausführen – eine frische HQ übernimmt vom HQ.md-Stand.
MSG
exit 0
