#!/usr/bin/env bash
# routing-verifizieren.sh — Model-Routing belegen (v4 P1, MIGRATE-028). Liest nur, ändert nichts, sendet nichts.
#   routing-verifizieren.sh                       Agenten: Frontmatter gegen die Soll-Tabelle (statisch, ohne Modell)
#   routing-verifizieren.sh --session NAME=SOLL=TRANSKRIPT …
#                                                 Sessions: Modell-ID der letzten Antwort im Transkript gegen Soll (opus|sonnet|haiku)
#                                                 z. B. --session HQ=opus=~/.claude/projects/<slug>/<session>.jsonl
#   routing-verifizieren.sh --live                Agenten: differenzieller Lauf mit `claude --agent` (kostet Tokens, siehe docs/MODEL_ROUTING.md)
#   routing-verifizieren.sh --kurz                eine Zeile (für den Healthcheck)
# Exit 0 nur, wenn alles auf Soll ist. Die Soll-Tabelle steht hier und in docs/MODEL_ROUTING.md (Test: test-runner.sh).
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOLL="abnahme:opus:high security-reviewer:opus:xhigh solver:opus:xhigh deployer:opus:high
builder:sonnet:high debugger:sonnet:high tester:sonnet:high researcher:sonnet:medium reviewer:sonnet:-
runner:haiku:low scout:haiku:low"
KURZ=""; LIVE=""; SESS=()
while [ $# -gt 0 ]; do case "$1" in
  --kurz) KURZ=1 ;; --live) LIVE=1 ;;
  --session) shift; SESS+=("${1:-}") ;;
  *) echo "Aufruf: siehe Kopf von $0" >&2; exit 64 ;;
esac; shift; done
F=0; N=0
zeile() { [ -n "$KURZ" ] || printf '%s\n' "$1"; }
fm() { sed -n '/^---$/,/^---$/p' "$ROOT/agents/$1.md" | grep -E "^$2:" | head -1 | sed -E "s/^$2:[[:space:]]*//; s/[[:space:]]+$//"; }

zeile "═══ Agenten: Frontmatter gegen Soll ═══"
for a in $SOLL; do
  IFS=: read -r n m e <<<"$a"; N=$((N + 1))
  [ -f "$ROOT/agents/$n.md" ] || { zeile "  ❌ $n: Datei fehlt"; F=$((F + 1)); continue; }
  gm=$(fm "$n" model); ge=$(fm "$n" effort); ge="${ge:--}"
  if [ "$gm" = "$m" ] && [ "$ge" = "$e" ]; then zeile "  ✅ $(printf '%-18s' "$n") Soll $m/$e, Frontmatter $gm/$ge"
  else zeile "  ❌ $(printf '%-18s' "$n") Soll $m/$e, Frontmatter ${gm:-?}/$ge"; F=$((F + 1)); fi
done
for f in "$ROOT"/agents/*.md; do   # jeder Agent braucht einen Soll-Eintrag
  n=$(basename "$f" .md); case " $SOLL " in *" $n:"*|*$'\n'"$n:"*) ;; *) zeile "  ❌ $n: kein Eintrag in der Soll-Tabelle"; F=$((F + 1)) ;; esac
done

if [ -n "$LIVE" ]; then
  zeile "═══ Live: welches Modell nutzt Claude Code wirklich (Debug-Log, differenziell) ═══"
  W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
  for a in $SOLL; do
    IFS=: read -r n m _ <<<"$a"
    (cd "$W" && claude --plugin-dir "$ROOT" --agent "$n" --debug-file "$W/m-$n.log" -p "Antworte nur: OK" </dev/null >/dev/null 2>&1)
    got=$(grep -oE 'model=claude-[a-z0-9.-]+' "$W/m-$n.log" 2>/dev/null | head -1 | sed 's/model=//'); bad=$(grep -c "invalid effort" "$W/m-$n.log" 2>/dev/null)
    case "$got" in *"$m"*) [ "${bad:-0}" = 0 ] && zeile "  ✅ $(printf '%-18s' "$n") $m → $got" || { zeile "  ❌ $n: invalid effort"; F=$((F + 1)); } ;;
      *) zeile "  ❌ $(printf '%-18s' "$n") Soll $m, gemessen ${got:-NICHT GEFUNDEN}"; F=$((F + 1)) ;; esac
  done
fi

if [ "${#SESS[@]}" -gt 0 ]; then
  zeile "═══ Sessions: Modell-ID der letzten Antwort im Transkript ═══"
  for s in "${SESS[@]}"; do
    IFS='=' read -r name soll tr <<<"$s"; tr="${tr/#\~/$HOME}"; N=$((N + 1))
    if [ -z "$name" ] || [ -z "$soll" ] || [ ! -f "$tr" ]; then zeile "  ❌ ${name:-?}: Transkript '${tr:-?}' fehlt (Form NAME=SOLL=TRANSKRIPT)"; F=$((F + 1)); continue; fi
    ist=$(tail -n 400 "$tr" | jq -Rr 'fromjson? | select(.type=="assistant") | .message.model // empty' 2>/dev/null | grep -E '^claude' | tail -1)
    case "$ist" in *"$soll"*) zeile "  ✅ $(printf '%-8s' "$name") Soll $soll, Ist $ist" ;;
      *) zeile "  ❌ $(printf '%-8s' "$name") Soll $soll, Ist ${ist:-unbekannt}"; F=$((F + 1)) ;; esac
  done
fi

if [ -n "$KURZ" ]; then
  [ "$F" = 0 ] && echo "$N Agenten/Sessions auf Soll" || echo "$F von $N Agenten/Sessions weichen vom Soll ab (routing-verifizieren.sh)"
else echo "═══ $((N - F)) / $N auf Soll ═══"; fi
[ "$F" = 0 ]
