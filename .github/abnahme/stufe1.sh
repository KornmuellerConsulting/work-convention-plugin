#!/usr/bin/env bash
# Stufe 1 des Merge-Tors (deterministisch, ohne Modell). Läuft aus main, liest den PR nur, führt nichts davon aus.
#   stufe1.sh pruefen      Pflicht-Checks grün, Belege im PR-Text, Gitleaks über alle Commits, Opus-Dateien byte-gleich mit dem
#                          Tag opus-tests/<TICKET>, „Closes #N“ + gültiges Ticket + Kriterien-Abgleich, Pfadklasse und
#                          Staffelung (turns/sec_turns/minuten nach Dateizahl) → $GITHUB_OUTPUT
#   stufe1.sh vorbereiten  .abnahme/ für einen Prüf-Job: diff.patch, files.txt, commits.txt, pr.md, ticket.md (Ticket-Text der
#                          gültigen Fassung) und head/ (Rohinhalt der geänderten Dateien per git cat-file, ohne Symlinks,
#                          ohne .gitattributes-Wirkung)
# Env: GH_TOKEN REPO PR HEAD_SHA BASE_SHA PR_BODY PR_TITLE [PFLICHT_CHECKS] [WARTEN_MAX]
# gh wird nur lesend benutzt (Check-Runs, Ticket per graphql-Query).
set -euo pipefail
PFLICHT="${PFLICHT_CHECKS:-validate-manifests hook-tests shellcheck angriffstest tests-main}"
WARTEN_MAX="${WARTEN_MAX:-1500}"   # Sekunden
OUT="${GITHUB_OUTPUT:-/dev/stdout}"
TICKET_AUTOR="JustinGoermez"       # nur diese Fassung gilt (Regel aus #45): Autor = er, Bearbeitungen nur von ihm
fehler() { echo "::error::Stufe 1: $*" >&2; exit 1; }
[[ "$HEAD_SHA" =~ ^[0-9a-f]{40}$ ]] || fehler "Head-SHA ungültig"
[[ "${PR:-}" =~ ^[0-9]+$ ]] || fehler "PR-Nummer ungültig"

git_holen() {   # git fetch von origin; Token nur für diesen Aufruf und nur per Umgebung (nie als Argument)
  if [ -n "${GH_TOKEN:-}" ]; then
    GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.https://github.com/.extraheader \
    GIT_CONFIG_VALUE_0="AUTHORIZATION: basic $(printf 'x-access-token:%s' "$GH_TOKEN" | base64 | tr -d '\n')" \
      git fetch --quiet --no-tags origin "$@"
  else git fetch --quiet --no-tags origin "$@"; fi
}
holen() {   # Head-Objekte und Opus-Tags holen, nie auschecken
  local t
  git_holen "+refs/pull/$PR/head:refs/abnahme/head"
  [ "$(git rev-parse refs/abnahme/head)" = "$HEAD_SHA" ] || fehler "PR wurde während der Prüfung neu gepusht"
  BASIS=$(git merge-base "${BASE_SHA:-origin/main}" "$HEAD_SHA")
  TICKETS=$(grep -oE '\([A-Z][A-Z0-9]*-[0-9]+\)' <<<"${PR_TITLE:-}" | tr -d '()' | tr '\n' ' ' || true)
  for t in $TICKETS; do   # Tag steht im Checkout oder kommt vom origin; fehlt er, gilt „kein passender Tag“
    git rev-parse -q --verify "refs/tags/opus-tests/$t" >/dev/null 2>&1 \
      || git_holen "refs/tags/opus-tests/$t:refs/tags/opus-tests/$t" >/dev/null 2>&1 || true
  done
}
dateien() {   # roh (quotePath aus), NUL-getrennt; Zeilenumbruch oder Steuerzeichen im Pfad = Abbruch statt falscher Klasse
  local z n l c
  z=$(git -c core.quotePath=false diff -z --no-ext-diff --no-textconv --no-renames --name-only "$BASIS" "$HEAD_SHA" | tr '\0' '\n')
  n=$(git diff -z --no-renames --name-only "$BASIS" "$HEAD_SHA" | tr -cd '\0' | wc -c | tr -d ' '); l=$(printf '%s' "$z" | grep -c '')
  c=$(printf '%s' "$z" | tr -d '\n' | LC_ALL=C tr -d '\040-\176\200-\377' | wc -c | tr -d ' ')
  { [ "$n" = "$l" ] && [ "$c" = 0 ]; } || fehler "Pfad mit Zeilenumbruch oder Steuerzeichen im PR – nicht prüfbar"
  printf '%s\n' "$z" | sed '/^$/d'
}

