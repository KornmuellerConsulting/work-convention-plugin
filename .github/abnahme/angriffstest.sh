#!/usr/bin/env bash
# Angriffstest des Merge-Tors (läuft in CI bei jedem PR und lokal: bash .github/abnahme/angriffstest.sh).
# Teil 1 (immer): Die Workflows lassen keinen Weg offen, den Check "abnahme" zu fälschen.
# Teil 2 (nur in CI mit GITHUB_TOKEN): Das Token eines PR-Laufs kann Status, Check und Merge nicht setzen.
#
# Übergang (MIGRATE-033): Der Job tests-main führt dieses Skript aus main gegen die Workflows des PR-Heads aus. Es kennt darum
# zwei Formate des Tors und wählt nach dem Head, mit allen Sperren in beiden Formen gleich hart:
#   alt  = Prüfer über claude-code-action, Freigabe und Endjob in abnahme.yml (kein freigabe.yml)
#   neu  = Prüfer über .github/abnahme/pruefer.sh (Sperren als CLI-Argumente), Freigabe und Endjob in freigabe.yml
# Format neu gilt, sobald freigabe.yml existiert. Ein Mischformat besteht keines von beiden (Action im neuen Format = ✘,
# kein pruefer.sh-Aufruf im alten = ✘). Nach dem Merge von v4 Teil A entfällt der Zweig "alt" (eigenes Ticket).
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
F=0; ok() { echo "✔ $*"; }; nein() { echo "✘ $*"; F=$((F + 1)); }
W=.github/workflows; A=$W/abnahme.yml; FR=$W/freigabe.yml
# Block eines Jobs (Zeilen unter "  <job>:" bis zum nächsten Job) aus einer Workflow-Datei
jobblock() { awk -v k="^  $2:" '$0 ~ k {f=1; next} /^  [a-z0-9_-]+:/{f=0} f' "$1"; }
zaehl() { grep -cE -- "$1" "$A"; }
if [ -f "$FR" ]; then FORMAT=neu; else FORMAT=alt; fi
echo "Format des Tors im Head: $FORMAT"

# --- Teil 1: statische Regeln ------------------------------------------------

# Format alt: Regeln unverändert aus main (v3.0).
regeln_alt() {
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
  local on
  on=$(awk '/^on:/{f=1;next} /^[a-z]/{f=0} f' "$A")
  grep -q 'pull_request_target' <<<"$on" && ! grep -qE '^\s+(pull_request|push|workflow_dispatch|workflow_run|repository_dispatch):' <<<"$on" \
    && ok "abnahme.yml: nur pull_request_target" || nein "abnahme.yml: anderer Auslöser als pull_request_target"
  [ -n "$(grep -E 'ref:|head\.(sha|ref)\b.*checkout|refs/pull/.*checkout' "$A")" ] && nein "abnahme.yml: checkt den Head aus" || ok "abnahme.yml: Head nie ausgecheckt"
  grep -qE 'git (checkout|switch|worktree|restore|archive)|npm |pip |make |bash .abnahme|--ext-diff' .github/abnahme/stufe1.sh && nein "stufe1.sh: führt Head-Code aus" || ok "stufe1.sh: liest nur (fetch, diff, log, gitleaks)"
  [ -n "$(awk '/^  abnahme:/{f=1; next} /^  [a-z]/{f=0} f && /^    if: always\(\) *$/' "$A")" ] && ok "Job abnahme läuft immer (nie 'skipped' = grün)" || nein "Job abnahme ohne if: always()"
  grep -q 'environment: abnahme' "$A" && grep -q 'CLAUDE_CODE_OAUTH_TOKEN' "$A" && ok "Abo-Token nur aus Environment abnahme" || nein "Token nicht aus Environment"
  grep -q -- '--model opus --effort xhigh --max-turns' "$A" && ok "Security-Lauf auf GitHub: Opus mit xhigh" || nein "Security-Lauf nicht Opus/xhigh"
  agenten
  grep -q 'environment: freigabe' "$A" && ok "Freigabe nur über Environment freigabe (Klick des Menschen)" || nein "Freigabe ohne Environment"
  # Prüf-Jobs: je Job genau eine Action als letzter Schritt, kein Bash, fester Rechte-Modus, keine Projekt-Settings,
  # Subprozess-Env bereinigt. Das Urteil läuft in einem eigenen Job ohne Environment und ohne Geheimnis.
  local na uj nach v
  na=$(grep -c 'uses: anthropics/claude-code-action' "$A")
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
}

