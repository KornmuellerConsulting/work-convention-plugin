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
# pruefer.sh-Aufruf im alten = ✘, je mit eigener Regel). Nach dem Merge von v4 Teil A entfällt der Zweig "alt" (eigenes Ticket).
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
F=0; ok() { echo "✔ $*"; }; nein() { echo "✘ $*"; F=$((F + 1)); }
W=.github/workflows; A=$W/abnahme.yml; FR=$W/freigabe.yml; P=.github/abnahme/pruefer.sh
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
  grep -vE '^[[:space:]]*#' "$A" | grep -q 'pruefer\.sh' && nein "abnahme.yml (Format alt) ruft pruefer.sh auf (Mischformat)" || ok "abnahme.yml (Format alt): kein pruefer.sh-Aufruf"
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

# Format neu: pruefer.sh setzt die Sperren aus abnahme.yml durch (die Argumente stehen nur dort als Text, gelten tun sie erst,
# wenn pruefer.sh sie unverändert an claude weitergibt). Darum prüft der Angriffstest auch dieses Skript, statisch und
# bewusst eng: Wer pruefer.sh ändert, ändert diese Regeln im selben PR (Klasse tor). Sobald pruefer.sh in main liegt, kommt
# der Vergleich mit der Fassung aus origin/main dazu (Folgepunkt). Zeilen-Kommentare zählen nicht.
pruefer_neu() {
  local c n l o x
  [ -f "$P" ] || { nein "pruefer.sh fehlt"; return; }
  c=$(grep -vE '^[[:space:]]*#' "$P")
  # genau ein claude-Aufruf, mit "$@" unverändert und nur -p/--output-format json davor; nichts danach außer Umleitungen
  n=$(grep -cE '(^|[^[:alnum:]_./-])claude +(-|"|\$)' <<<"$c")
  l=$(grep -cE '(^|[^[:alnum:]_./-])claude +-p +--output-format json +"\$@"( +[0-9]*>[^ ]+)*[[:space:]]*$' <<<"$c")
  [ "$n" = 1 ] && [ "$l" = 1 ] && ok "pruefer.sh: genau ein claude-Aufruf, \"\$@\" unverändert" || nein "pruefer.sh: nicht genau ein claude-Aufruf mit \"\$@\" (Aufrufe: $n, davon unverändert: $l)"
  x=$(grep -E '(^|[^[:alnum:]_-])versuch +' <<<"$c" | grep -vE 'versuch +"\$@"')
  [ -z "$x" ] && grep -qE '(^|[^[:alnum:]_-])versuch +"\$@"' <<<"$c" && ok "pruefer.sh: jeder Versuch bekommt \"\$@\" unverändert" || nein "pruefer.sh: Versuch ohne \"\$@\": $x"
  grep -qE '(^|[^[:alnum:]_])(shift|eval|source)([^[:alnum:]_]|$)|set +--|(bash|sh|zsh) +-c|(^|[;&|] *)\. +[^ ]|(^|[^<])<<-?[ ]*["\\]?[[:alpha:]_]' <<<"$c" \
    && nein "pruefer.sh: verändert \"\$@\" oder führt Fremdtext aus (shift, set --, eval, source, bash -c, Heredoc)" || ok "pruefer.sh: kein shift/eval/source/bash -c/Heredoc"
  grep -qE -- '--(tools|allowedTools|disallowedTools|allowed-tools|disallowed-tools|permission-mode|dangerously[a-z-]*|allow-dangerously[a-z-]*|setting-sources|settings|restricted|mcp-config|add-dir|plugin-dir|model|effort|max-turns|json-schema|system-prompt|append-system-prompt|agents)|bypassPermissions|acceptEdits' <<<"$c" \
    && nein "pruefer.sh: setzt eigene Sperren, Rechte oder Modelle (Argumente kommen nur aus abnahme.yml)" || ok "pruefer.sh: keine eigenen --tools/--allowedTools/--permission-mode/--dangerously…"
  grep -qE '(^|[^[:alnum:]_])(CLAUDE_|ANTHROPIC_)[A-Z_]*=' <<<"$c" && nein "pruefer.sh: setzt eigene CLAUDE_/ANTHROPIC_-Variablen" || ok "pruefer.sh: keine eigenen CLAUDE_/ANTHROPIC_-Variablen"
  # Ausgabe ins Urteil: nur structured_output, structured_output_b64 (MIGRATE-038), abgebrochen, versuche – und nur über $OUT (= $GITHUB_OUTPUT)
  [ "$(grep -c 'GITHUB_OUTPUT' <<<"$c")" = 1 ] && grep -qE '^OUT="\$\{GITHUB_OUTPUT:-/dev/null\}"$' <<<"$c" && ! grep -qE 'GITHUB_(ENV|PATH|STATE)' <<<"$c" \
    && ok "pruefer.sh: GITHUB_OUTPUT nur als OUT, kein GITHUB_ENV/PATH/STATE" || nein "pruefer.sh: anderer Zugriff auf GITHUB_OUTPUT/ENV/PATH/STATE"
  o=$(grep -E '\$OUT|\$\{OUT' <<<"$c" | sed -E 's/echo "(abgebrochen=(ja|nein)|versuche=\$n|structured_output=\$so|structured_output_b64=\$b64)"//g; s/>> *"\$OUT"//g; s/[{};[:space:]]//g')
  [ -z "$o" ] && grep -qE '>> *"\$OUT"' <<<"$c" && ok "pruefer.sh: in die Ausgabe nur structured_output(_b64), abgebrochen, versuche" || nein "pruefer.sh: andere Ausgabe ins Urteil: $o"
  # b64 ist genau die Kodierung des Ergebnisses $so (eine Zeile), nichts anderes
  grep -qE '^b64=\$\(printf '"'"'%s'"'"' "\$so" \| base64 \| tr -d '"'"'\\n'"'"'\)$' <<<"$c" && [ "$(grep -c 'b64=' <<<"$c")" = 2 ] \
    && ok "pruefer.sh: structured_output_b64 ist die base64-Kodierung von \$so" || nein "pruefer.sh: structured_output_b64 stammt nicht aus base64 von \$so"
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
  # Work-Plugin: JEDE Änderung braucht den Klick eines Menschen (Justin, 19.12.): Job freigabe hängt nur am bestandenen
  # Urteil, der Endjob verlangt die Freigabe ohne Bedingung und steigt nicht vorher mit exit 0 aus.
  grep -qxE "    if: needs\.warten\.outputs\.bestanden == 'true' *" <<<"$fj" && ! grep -q 'outputs\.freigabe' <<<"$fj" \
    && ok "Job freigabe läuft bei jedem bestandenen Urteil (jede Änderung braucht den Klick)" || nein "Job freigabe an eine Bedingung außer bestanden geknüpft"
  ej=$(jobblock "$FR" abnahme)
  grep -qE '^          if \[ "\$F_RESULT" != success \]; then .*exit 1; fi' <<<"$ej" && ! grep -qE 'exit 0|F_RESULT=|FREIGABE"? *!?= *"?(true|false)' <<<"$ej" \
    && ok "Endjob verlangt die Freigabe immer" || nein "Endjob verlangt die Freigabe nur bedingt oder gar nicht"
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
  # Zeitlimit je Versuch: ohne PRUEFER_ZEIT begrenzt pruefer.sh nichts, das Job-Zeitlimit bricht dann beide Versuche und das Urteil ab.
  # Der Wert kommt nur aus der Ausgabe pruefzeit von Stufe 1 (stufe1.sh rechnet ihn klar unter timeout-minutes).
  [ "$(zaehl '^ +PRUEFER_ZEIT: *\$\{\{ *needs\.stufe1\.outputs\.pruefzeit *\}\}( +#.*)?$')" = "$na" ] && [ "$(zaehl 'PRUEFER_ZEIT')" = "$na" ] \
    && grep -qE '^ +pruefzeit: *\$\{\{ *steps\.s1\.outputs\.pruefzeit *\}\}' "$A" && grep -qE '^ *PRUEFZEIT=' .github/abnahme/stufe1.sh \
    && ok "PRUEFER_ZEIT in jedem Prüf-Job aus Stufe 1 gesetzt ($na×)" || nein "PRUEFER_ZEIT fehlt, ist nicht die Ausgabe pruefzeit von Stufe 1 oder Stufe 1 liefert sie nicht"
  uj=$(jobblock "$A" urteil)
  grep -qE 'environment:|secrets\.' <<<"$uj" && nein "Urteil-Job mit Environment oder Geheimnis" || ok "Urteil-Job ohne Environment und Geheimnis"
  grep -q 'stufe1.sh vorbereiten' <<<"$uj" && nein "Urteil-Job holt PR-Inhalte" || ok "Urteil-Job holt keine PR-Inhalte"
  # Check-Name "abnahme": entsteht auch aus einem Job-Anzeigenamen. Außer dem Endjob (Job-ID abnahme in freigabe.yml, ohne
  # eigenen name:) darf kein Job so heißen, und kein Job-Name darf ein Ausdruck sein (nicht prüfbar).
  x=$(grep -iE '^ {4}name: *["'"'"']?abnahme["'"'"']? *(#.*)?$' "$A"; awk '/^  [A-Za-z0-9_-]+:/{j=$1} j != "abnahme:"' "$FR" | grep -iE '^ {4}name: *["'"'"']?abnahme["'"'"']? *(#.*)?$')
  [ -z "$x" ] && ok "kein Job mit Anzeigename 'abnahme' neben dem Endjob" || nein "zweiter Check 'abnahme' möglich: Job mit name: abnahme (außer dem Endjob)"
  x=$(grep -E '^ {4}name:.*\$\{\{' "$A" "$FR")
  [ -z "$x" ] && ok "Job-Namen ohne Ausdruck" || nein "Job-Name als Ausdruck (Check-Name nicht prüfbar): $x"
  grep -qE '^  abnahme:' "$FR" && [ -z "$(jobblock "$FR" abnahme | grep -E '^    name:')" ] && ok "Endjob abnahme ohne eigenen name:" || nein "Endjob abnahme fehlt oder hat einen eigenen name:"
  # Abo-Token nur im Schritt mit pruefer.sh: nie auf Workflow- oder Job-Ebene, nie in einem anderen Schritt (z. B. stufe1.sh vorbereiten)
  # Jede Zeile auf Workflow-, Job-ID- oder Job-Schlüssel-Ebene (z. B. ein "env:" nach "steps:") schließt den Schritt ab; ein Token
  # dort oder in den Zeilen darunter ist ✘. Erlaubt ist das Token nur in einem Schritt, dessen run-Text "bash .github/abnahme/pruefer.sh"
  # als Befehl enthält (nur Leerraum, "- " oder "run:" davor; Kommentare zählen nicht).
  x=$(awk '
    /^[[:space:]]*#/ {next}
    /^[A-Za-z]/ || /^  [A-Za-z0-9_-]+:/ || /^    [A-Za-z]/ { fl(); s=0; if (/CLAUDE_CODE_OAUTH_TOKEN/) bad++; next }
    /^      - / { fl(); s=1; schritt=$0 "\n"; next }
    s { schritt = schritt $0 "\n"; next }
    /CLAUDE_CODE_OAUTH_TOKEN/ { bad++ }
    function befehl(t,   n, i, z, v) {
      n = split(t, z, "\n")
      for (i = 1; i <= n; i++)
        if (match(z[i], /bash \.github\/abnahme\/pruefer\.sh/)) { v = substr(z[i], 1, RSTART - 1); if (v ~ /^[ \t]*(- )?(run:[ \t]*([|>][-+]?[ \t]*)?)?$/) return 1 }
      return 0 }
    function fl() { if (s && schritt ~ /CLAUDE_CODE_OAUTH_TOKEN/ && !befehl(schritt)) bad++; schritt="" }
    END { fl(); print bad + 0 }' "$A")
  [ "$x" = 0 ] && [ "$(grep -cE '^[^#]*secrets\.CLAUDE_CODE_OAUTH_TOKEN' "$A")" = "$na" ] \
    && ok "Abo-Token nur im Schritt mit pruefer.sh ($na×), nie auf Workflow- oder Job-Ebene" || nein "Abo-Token außerhalb des Schritts mit pruefer.sh oder Zahl der Treffer ≠ $na (Fremd-Treffer: $x)"
  pruefer_neu
  security_weg
  abnahme_weg
}

# Format neu (MIGRATE-039): Dasselbe für das Abnahme-Ergebnis des Jobs pruefung – nur als base64 im Job-Output, urteil.sh dekodiert.
abnahme_weg() {
  local pj uj
  pj=$(jobblock "$A" pruefung); uj=$(jobblock "$A" urteil)
  grep -qE '^      json_b64: *\$\{\{ *steps\.claude\.outputs\.structured_output_b64 *\}\}' <<<"$pj" && ! grep -qE '^      json:' <<<"$pj" \
    && ok "Job pruefung: Output json_b64 aus structured_output_b64, kein Klartext-Output json" || nein "Job pruefung: Output json_b64 fehlt oder Klartext-Output json noch da"
  grep -qE 'needs\.pruefung\.outputs\.json([^_[:alnum:]]|$)' "$A" && nein "abnahme.yml liest den Klartext-Output needs.pruefung.outputs.json" || ok "abnahme.yml: kein Klartext-Output needs.pruefung.outputs.json"
  grep -qE 'fromJSON\(needs\.pruefung\.outputs' "$A" && nein "abnahme.yml: fromJSON auf dem Abnahme-Output (nicht auf dem base64-Wert erlaubt)" || ok "abnahme.yml: kein fromJSON auf dem Abnahme-Output"
  grep -qE 'ABNAHME_B64: *\$\{\{ *needs\.pruefung\.outputs\.json_b64 *\}\}' <<<"$uj" && grep -qE 'ABNAHME_JOB: *\$\{\{ *needs\.pruefung\.result *\}\}' <<<"$uj" \
    && ! grep -qE '^ +ABNAHME: ' <<<"$uj" \
    && ok "Job urteil: ABNAHME_B64 und ABNAHME_JOB, kein Klartext ABNAHME" || nein "Job urteil: ABNAHME_B64 oder ABNAHME_JOB fehlt, oder Klartext ABNAHME gesetzt"
  grep -qF 'printf '"'"'%s'"'"' "$ABNAHME_B64" | base64 -d' <<<"$(grep -vE '^[[:space:]]*#' .github/abnahme/urteil.sh)" && grep -q 'Abnahme-Ergebnis ging auf dem Weg verloren (Job-Output leer) – Tor-Fehler, nicht PR-Fehler' .github/abnahme/urteil.sh \
    && ok "urteil.sh: dekodiert ABNAHME_B64 und meldet den Verlust des Abnahme-Ergebnisses als Tor-Fehler" || nein "urteil.sh: Dekodierung von ABNAHME_B64 oder Tor-Fehler-Meldung bei verlorenem Abnahme-Ergebnis fehlt"
}

# Format neu (MIGRATE-038): Das Security-Ergebnis geht nur als base64 durch den Job-Output (GitHub verwirft Klartext-Outputs,
# die es für ein Geheimnis hält), wird in einem run-Schritt dekodiert und geprüft, und ein Verlust wird laut gemeldet.
security_weg() {
  local sj pj uj
  sj=$(jobblock "$A" security); pj=$(jobblock "$A" pruefung); uj=$(jobblock "$A" urteil)
  grep -qE '^      json_b64: *\$\{\{ *steps\.claude\.outputs\.structured_output_b64 *\}\}' <<<"$sj" && ! grep -qE '^      json:' <<<"$sj" \
    && ok "Job security: Output json_b64 aus structured_output_b64, kein Klartext-Output json" || nein "Job security: Output json_b64 fehlt oder Klartext-Output json noch da"
  grep -qE 'needs\.security\.outputs\.json([^_[:alnum:]]|$)' "$A" && nein "abnahme.yml liest den Klartext-Output needs.security.outputs.json" || ok "abnahme.yml: kein Klartext-Output needs.security.outputs.json"
  grep -qE 'fromJSON\(needs\.security\.outputs' "$A" && nein "abnahme.yml: fromJSON auf dem Security-Output (nicht auf dem base64-Wert erlaubt)" || ok "abnahme.yml: kein fromJSON auf dem Security-Output"
  grep -qE 'SECURITY_B64: *\$\{\{ *needs\.security\.outputs\.json_b64 *\}\}' <<<"$pj" && grep -qF '| base64 -d | jq -ec ' <<<"$pj" && grep -qF "jq -ec 'select(type == \"object\")'" <<<"$pj" \
    && grep -qF 'mv .abnahme/security.json.neu .abnahme/security.json' <<<"$pj" && grep -qF 'Datei .abnahme/security.json (' <<<"$pj" \
    && ok "Job pruefung: Security-Ergebnis per base64 -d und jq -ec 'select(type == \"object\")' nach .abnahme/security.json" || nein "Job pruefung: Dekodierschritt für das Security-Ergebnis fehlt (base64 -d, jq -ec select(object), .abnahme/security.json)"
  grep -qE 'SECURITY_B64: *\$\{\{ *needs\.security\.outputs\.json_b64 *\}\}' <<<"$uj" && grep -qE 'SECURITY_JOB: *\$\{\{ *needs\.security\.result *\}\}' <<<"$uj" \
    && ! grep -qE '^ +SECURITY: ' <<<"$uj" \
    && ok "Job urteil: SECURITY_B64 und SECURITY_JOB, kein Klartext SECURITY" || nein "Job urteil: SECURITY_B64 oder SECURITY_JOB fehlt, oder Klartext SECURITY gesetzt"
  grep -qF '| base64 -d' <<<"$(grep -vE '^[[:space:]]*#' .github/abnahme/urteil.sh)" && grep -q 'ging auf dem Weg verloren (Job-Output leer) – Tor-Fehler, nicht PR-Fehler' .github/abnahme/urteil.sh \
    && ok "urteil.sh: dekodiert base64 und meldet den Verlust des Security-Ergebnisses als Tor-Fehler" || nein "urteil.sh: Dekodierung oder Tor-Fehler-Meldung bei verlorenem Security-Ergebnis fehlt"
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