# ---- Opus-Dateien (gleichlautend mit plugins/work-convention/scripts/vor-tor.sh – Änderungen an beiden Stellen) ----
OPUS_RE='^(plugins/work-convention/hooks/tests/test-[^/]*-opus\.sh|\.opus-tests/.+|plugins/work-convention/hooks/tests/test-runner\.sh)$'
RUNNER='plugins/work-convention/hooks/tests/test-runner.sh'
opus_liste() { git -c core.quotePath=false ls-tree -r --name-only "$1" 2>/dev/null | grep -E "$OPUS_RE" || true; }
blob() { git ls-tree "$1" -- "$2" 2>/dev/null | awk '{print $3}' || true; }   # ohne rev:pfad (MSYS/Windows mangelt den Doppelpunkt)
runner_rest() {   # $1 Basis, $2 Head, $3 Tags → Zeilen der Basis, die der Head aus test-runner.sh entfernt/ändert, der Tag-Stand aber NICHT ebenso
  local basis=$1 head=$2 tags=$3 t erl; erl=$(mktemp) || { echo "mktemp fehlgeschlagen"; return; }
  for t in $tags; do git diff -U0 --no-ext-diff --no-textconv "$basis" "refs/tags/$t" -- "$RUNNER" | awk '/^@@/{h=1; next} h && /^-/' >> "$erl"; done
  git diff -U0 --no-ext-diff --no-textconv "$basis" "$head" -- "$RUNNER" | awk '/^@@/{h=1; next} h && /^-/' | grep -Fxv -f "$erl" || true
  rm -f "$erl"
}
opus_befunde() {   # $1 Basis, $2 Head, $3 Tickets → ein Befund je Zeile, leer = in Ordnung
  local basis=$1 head=$2 tickets=$3 t tags="" p h b bt soll del rest
  for t in $tickets; do
    if git rev-parse -q --verify "refs/tags/opus-tests/$t^{commit}" >/dev/null 2>&1; then tags="$tags opus-tests/$t"; fi
  done
  { opus_liste "$head"; opus_liste "$basis"; for t in $tags; do opus_liste "refs/tags/$t"; done; } | sort -u | while IFS= read -r p; do
    [ -n "$p" ] || continue
    h=$(blob "$head" "$p"); b=$(blob "$basis" "$p"); soll=""
    for t in $tags; do   # Stände, die das Tag gegenüber der Basis ändert oder neu anlegt = die eigenen Opus-Dateien des Tickets
      bt=$(blob "refs/tags/$t" "$p")
      if [ -n "$bt" ] && [ "$bt" != "$b" ]; then soll="$soll $bt"; fi
    done
    if [ -n "$soll" ]; then
      if [ -z "$h" ]; then echo "$p fehlt im Head (Tag-Stand verlangt)"
      else case " $soll " in *" $h "*) ;; *) echo "$p weicht vom Tag opus-tests/<Ticket> ab" ;; esac; fi
    elif [ -z "$h" ]; then echo "$p fehlt im Head (Basis hat sie)"
    elif [ "$h" != "$b" ]; then echo "$p ist neu oder geändert, ohne Tag-Stand der HQ"
    fi
  done
  if [ -n "$(blob "$head" "$RUNNER")" ] && [ -n "$(blob "$basis" "$RUNNER")" ]; then   # alte Blöcke im Runner bleiben
    del=$(git diff --numstat "$basis" "$head" -- "$RUNNER" | awk '{print $2}')
    if [ -n "$del" ] && [ "$del" != 0 ]; then   # nur Zeilen, die auch der Tag-Stand gegenüber der Basis so entfernt, sind erlaubt
      rest=$(runner_rest "$basis" "$head" "$tags")
      if [ -n "$rest" ]; then echo "$RUNNER: Zeilen früherer Blöcke gegenüber der Basis geändert oder entfernt (nicht im Tag-Stand opus-tests/<Ticket>)"; fi
    fi
  fi
}