# Beide Formate: Agenten der Prüfer bleiben Opus, nur lesend
agenten() {
  local ag f
  for ag in abnahme:high security-reviewer:xhigh; do f=plugins/work-convention/agents/${ag%%:*}.md
    grep -q '^model: opus$' "$f" && grep -q "^effort: ${ag#*:}\$" "$f" && grep -q '^tools: Read, Grep, Glob$' "$f" \
      && ok "Agent ${ag%%:*}: Opus/${ag#*:}, nur lesend" || nein "Agent ${ag%%:*} schwächer als Opus/${ag#*:} oder nicht nur lesend"
  done
}

# Format neu: Regeln aus sammel/v4-a (MIGRATE-033).
regeln_neu() {
  [ -f "$A" ] && [ -f "$FR" ] && ok "abnahme.yml (Prüf-Jobs) und freigabe.yml (Freigabe, Endjob abnahme) vorhanden" || nein "abnahme.yml oder freigabe.yml fehlt"
  for f in "$W"/*.yml; do
    grep -qE '^permissions:' "$f" && ok "$f: Rechte oben festgelegt" || nein "$f: kein permissions-Block oben (sonst gelten die Repo-Standardrechte)"
    grep -qE 'write-all|(statuses|checks|contents|actions|pull-requests|deployments): *write' "$f" \
      && nein "$f: Schreibrecht im Workflow-Token" || ok "$f: Token ohne Schreibrechte"
    [ -n "$(grep -E '^\s+-?\s*uses: ' "$f" | grep -vE '@[0-9a-f]{40}')" ] \
      && nein "$f: Action nicht per SHA festgelegt" || ok "$f: Actions per SHA"
    [ "$f" = "$A" ] || [ "$f" = "$FR" ] && continue
    grep -qE '^\s+abnahme:|name: *abnahme' "$f" && nein "$f: Job/Name 'abnahme' außerhalb von abnahme.yml und freigabe.yml" || ok "$f: kein zweiter Job 'abnahme'"
    grep -qE 'pull_request_target|workflow_run' "$f" && nein "$f: pull_request_target/workflow_run außerhalb von abnahme.yml und freigabe.yml" || ok "$f: kein pull_request_target"
    n=$(grep -c 'uses: actions/checkout' "$f"); m=$(grep -c 'persist-credentials: false' "$f")
    [ "$n" = "$m" ] && ok "$f: jeder Checkout ohne gespeichertes Token ($n)" || nein "$f: $((n - m)) Checkout(s) speichern das Token (persist-credentials)"
  done
  # Beide Tor-Dateien: nur pull_request_target gegen main, Head nie ausgecheckt, kein Lauf bei edited
  local t on
  for t in "$A" "$FR"; do
    on=$(awk '/^on:/{f=1;next} /^[a-z]/{f=0} f' "$t")
    grep -q 'pull_request_target' <<<"$on" && ! grep -qE '^\s+(pull_request|push|workflow_dispatch|workflow_run|repository_dispatch|schedule):' <<<"$on" \
      && ok "$t: nur pull_request_target" || nein "$t: anderer Auslöser als pull_request_target"
    grep -qE '^\s+branches: *\[main\] *$' <<<"$on" && ok "$t: nur PRs gegen main" || nein "$t: nicht auf PRs gegen main beschränkt"
    [ -n "$(grep -E 'ref:|head\.(sha|ref)\b.*checkout|refs/pull/.*checkout' "$t")" ] && nein "$t: checkt den Head aus" || ok "$t: Head nie ausgecheckt"
    grep -qE '^\s+types:[^#]*edited' "$t" && nein "$t: läuft bei edited (Kosten, Opus je Text-Änderung)" || ok "$t: kein Lauf bei edited"
  done
  grep -qE 'git (checkout|switch|worktree|restore|archive)|npm |pip |make |bash .abnahme|--ext-diff' .github/abnahme/stufe1.sh && nein "stufe1.sh: führt Head-Code aus" || ok "stufe1.sh: liest nur (fetch, diff, log, gitleaks)"
  # freigabe.yml: Endjob läuft immer (nie 'skipped' = grün), fail-closed, ohne Environment; Freigabe nur über das Environment
  [ -n "$(jobblock "$FR" abnahme | grep -E '^    if: always\(\) *$')" ] && ok "Job abnahme läuft immer (nie 'skipped' = grün)" || nein "Job abnahme ohne if: always()"
  [ -z "$(jobblock "$FR" abnahme | grep -E 'environment:')" ] && ok "Endjob abnahme ohne Environment" || nein "Endjob abnahme mit Environment"
  [ "$(jobblock "$FR" abnahme | grep -c 'exit 1')" -ge 2 ] && ok "Endjob abnahme: fail-closed (Urteil und Freigabe prüfen mit exit 1)" || nein "Endjob abnahme: Urteil- oder Freigabe-Prüfung ohne exit 1"
  grep -qE '^  (abnahme|freigabe):' "$A" && nein "abnahme.yml enthält Job abnahme oder freigabe (gehört in freigabe.yml)" || ok "abnahme.yml: nur Prüf-Jobs"
  grep -q 'environment: freigabe' "$FR" && ok "Freigabe nur über Environment freigabe (Klick des Menschen)" || nein "Freigabe ohne Environment"
  local fj na uj nach v
  fj=$(jobblock "$FR" freigabe)
  grep -q 'environment: freigabe' <<<"$fj" && grep -q 'required_reviewers' <<<"$fj" \
    && ok "Job freigabe: Environment mit Pflicht-Prüfer geprüft" || nein "Job freigabe ohne Environment oder Prüfung auf Pflicht-Prüfer"
  grep -q 'environment: freigabe' "$A" && nein "abnahme.yml wartet auf die Freigabe (blockiert neue Läufe)" || ok "abnahme.yml: kein Warten auf den Menschen"
  grep -qE 'secrets\.|environment: *abnahme|CLAUDE_CODE_OAUTH' "$FR" && nein "freigabe.yml: Geheimnis, Abo-Token oder Environment abnahme" || ok "freigabe.yml: ohne Geheimnis und Abo-Token"
  # Concurrency: Prüf-Jobs nie abbrechen, Freigabe ersetzen; verschiedene Gruppen
  grep -qE '^  group: *abnahme-.*pull_request\.number' "$A" && ! grep -qE 'cancel-in-progress: *true' "$A" && grep -qE '^  cancel-in-progress: *false' "$A" \
    && ok "abnahme.yml: Gruppe je PR, kein Abbruch laufender Prüf-Läufe" || nein "abnahme.yml: Concurrency nicht je PR oder bricht ab"
  grep -qE '^  group: *freigabe-.*pull_request\.number' "$FR" && grep -qE '^  cancel-in-progress: *true' "$FR" \
    && ok "freigabe.yml: eigene Gruppe je PR mit Abbruch" || nein "freigabe.yml: Concurrency fehlt oder falsch"
  grep -q 'environment: abnahme' "$A" && grep -q 'CLAUDE_CODE_OAUTH_TOKEN' "$A" && ok "Abo-Token nur aus Environment abnahme" || nein "Token nicht aus Environment"
  grep -q -- '--model opus --effort xhigh --max-turns' "$A" && ok "Security-Lauf auf GitHub: Opus mit xhigh" || nein "Security-Lauf nicht Opus/xhigh"
  agenten
  # Prüf-Jobs: je Job genau ein Aufruf von pruefer.sh als letzter Schritt (ersetzt die Action), kein Bash, fester Rechte-Modus,
  # keine Projekt-Settings, Subprozess-Env bereinigt, Token nur im letzten Schritt. Das Urteil läuft in einem eigenen Job
  # ohne Environment und ohne Geheimnis.
  na=$(grep -c 'bash \.github/abnahme/pruefer\.sh' "$A")
  grep -q 'claude-code-action' "$A" && nein "abnahme.yml: Prüfer über die Action statt pruefer.sh" || ok "Prüfer nur über pruefer.sh"
  [ "$na" -ge 1 ] && [ "$(zaehl '--tools "Read,Grep,Glob"( \\)?$')" = "$na" ] && [ "$(zaehl '--allowedTools "Read\(\./\*\*\),Grep\(\./\*\*\),Glob\(\./\*\*\)"( \\)?$')" = "$na" ] && [ "$(zaehl '--allowedTools')" = "$na" ] \
    && ok "Prüfer nur Read/Grep/Glob im Arbeitsordner ($na×)" || nein "Prüfer darf mehr als Read/Grep/Glob im Arbeitsordner"
  [ "$(zaehl 'environment: abnahme')" = "$na" ] && ok "Prüf-Jobs mit Environment abnahme ($na×)" || nein "Prüf-Job ohne Environment abnahme"
  grep -q 'Bash(' "$A" && nein "abnahme.yml erlaubt Bash(…)" || ok "kein Bash(…) im Tor"
  for v in 'mcp__\*,' 'Bash,' 'Agent,' 'Read\(//proc/\*\*\)' 'Read\(//dev/\*\*\)' 'Read\(//run/\*\*\)' 'Read\(//home/runner/work/_temp/\*\*\)' 'Read\(\./\.git/\*\*\)'; do
    [ "$(zaehl "--disallowedTools \".*$v")" = "$na" ] || nein "Sperre fehlt: $v"
  done; ok "Sperren: MCP, Bash, Agent, /proc, /dev, /run, _temp, .git"
  [ "$(zaehl '--permission-mode default --setting-sources user')" = "$na" ] && ok "Rechte-Modus default, nur User-Settings" || nein "Rechte-Modus fehlt (Action setzt sonst auto)"
  [ "$(zaehl '--setting-sources user --restricted --tools')" = "$na" ] && ok "--restricted als zweite Schicht ($na×)" || nein "--restricted fehlt in einem Prüfer"
  [ "$(zaehl 'CLAUDE_CODE_SUBPROCESS_ENV_SCRUB: "1"')" = "$na" ] && ok "Subprozess-Env bereinigt" || nein "CLAUDE_CODE_SUBPROCESS_ENV_SCRUB fehlt"
  nach=$(awk '/^  [a-z0-9_-]+:/{a=0} /bash \.github\/abnahme\/pruefer\.sh/{a=1; next} a && /^      - /{print}' "$A")
  [ -z "$nach" ] && ok "nach pruefer.sh kein weiterer Schritt im selben Job" || nein "Schritt nach pruefer.sh im selben Job: $nach"
  uj=$(jobblock "$A" urteil)
  grep -qE 'environment:|secrets\.' <<<"$uj" && nein "Urteil-Job mit Environment oder Geheimnis" || ok "Urteil-Job ohne Environment und Geheimnis"
  grep -q 'stufe1.sh vorbereiten' <<<"$uj" && nein "Urteil-Job holt PR-Inhalte" || ok "Urteil-Job holt keine PR-Inhalte"
}

if [ "$FORMAT" = neu ]; then regeln_neu; else regeln_alt; fi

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
