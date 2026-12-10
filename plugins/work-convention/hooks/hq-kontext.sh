#!/usr/bin/env bash
# =============================================================================
# hq-kontext.sh — UserPromptSubmit (v2.3)
#
# Frische HQ statt vollem Kontext: Misst in einer HQ-Session den Kontext-
# Füllstand aus der usage der letzten Antwort im Transcript (Rückfall:
# Bytes seit der letzten Compaction / 4). Ab der Schwelle (Standard 60 % eines 1M-Fensters) kommt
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
# Unterordner (z. B. nach cd src): auf die Worktree-Wurzel gehen.
_TOP="$(git -C "$PROJECT_DIR" rev-parse --show-toplevel 2>/dev/null || true)"
[ -n "$_TOP" ] && [ -f "$_TOP/HQ.md" ] && PROJECT_DIR="$_TOP"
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
_ID="$(printf '%s' "$SESSION" | LC_ALL=C tr -cd 'A-Za-z0-9_-' | cut -c1-64)"
[ -z "$_ID" ] && _ID="$(basename "$TRANSCRIPT" .jsonl | LC_ALL=C tr -cd 'A-Za-z0-9_-' | cut -c1-64)"
KENNUNG="hq-kontext-${_ID:-ohne-id}"

STATE_DIR="$PROJECT_DIR/.claude/state"
MARKER="$STATE_DIR/$KENNUNG"
# Ersatz-Merker im Temp, falls .claude/state nicht beschreibbar ist – sonst
# käme der Hinweis bei jedem Prompt statt einmal.
MARKER_TMP="${TMPDIR:-/tmp}/$KENNUNG"
[ -f "$MARKER" ] || [ -f "$MARKER_TMP" ] && exit 0

# Echter Kontext = usage der letzten Antwort (input + cache_read + cache_creation
# + output). Die Abnahme hat gemessen: Bytes/4 liegt wegen Verwaltungs-Zeilen im
# Transcript 2-12x zu hoch. Bytes/4 seit der letzten Compaction nur als Rückfall.
# v2.3.1: Eine Compaction-Grenze nach der letzten usage macht sie ungültig (sonst
# zählte direkt nach /compact noch der alte, volle Stand) -> Rückfall-Rechnung.
TOKENS=$(tail -n 500 "$TRANSCRIPT" 2>/dev/null | jq -r 'if ((.type=="system" and .subtype=="compact_boundary") or .isCompactSummary==true) then "C"
  elif (.type=="assistant" and .message.usage != null) then (.message.usage
  | ((.input_tokens//0)+(.cache_read_input_tokens//0)+(.cache_creation_input_tokens//0)+(.output_tokens//0))) else empty end' 2>/dev/null | tail -1)
ART="gemessen"
case "$TOKENS" in ''|*[!0-9]*)
  ART="Schätzung"
  LETZTE=$(grep -nE '"compact_boundary"|"isCompactSummary":[[:space:]]*true' "$TRANSCRIPT" 2>/dev/null | tail -1 | cut -d: -f1)
  if [ -n "$LETZTE" ]; then
    BYTES=$(tail -n +"$LETZTE" "$TRANSCRIPT" | wc -c | tr -d ' ')
  else
    BYTES=$(wc -c < "$TRANSCRIPT" | tr -d ' ')
  fi
  TOKENS=$((BYTES / 4)) ;;
esac

FENSTER="${WORK_CONVENTION_HQ_FENSTER:-1000000}"
SCHWELLE="${WORK_CONVENTION_HQ_SCHWELLE:-60}"
case "$FENSTER" in ''|*[!0-9]*) exit 0 ;; esac
case "$SCHWELLE" in ''|*[!0-9]*) exit 0 ;; esac
[ "${#FENSTER}" -le 9 ] && [ "${#SCHWELLE}" -le 3 ] || exit 0
FENSTER=$((10#$FENSTER)); SCHWELLE=$((10#$SCHWELLE))
[ "$FENSTER" -gt 0 ] && [ "$SCHWELLE" -gt 0 ] || exit 0
GRENZE=$((FENSTER * SCHWELLE / 100))
[ "$TOKENS" -ge "$GRENZE" ] || exit 0

{ mkdir -p "$STATE_DIR" && : > "$MARKER"; } 2>/dev/null || { : > "$MARKER_TMP"; } 2>/dev/null || true
PROZENT=$((TOKENS * 100 / FENSTER))
cat <<MSG
🔄 HQ-Kontext ca. ${PROZENT} % (${ART}). Zeit für eine frische HQ:
   1. HQ.md vollständig aktualisieren (Lage, offene Punkte, Unter-Sessions mit IDs, nächste Schritte).
   2. "/hq <projekt> wechsel" ausführen – eine frische HQ übernimmt vom HQ.md-Stand.
MSG
exit 0
