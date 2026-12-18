#!/usr/bin/env bash
# Beschreibungsbudget als echte Test-Assertion (v4 P2, MIGRATE-030, #46 K3). healthcheck.sh warnt nur; dieser Test schlägt fehl.
# Grenzen: Skill-Beschreibung höchstens 300, Agent-Beschreibung höchstens 250 Zeichen (Ausnahmen wie im Healthcheck: der
# Skill abnahme und die Agents abnahme und security-reviewer, deren description unverändert bleibt), templates/CLAUDE.md
# höchstens 80 Zeilen. Jede description steht in der Frontmatter auf einer Zeile. Gemessen wird in Zeichen, nicht Bytes.
# Aufruf: bash test-beschreibungen.sh [Wurzel-des-Repos]   (ohne Argument: dieses Repo). Gibt alle gemessenen Werte aus.
set -uo pipefail
export LC_ALL=C.UTF-8 2>/dev/null || export LC_ALL=en_US.UTF-8 2>/dev/null || true
REPO="${1:-$(cd "$(dirname "$0")/../../../.." && pwd)}"
P="$REPO/plugins/work-convention"
F=0; T=0
erwarte() { T=$((T + 1)); if [ "$2" = "$3" ]; then echo "✔ $1"; else echo "✘ $1 (erwartet $2, bekommen $3)"; F=$((F + 1)); fi; }

beschreibung() { sed -n '2,/^---$/s/^description:[[:space:]]*//p' "$1" | head -1 | sed -e 's/^"//' -e 's/"[[:space:]]*$//' | sed -e "s/^'//" -e "s/'[[:space:]]*\$//"; }
zeichen() { printf '%s' "$1" | python3 -c 'import sys; print(len(sys.stdin.buffer.read().decode("utf-8")))'; }

SK=0; AG=0; N=0
for f in "$P"/skills/*/SKILL.md "$P"/agents/*.md; do
  [ -f "$f" ] || continue
  d=$(beschreibung "$f"); n=$(zeichen "$d"); N=$((N + 1))
  case "$f" in
    */skills/*) art=Skill; name=$(basename "$(dirname "$f")"); grenze=300; SK=$((SK + n)) ;;
    *)          art=Agent; name=$(basename "$f" .md);          grenze=250; AG=$((AG + n)) ;;
  esac
  erwarte "$art $name: description vorhanden" ja "$([ "$n" -gt 0 ] && echo ja || echo nein)"
  case "$art/$name" in
    Skill/abnahme|Agent/abnahme|Agent/security-reviewer) echo "  (ausgenommen: $art $name = $n Zeichen)"; continue ;;
  esac
  erwarte "$art $name: description $n ≤ $grenze Zeichen" ja "$([ "$n" -le "$grenze" ] && echo ja || echo nein)"
done
erwarte "mindestens ein Skill und ein Agent gemessen" ja "$([ "$SK" -gt 0 ] && [ "$AG" -gt 0 ] && echo ja || echo nein)"
echo "Gemessen: $N Beschreibungen, Summe Skills $SK Zeichen, Summe Agents $AG Zeichen"

V="$REPO/templates/CLAUDE.md"
Z=$(wc -l < "$V" | tr -d ' ')
erwarte "templates/CLAUDE.md $Z ≤ 80 Zeilen" ja "$([ -f "$V" ] && [ "$Z" -le 80 ] && echo ja || echo nein)"
echo "Gemessen: templates/CLAUDE.md $Z Zeilen"

echo "test-beschreibungen: $((T - F))/$T grün"; [ "$F" = 0 ]