# ---- Ticket-Text (nur gh, nur lesend) ----
abschnitt() {   # $1 Text, $2 Überschrift → Inhalt (nicht leere Zeilen) der Abschnitte ## / ### mit genau diesem Namen
  tr -d '\r' <<<"$1" | awk -v h="$2" '/^#/ {f=0; t=$0; sub(/^##?#? +/, "", t); sub(/ +$/, "", t); if ($0 ~ /^###? / && t == h) f=1; next} f && /[^[:space:]]/'
}
kriterien_ids() { grep -oE '^[[:space:]]*[-*][[:space:]]+(\*\*)?K[0-9]+' | grep -oE 'K[0-9]+' | sort -u | tr '\n' ' ' || true; }
closes_nummern() {   # „Closes #N“ am Zeilenanfang (je Ticket eine Zeile) → Nummern
  { tr -d '\r' <<<"${PR_BODY:-}" | grep -iE '^[[:space:]]*([-*][[:space:]]+)?closes?d?[[:space:]]+#[0-9]+' | grep -oE '#[0-9]+' | tr -d '#' | sort -un; } || true
}
ticket_holen() {   # $1 Nummer → T_BODY (Text der gültigen Fassung) oder Abbruch
  local j login anz soll
  j=$(gh api graphql -F owner="${REPO%%/*}" -F name="${REPO#*/}" -F number="$1" -f query='query($owner:String!,$name:String!,$number:Int!){repository(owner:$owner,name:$name){issue(number:$number){number body author{login} lastEditedAt userContentEdits(first:100){totalCount nodes{editor{login}}}}}}' 2>/dev/null || true)
  jq -e '.data.repository.issue.number != null' >/dev/null 2>&1 <<<"$j" || fehler "Ticket #$1 nicht lesbar (gh graphql)"
  login=$(jq -r '.data.repository.issue.author.login // ""' <<<"$j")
  [ "$login" = "$TICKET_AUTOR" ] || fehler "Ticket #$1: Autor ist '$login', gültig nur $TICKET_AUTOR – keine gültige Fassung"
  anz=$(jq -r '.data.repository.issue.userContentEdits.nodes | length' <<<"$j")
  soll=$(jq -r '.data.repository.issue.userContentEdits.totalCount' <<<"$j")
  [ "$anz" = "$soll" ] || fehler "Ticket #$1: Bearbeitungsverlauf zu lang für die Prüfung – keine gültige Fassung"
  [ "$(jq -r --arg a "$TICKET_AUTOR" '[.data.repository.issue.userContentEdits.nodes[] | select((.editor.login // "") != $a)] | length' <<<"$j")" = 0 ] \
    || fehler "Ticket #$1: von jemand anderem als $TICKET_AUTOR bearbeitet – keine gültige Fassung"
  T_BODY=$(jq -r '.data.repository.issue.body // ""' <<<"$j" | tr -d '\r')   # CR weg (jq.exe auf Windows schreibt CRLF)
}
tickets_laden() {   # setzt TICKET_NUMMERN und TICKET_TEXT (ein Ticket: nur der Text; mehrere: mit Kopfzeile je Ticket)
  local n
  TICKET_NUMMERN=$(closes_nummern | tr '\n' ' ')
  [ -n "${TICKET_NUMMERN// /}" ] || fehler "PR-Text braucht je Ticket eine Zeile 'Closes #N' – ohne Zuordnung kein Ticket-Text"
  TICKET_TEXT=""
  for n in $TICKET_NUMMERN; do
    ticket_holen "$n"
    if [ "$(wc -w <<<"$TICKET_NUMMERN" | tr -d ' ')" = 1 ]; then TICKET_TEXT="$T_BODY"
    else TICKET_TEXT="${TICKET_TEXT:+$TICKET_TEXT$'\n\n'}# Ticket #$n"$'\n\n'"$T_BODY"; fi
    TICKET_IDS="${TICKET_IDS:-}$(abschnitt "$T_BODY" Akzeptanzkriterien | kriterien_ids)"
  done
}

