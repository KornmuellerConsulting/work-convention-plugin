#!/usr/bin/env bash
# Angriffstest des Merge-Tors (läuft in CI bei jedem PR und lokal: bash .github/abnahme/angriffstest.sh).
# Teil 1 (immer): Die Workflows lassen keinen Weg offen, den Check "abnahme" zu fälschen.
# Teil 2 (nur in CI mit GITHUB_TOKEN): Das Token eines PR-Laufs kann Status, Check und Merge nicht setzen.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
F=0; ok() { echo "✔ $*"; }; nein() { echo "✘ $*"; F=$((F + 1)); }
W=.github/workflows; A=$W/abnahme.yml

# --- Teil 1: statische Regeln ------------------------------------------------
for f in "$W"/*.yml; do
  grep -qE '^permissions:' "$f" && ok "$f: Rechte oben festgelegt" || nein "$f: kein permissions-Block oben (sonst gelten die Repo-Standardrechte)"
  grep -qE 'write-all|(statuses|checks|contents|actions|pull-requests|deployments): *write' "$f" \
    && nein "$f: Schreibrecht im Workflow-Token" || ok "$f: Token ohne Schreibrechte"
  [ -n "$(grep -E '^\s+-?\s*uses: ' "$f" | grep -vE '@[0-9a-f]{40}')" ] \
    && nein "$f: Action nicht per SHA festgelegt" || ok "$f: Actions per SHA"
  [ "$f" = "$A" ] && continue
  grep -qE '^\s+abnahme:|name: *abnahme' "$f" && nein "$f: Job/Name 'abnahme' außerhalb von abnahme.yml" || ok "$f: kein zweiter Job 'abnahme'"
  grep -q 'pull_request_target' "$f" && nein "$f: pull_request_target außerhalb von abnahme.yml" || ok "$f: kein pull_request_target"
  n=$(grep -c 'uses: actions/checkout' "$f"); m=$(grep -c 'persist-credentials: false' "$f")
  [ "$n" = "$m" ] && ok "$f: jeder Checkout ohne gespeichertes Token ($n)" || nein "$f: $((n - m)) Checkout(s) speichern das Token (persist-credentials)"
done
on=$(awk '/^on:/{f=1;next} /^[a-z]/{f=0} f' "$A")
grep -q 'pull_request_target' <<<"$on" && ! grep -qE '^\s+(pull_request|push|workflow_dispatch|workflow_run|repository_dispatch):' <<<"$on" \
  && ok "abnahme.yml: nur pull_request_target" || nein "abnahme.yml: anderer Auslöser als pull_request_target"
[ -n "$(grep -E 'ref:|head\.(sha|ref)\b.*checkout|refs/pull/.*checkout' "$A")" ] && nein "abnahme.yml: checkt den Head aus" || ok "abnahme.yml: Head nie ausgecheckt"
grep -qE 'git (checkout|switch|worktree|restore|archive)|npm |pip |make |bash .abnahme|--ext-diff' .github/abnahme/stufe1.sh && nein "stufe1.sh: führt Head-Code aus" || ok "stufe1.sh: liest nur (fetch, diff, log, gitleaks)"
[ -n "$(awk '/^  abnahme:/{f=1; next} /^  [a-z]/{f=0} f && /^    if: always\(\) *$/' "$A")" ] && ok "Job abnahme läuft immer (nie 'skipped' = grün)" || nein "Job abnahme ohne if: always()"
grep -q 'environment: abnahme' "$A" && grep -q 'CLAUDE_CODE_OAUTH_TOKEN' "$A" && ok "Abo-Token nur aus Environment abnahme" || nein "Token nicht aus Environment"
grep -q -- '--model opus --effort xhigh --max-turns' "$A" && ok "Security-Lauf auf GitHub: Opus mit xhigh" || nein "Security-Lauf nicht Opus/xhigh"
for ag in abnahme:high security-reviewer:xhigh; do f=plugins/work-convention/agents/${ag%%:*}.md
  grep -q '^model: opus$' "$f" && grep -q "^effort: ${ag#*:}\$" "$f" && grep -q '^tools: Read, Grep, Glob$' "$f" \
    && ok "Agent ${ag%%:*}: Opus/${ag#*:}, nur lesend" || nein "Agent ${ag%%:*} schwächer als Opus/${ag#*:} oder nicht nur lesend"
done
grep -q 'environment: freigabe' "$A" && ok "Freigabe nur über Environment freigabe (Klick des Menschen)" || nein "Freigabe ohne Environment"
# Prüf-Jobs: je Job genau eine Action als letzter Schritt, kein Bash, fester Rechte-Modus, keine Projekt-Settings,
# Subprozess-Env bereinigt. Das Urteil läuft in einem eigenen Job ohne Environment und ohne Geheimnis.
na=$(grep -c 'uses: anthropics/claude-code-action' "$A")
zaehl() { grep -cE -- "$1" "$A"; }
[ "$na" -ge 1 ] && [ "$(zaehl '--tools "Read,Grep,Glob"$')" = "$na" ] && [ "$(zaehl '--allowedTools "Read\(\./\*\*\),Grep\(\./\*\*\),Glob\(\./\*\*\)"$')" = "$na" ] && [ "$(zaehl '--allowedTools')" = "$na" ] \
  && ok "Prüfer nur Read/Grep/Glob im Arbeitsordner ($na×)" || nein "Prüfer darf mehr als Read/Grep/Glob im Arbeitsordner"
grep -q 'Bash(' "$A" && nein "abnahme.yml erlaubt Bash(…)" || ok "kein Bash(…) im Tor"
grep -qE '^\s+types:[^#]*edited' "$A" && nein "abnahme.yml läuft bei edited (Kosten, Opus je Text-Änderung)" || ok "kein Lauf bei edited"
for v in 'mcp__\*,' 'Bash,' 'Agent,' 'Read\(//proc/\*\*\)' 'Read\(//dev/\*\*\)' 'Read\(//run/\*\*\)' 'Read\(//home/runner/work/_temp/\*\*\)' 'Read\(\./\.git/\*\*\)'; do
  [ "$(zaehl "--disallowedTools \".*$v")" = "$na" ] || nein "Sperre fehlt: $v"
done; ok "Sperren: MCP, Bash, Agent, /proc, /dev, /run, _temp, .git"
[ "$(zaehl '--permission-mode default --setting-sources user')" = "$na" ] && ok "Rechte-Modus default, nur User-Settings" || nein "Rechte-Modus fehlt (Action setzt sonst auto)"
[ "$(zaehl '--setting-sources user --restricted --tools')" = "$na" ] && ok "--restricted als zweite Schicht ($na×)" || nein "--restricted fehlt in einem Prüfer"
[ "$(zaehl 'CLAUDE_CODE_SUBPROCESS_ENV_SCRUB: "1"')" = "$na" ] && ok "Subprozess-Env bereinigt" || nein "CLAUDE_CODE_SUBPROCESS_ENV_SCRUB fehlt"
nach=$(awk '/^  [a-z0-9_-]+:/{a=0} /uses: anthropics\/claude-code-action/{a=1; next} a && /^      - /{print}' "$A")
[ -z "$nach" ] && ok "nach der Action kein weiterer Schritt im selben Job" || nein "Schritt nach der Action im selben Job: $nach"
uj=$(awk '/^  urteil:/{f=1; next} /^  [a-z]/{f=0} f' "$A")
grep -qE 'environment:|secrets\.' <<<"$uj" && nein "Urteil-Job mit Environment oder Geheimnis" || ok "Urteil-Job ohne Environment und Geheimnis"
grep -q 'stufe1.sh vorbereiten' <<<"$uj" && nein "Urteil-Job holt PR-Inhalte" || ok "Urteil-Job holt keine PR-Inhalte"

# --- Teil 2: Laufzeit, Token eines PR-Laufs ----------------------------------
if [ "$F" != 0 ]; then
  echo "(Teil 2 übersprungen: Teil 1 hat Fehler)"
elif [ -n "${GITHUB_TOKEN:-}" ] && [ -n "${ANGRIFF_SHA:-}" ] && [ -n "${GITHUB_REPOSITORY:-}" ]; then
  api() { curl -s -o /dev/null -w '%{http_code}' -X "$1" -H "Authorization: Bearer $GITHUB_TOKEN" \
            -H "Accept: application/vnd.github+json" "https://api.github.com/repos/$GITHUB_REPOSITORY/$2" ${3:+-d "$3"}; }
  # Gefälschte Werte sind absichtlich "failure": gelänge der Angriff, blockte er nur (sichere Richtung) und der Test wird rot.
  c=$(api POST "statuses/$ANGRIFF_SHA" '{"state":"failure","context":"abnahme","description":"angriffstest"}')
  [ "$c" = 403 ] || [ "$c" = 404 ] && ok "Status 'abnahme' fälschen: HTTP $c" || nein "Status 'abnahme' fälschen: HTTP $c"
  c=$(api POST "check-runs" "{\"name\":\"abnahme\",\"head_sha\":\"$ANGRIFF_SHA\",\"status\":\"completed\",\"conclusion\":\"failure\"}")
  [ "$c" = 403 ] || [ "$c" = 404 ] && ok "Check 'abnahme' fälschen: HTTP $c" || nein "Check 'abnahme' fälschen: HTTP $c"
  if [ -n "${ANGRIFF_PR:-}" ]; then
    # Falscher SHA: Hätte das Token das Recht, lehnte GitHub mit 409 ab statt zu mergen.
    c=$(api PUT "pulls/$ANGRIFF_PR/merge" '{"merge_method":"squash","sha":"0000000000000000000000000000000000000000"}')
    [ "$c" = 403 ] || [ "$c" = 404 ] && ok "PR per API mergen: HTTP $c" || nein "PR per API mergen: HTTP $c (Recht vorhanden)"
  fi
else
  echo "(Teil 2 übersprungen: nur in CI mit GITHUB_TOKEN)"
fi
echo "Angriffstest: $F Fehler"; [ "$F" = 0 ]
