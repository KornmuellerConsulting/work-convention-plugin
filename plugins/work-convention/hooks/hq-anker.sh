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
# Unterordner (z. B. nach cd src): auf die Worktree-Wurzel gehen.
_TOP="$(git -C "$PROJECT_DIR" rev-parse --show-toplevel 2>/dev/null || true)"
[ -n "$_TOP" ] && [ -f "$_TOP/HQ.md" ] && PROJECT_DIR="$_TOP"
HQ_MD="$PROJECT_DIR/HQ.md"
# Nur eine echte Datei, keinem Symlink folgen.
[ -f "$HQ_MD" ] && [ ! -L "$HQ_MD" ] || exit 0

BRANCH="$(git -C "$PROJECT_DIR" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
case "$(basename "$PROJECT_DIR")|$BRANCH" in
  hq-*|*"|hq-"*|*"|"*/hq-*) ;;
  *) exit 0 ;;
esac

# v2.10.2 (PLUGIN-027): Gehört diese HQ.md überhaupt zu dieser Session? Die App kann einen
# Ordner wiederverwenden, in dem noch die HQ.md einer anderen (alten) HQ liegt. Zeile 2 nennt
# „Worktree: <pfad> · Branch: <branch>“. Passt Branch oder Worktree nicht, wird der Inhalt NICHT
# als eigener Stand geladen. Fehlt Zeile 2, ist sie ein Platzhalter oder unlesbar, oder ist HEAD
# detached: wie bisher laden (kein Fehlalarm in bestehenden HQs). Die Session-ID in Zeile 2 ist
# eine App-ID und mit der session_id der Hook-Eingabe nicht vergleichbar.
# Steuerzeichen raus, auf 120 Bytes kappen; iconv -c verwirft ein dabei zerschnittenes
# UTF-8-Zeichen (sonst stünde ein halbes Zeichen im Kontext).
_saeubern() { LC_ALL=C tr -d '\000-\037\177' | LC_ALL=C cut -b1-120 \
  | { if command -v iconv >/dev/null 2>&1; then iconv -f UTF-8 -t UTF-8 -c 2>/dev/null; else cat; fi; }; }
_Z2="$(sed -n '2p' "$HQ_MD" 2>/dev/null | tr -d '\r')"
_Z2_BRANCH="$(printf '%s' "$_Z2" | sed -n 's/.*Branch: \([^ ]*\).*/\1/p')"
_Z2_WT="$(printf '%s' "$_Z2" | sed -n 's/.*Worktree: //p' | sed -e 's/ · .*//' -e 's/ (.*//')"
_FREMD_B=""; _FREMD_W=""; _IST=""
case "$_Z2_BRANCH" in
  ''|'<'*|'('*) ;;
  *) [ -n "$BRANCH" ] && [ "$BRANCH" != "HEAD" ] && [ "$_Z2_BRANCH" != "$BRANCH" ] && _FREMD_B=1 ;;
esac
case "$_Z2_WT" in
  ''|'<'*|'('*) ;;
  *) _IST="$(cd -P "$PROJECT_DIR" 2>/dev/null && pwd)"; _SOLL="$(cd -P "$_Z2_WT" 2>/dev/null && pwd)"
     [ -n "$_IST" ] && [ "$_SOLL" != "$_IST" ] && _FREMD_W=1 ;;
esac
if [ -n "$_FREMD_B" ]; then
  _KOPF="$(head -n 1 "$HQ_MD" 2>/dev/null | sed 's/^# *//' | _saeubern)"
  printf '⚠️ HQ.md hier gehört zu %s (Branch %s), nicht zu dieser Session (Branch %s). Nicht übernehmen, außer ein Wechsel-Brief verlangt es.\n' \
    "${_KOPF:-?}" "$(printf '%s' "$_Z2_BRANCH" | _saeubern)" "$(printf '%s' "$BRANCH" | _saeubern)"
  exit 0
fi
if [ -n "$_FREMD_W" ]; then
  # Gleicher Branch (oder detached HEAD, dann ist der Branch nicht prüfbar), anderer Ordner:
  # meist verschoben oder umbenannt – oder eine Kopie. Auch bei detached HEAD wird gewarnt.
  if [ "$BRANCH" = "HEAD" ] || [ -z "$BRANCH" ]; then _BTXT="detached HEAD, Branch nicht prüfbar"
  else _BTXT="Branch $(printf '%s' "$BRANCH" | _saeubern) passt"; fi
  printf '⚠️ HQ.md hier nennt in Zeile 2 den Ordner %s, diese Session liegt in %s (%s). Nicht übernehmen, bis Zeile 2 geprüft und berichtigt ist, außer ein Wechsel-Brief verlangt es.\n' \
    "$(printf '%s' "$_Z2_WT" | _saeubern)" "$(printf '%s' "$_IST" | _saeubern)" "$_BTXT"
  exit 0
fi

SOURCE="$(printf '%s' "$INPUT" | jq -r '.source // empty' 2>/dev/null || true)"
MAX="${WORK_CONVENTION_HQ_ANKER_MAX:-8000}"
case "$MAX" in ''|*[!0-9]*) MAX=8000 ;; esac
[ "${#MAX}" -le 7 ] || MAX=8000
MAX=$((10#$MAX)); [ "$MAX" -gt 0 ] || MAX=8000
GROESSE=$(wc -c < "$HQ_MD" | tr -d ' ')

echo "🏠 HQ-Anker${SOURCE:+ ($SOURCE)} – Stand aus HQ.md:"
echo "----"
# Control-Chars raus (Datei ist Input), hart gekappt.
# iconv -c entfernt ein an der Grenze zerschnittenes UTF-8-Zeichen.
head -c "$MAX" "$HQ_MD" | LC_ALL=C tr -d '\000-\010\013\014\016-\037\177' \
  | { if command -v iconv >/dev/null 2>&1; then iconv -f UTF-8 -t UTF-8 -c 2>/dev/null; else cat; fi; }
echo ""
echo "----"
[ "$GROESSE" -gt "$MAX" ] && echo "(HQ.md gekürzt: $GROESSE Bytes, angezeigt $MAX Bytes – vollständig mit Read lesen.)"
echo "Du bist diese HQ. Arbeite vom obigen Stand aus weiter und halte HQ.md aktuell."
# v2.10.6 (PLUGIN-039): Cron-Wachen leben nur in der Session – nach Neustart neu anlegen.
echo "Wachen laut HQ.md (Abschnitt „Wachen“): CronList prüfen, fehlende sofort anlegen (HQ-Skill, Schritt 3b)."
exit 0