pruefen() {
  local t=0 RUNS offen z k c ROT h inhalt GL KLASSE MODELL DENK TURNS SEC SEC_TURNS MINUTEN SCHARF TESTS_ROT anz befunde pr_ids ticket_ids
  while :; do   # 1. Pflicht-Checks des Heads abwarten; alle grün, kein anderer Check rot
    RUNS=$(gh api --paginate "repos/$REPO/commits/$HEAD_SHA/check-runs?per_page=100" \
      --jq '.check_runs[] | select(.name != "stufe1" and .name != "security" and .name != "pruefung" and .name != "urteil" and .name != "freigabe" and .name != "warten" and .name != "abnahme") | [.name, .status, (.conclusion // "-")] | @tsv')
    offen=0
    for c in $PFLICHT; do z=$(awk -F'\t' -v n="$c" '$1==n' <<<"$RUNS" | tail -1); [ -n "$z" ] && [ "$(cut -f2 <<<"$z")" = completed ] || offen=1; done
    [ -n "$(awk -F'\t' '$2!="completed"' <<<"$RUNS")" ] && offen=1
    [ "$offen" = 0 ] && break
    [ "$t" -ge "$WARTEN_MAX" ] && fehler "Pflicht-Checks nach ${WARTEN_MAX}s nicht fertig: $PFLICHT"
    sleep 20; t=$((t + 20))
  done
  TESTS_ROT=nein
  for c in $PFLICHT; do k=$(awk -F'\t' -v n="$c" '$1==n {print $3}' <<<"$RUNS" | tail -1)
    [ "$c" = tests-main ] && [ "$k" = failure ] && { TESTS_ROT=ja; continue; }
    [ "$k" = success ] || fehler "Pflicht-Check $c ist $k"; done
  ROT=$(awk -F'\t' '$1!="tests-main" && $3!="success" && $3!="skipped" && $3!="neutral" {print $1"="$3}' <<<"$RUNS" | tr '\n' ' ')
  [ -z "$ROT" ] || fehler "Checks nicht grün: $ROT"
  echo "✔ Checks grün: $PFLICHT"
  for h in "Akzeptanzkriterien" "Getestet" "Nicht getestet"; do   # 2. Belege im PR-Text
    inhalt=$(abschnitt "${PR_BODY:-}" "$h")
    [ -n "$inhalt" ] || fehler "PR-Text braucht den Abschnitt '## $h' (bei Sammel-PR je Ticket '### $h') mit Inhalt (siehe /fertig)"
  done
  echo "✔ Belege im PR-Text"
  holen; GL=gitleaks   # 3. Geheimnisse über alle Commits (BASE..HEAD vollständig); gitleaks:allow im PR zählt nicht
  if ! command -v gitleaks >/dev/null; then
    d=$(mktemp -d); f=gitleaks_8.30.1_linux_x64.tar.gz
    curl -fsSL -o "$d/$f" "https://github.com/gitleaks/gitleaks/releases/download/v8.30.1/$f"
    echo "551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb  $d/$f" | sha256sum -c - >/dev/null
    tar -xzf "$d/$f" -C "$d" gitleaks; GL="$d/gitleaks"
  fi
  "$GL" git --no-banner --redact --ignore-gitleaks-allow --log-level error --log-opts="$BASIS..$HEAD_SHA" . \
    || fehler "Gitleaks findet ein Geheimnis in den PR-Commits (auch Zwischen-Commits zählen)"
  echo "✔ Gitleaks ohne Fund ($BASIS..$HEAD_SHA)"
  befunde=$(opus_befunde "$BASIS" "$HEAD_SHA" "$TICKETS")   # 4. Opus-Tests: byte-gleich mit dem Tag des eigenen Tickets
  [ -z "$befunde" ] || fehler "Opus-Dateien nicht byte-gleich mit Tag/Basis (Tag opus-tests/<Ticket> aus '${PR_TITLE:-}'): $(tr '\n' ';' <<<"$befunde")"
  echo "✔ Opus-Dateien byte-gleich (Tag: ${TICKETS:-keiner, Basis zählt})"
  tickets_laden   # 5. Closes #N → Ticket nur gültige Fassung; Kriterien-IDs wie im PR-Text
  pr_ids=$(abschnitt "${PR_BODY:-}" Akzeptanzkriterien | kriterien_ids | tr ' ' '\n' | sort -u | tr '\n' ' ')
  ticket_ids=$(tr ' ' '\n' <<<"$TICKET_IDS" | sort -u | sed '/^$/d' | tr '\n' ' ')
  [ "$pr_ids" = "$ticket_ids" ] || fehler "Befund: Kriterien im PR-Text ($pr_ids) weichen vom Ticket ($ticket_ids) ab"
  echo "✔ Ticket $TICKET_NUMMERN gültig, Kriterien stimmen überein ($ticket_ids)"
  dateien >/dev/null   # Pfade einmal direkt prüfen (ein Abbruch in $(…) ginge verloren)
  KLASSE=doku   # 6. Pfadklasse: Doku-Texte → Sonnet; alles andere Code; Tor und Steuerdateien → Freigabe
  [ -n "$(dateien | grep -vE '^(docs/|templates/|README\.md|CHANGELOG\.md|DECISIONS\.md|plugins/work-convention/evals/)')" ] && KLASSE=code
  [ -n "$(dateien | grep -E '^(\.github/|\.claude/|\.claude-plugin/marketplace\.json$|\.mcp\.json$|\.gitleaks|CLAUDE\.md$|docs/MERGE_TOR\.md$|plugins/work-convention/hooks/(uebergang/)?tests/|plugins/work-convention/agents/(abnahme|security-reviewer)\.md$)')" ] && KLASSE=tor
  # Scharfschalten deterministisch (der Prüfer darf nur verschärfen): Migrationen und destruktives SQL
  if [ "$TESTS_ROT" = ja ]; then   # Tests aus main rot: nur zulässig, wenn der PR die Tests selbst ändert – dann Mensch
    [ -n "$(dateien | grep -E '^(plugins/work-convention/hooks/(uebergang/)?tests/|\.github/abnahme/)')" ] || fehler "Tests aus main sind rot, der PR ändert die Tests nicht"
    KLASSE=tor; echo "⚠ Tests aus main rot, PR ändert die Tests → Klasse tor (Freigabe des Menschen)"
  fi
  SCHARF=nein
  [ -n "$(dateien | grep -iE '(^|/)(migrations?|supabase/migrations)/|\.sql$')" ] && SCHARF=ja   # -i: Migrations/, X.SQL
  anz=$(dateien | wc -l | tr -d ' ')
  case "$KLASSE" in
    doku) MODELL=sonnet; DENK=medium; TURNS=15; SEC=nein; MINUTEN=30 ;;
    *)    MODELL=opus;   DENK=high;   SEC=ja   # Security-Job immer Opus + xhigh; Turns und Zeit nach Größe gestaffelt
          if [ "$anz" -le 10 ]; then TURNS=30; MINUTEN=30; elif [ "$anz" -le 25 ]; then TURNS=45; MINUTEN=45; else TURNS=60; MINUTEN=60; fi ;;
  esac
  SEC_TURNS=$TURNS
  # Zeitlimit je Versuch (pruefer.sh, PRUEFER_ZEIT): zwei Versuche + 60 s Pause + 5 min für Checkout, Installation und Ausgabe
  # müssen unter timeout-minutes des Prüf-Jobs bleiben, sonst bricht GitHub den Job ab, bevor die Wiederholung oder das Urteil läuft.
  PRUEFZEIT=$(( (MINUTEN * 60 - 360) / 2 ))
  echo "✔ Pfadklasse $KLASSE → $MODELL/$DENK, Security $SEC, $TURNS Turns/$MINUTEN min, je Versuch ${PRUEFZEIT}s ($anz Dateien)"
  { echo "klasse=$KLASSE"; echo "modell=$MODELL"; echo "denk=$DENK"; echo "turns=$TURNS"; echo "sec_turns=$SEC_TURNS"; echo "minuten=$MINUTEN"; echo "pruefzeit=$PRUEFZEIT"
    echo "security=$SEC"; echo "scharf=$SCHARF"; } >> "$OUT"
}

