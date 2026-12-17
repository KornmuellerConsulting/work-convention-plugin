#!/usr/bin/env bash
# hq-wechsel-tor.sh — PreToolUse für „Skill“ (MIGRATE-032, v4 P4): der Skill hq-wechsel (für das Modell aufrufbar) läuft nur, wenn
#  (a) der aktuelle Turn vom Menschen kommt (letzte Eingabe im Transkript, die kein tool_result ist, hat origin.kind = human; das
#      Feld origin, nie Text im Inhalt, und frühere Turns des Menschen zählen nicht), ODER
#  (b) eine gültige Marke .claude/state/hq-wechsel-marke da ist (schreibt ruhe-wache.sh; echte Datei, Zeile 1 = Unix-Sekunden,
#      nicht in der Zukunft, höchstens 2 h alt). Das Tor verbraucht die Marke beim Freigeben, sie gilt einmal.
# Sonst Exit 2 mit Hinweis. Andere Skills bleiben frei. Fail-closed nur für hq-wechsel: ohne jq kann das Tor nichts prüfen.
# Kein onFailure „block“ in hooks.json (das bliebe den Wachen in guards.sh vorbehalten): Das Tor sichert sich selbst, ein Absturz
# nach der Erkennung von hq-wechsel endet über den EXIT-Trap mit Exit 2.
set -uo pipefail
IN=$(cat 2>/dev/null); fertig=""
block() { fertig=1; printf '🚫 BLOCKED: %s\n' "$*" >&2; exit 2; }
command -v jq >/dev/null 2>&1 || block "jq fehlt – das hq-wechsel-Tor kann nicht prüfen."
SKILL=$(jq -r 'select(.tool_name == "Skill") | .tool_input.skill // empty' <<<"$IN" 2>/dev/null)
case "$SKILL" in hq-wechsel|work-convention:hq-wechsel) ;; *) exit 0 ;; esac
trap '[ -n "$fertig" ] || { echo "🚫 BLOCKED: hq-wechsel-Tor abgestürzt, nicht freigegeben." >&2; exit 2; }' EXIT
frei() { fertig=1; exit 0; }

P=$(jq -r '.cwd // empty' <<<"$IN" 2>/dev/null); [ -d "$P" ] || P="${CLAUDE_PROJECT_DIR:-$PWD}"
TOP=$(git -C "$P" rev-parse --show-toplevel 2>/dev/null) && P="$TOP"
S="$P/.claude/state"; MK="$S/hq-wechsel-marke"

# (a) Kommt der aktuelle Turn vom Menschen?
T=$(jq -r '.transcript_path // empty' <<<"$IN" 2>/dev/null)
if [ -n "$T" ] && [ -f "$T" ]; then
  # Letzte Eingabe der Hauptkette, die kein tool_result und keine Meta-Zeile ist: ihre Herkunft entscheidet.
  HERKUNFT=$(tail -n 2000 "$T" 2>/dev/null | jq -Rr 'fromjson? | select(type == "object" and .type == "user" and (.isSidechain | not) and (.isMeta | not))
    | select((.message.content | type) != "array" or ([.message.content[]? | select(type == "object" and .type == "tool_result")] | length) == 0)
    | if (.origin | type) == "object" then (.origin.kind // "ohne") else "ohne" end' 2>/dev/null | tail -n 1)
  if [ "$HERKUNFT" = human ]; then
    { [ -L "$P/.claude" ] || [ -L "$S" ] || [ -L "$MK" ]; } || rm -f "$MK" 2>/dev/null   # eine offene Marke ist damit erledigt
    frei
  fi
fi

# (b) gültige Marke?
sl=""; { [ -L "$P/.claude" ] || [ -L "$S" ] || [ -L "$MK" ]; } && sl=1
if [ -z "$sl" ] && [ -f "$MK" ]; then
  Z=$(head -n 1 "$MK" 2>/dev/null | tr -d '[:space:]'); JETZT=$(date +%s)
  case "$Z" in ''|*[!0-9]*) Z="" ;; esac
  if [ -n "$Z" ] && [ "$Z" -le "$JETZT" ] && [ $((JETZT - Z)) -le 7200 ]; then
    rm -f "$MK" 2>/dev/null; frei
  fi
fi
block "hq-wechsel läuft nur, wenn der Mensch es in diesem Turn verlangt oder die Ruhe-Wache eine frische Marke (.claude/state/hq-wechsel-marke, höchstens 2 h alt, einmalig) gelegt hat. Beides fehlt: nicht wechseln, die Meldung gehört nicht zu einem Wechsel-Auftrag."