vorbereiten() {
  holen; rm -rf .abnahme
  tickets_laden   # ohne gültige Fassung kein ticket.md und kein Prüf-Lauf
  mkdir -p .abnahme/head
  printf '%s\n' "$TICKET_TEXT" > .abnahme/ticket.md
  dateien >/dev/null
  git diff --no-ext-diff --no-textconv --no-renames "$BASIS" "$HEAD_SHA" > .abnahme/diff.patch
  dateien > .abnahme/files.txt
  git log --no-show-signature --format='%H %s' "$BASIS..$HEAD_SHA" > .abnahme/commits.txt
  printf '%s\n' "${PR_BODY:-}" > .abnahme/pr.md
  git ls-tree -r -z "$HEAD_SHA" | while IFS= read -r -d '' z; do   # nur normale Dateien, roh
    meta=${z%%$'\t'*}; pfad=${z#*$'\t'}
    # shellcheck disable=SC2086  # Modus, Typ, SHA bewusst getrennt
    set -- $meta
    case "$1" in 100644|100755) ;; *) continue ;; esac
    grep -qxF -- "$pfad" .abnahme/files.txt || continue
    mkdir -p ".abnahme/head/$(dirname "$pfad")" && git cat-file blob "$3" > ".abnahme/head/$pfad"
  done
  find .abnahme -type l -delete
  echo "✔ .abnahme vorbereitet: $(find .abnahme/head -type f | wc -l | tr -d ' ') Head-Dateien, Ticket $TICKET_NUMMERN"
}

case "${1:-}" in pruefen) pruefen ;; vorbereiten) vorbereiten ;; *) fehler "Aufruf: stufe1.sh pruefen|vorbereiten" ;; esac
