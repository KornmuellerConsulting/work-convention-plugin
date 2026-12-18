#!/usr/bin/env bash
# Vor-Tor (MIGRATE-033, v4 P5): deterministisch, ohne Modell, führt keine Tests aus.
# Fängt lokal und im CI-Job (aus main) ab, was das Merge-Tor sonst rot macht – Rot = nicht bereit, Exit ≠ 0.
#   bash plugins/work-convention/scripts/vor-tor.sh        (im Repo-Wurzelordner, Branch ausgecheckt)
# Env: BASE_REF (Standard origin/main), PR_BODY und PR_TITLE (fehlen sie: gh pr view, nur lesend)
# Prüft:
#   1. Arbeitsbaum sauber (git status --porcelain leer)
#   2. PR-Text: Abschnitte Akzeptanzkriterien, Getestet, Nicht getestet mit Inhalt (## oder ###)
#   3. jede Kriterien-ID (K<n>) unter Akzeptanzkriterien kommt im Abschnitt Getestet vor
#   4. Beleg-Stand: „Stand <sha>“ (7–40 Hex) im PR-Text, jeder davon Präfix von HEAD
#   5. gitleaks über alle Commits merge-base(BASE_REF, HEAD)..HEAD (auch Zwischen-Commits)
#   6. Opus-Dateien (hooks/tests/test-*-opus.sh, .opus-tests/*, hooks/tests/test-runner.sh) byte-gleich mit dem
#      Tag opus-tests/<TICKET> (TICKET = „(PREFIX-NNN)“ aus PR_TITLE); frühere Tickets byte-gleich mit der Basis;
#      ohne passenden Tag alle byte-gleich mit der Basis; eine Opus-Datei nur im HEAD = rot
# Die Opus-Prüfung (opus_liste/opus_befunde) steht gleichlautend in .github/abnahme/stufe1.sh (läuft aus main und
# kann dieses Skript nicht voraussetzen) – Änderungen immer an beiden Stellen.
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES

ROT=0
rot() { echo "✘ Vor-Tor: $*" >&2; ROT=1; }
ok() { echo "✔ $*"; }

cd "$(git rev-parse --show-toplevel 2>/dev/null)" 2>/dev/null || { echo "✘ Vor-Tor: kein Git-Repo" >&2; exit 1; }
BASE_REF="${BASE_REF:-origin/main}"
HEAD_SHA=$(git rev-parse HEAD 2>/dev/null) || { echo "✘ Vor-Tor: kein HEAD" >&2; exit 1; }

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

# $1 Basis, $2 Head, $3 Tickets (Leerzeichen) → ein Befund je Zeile auf stdout, leer = in Ordnung
opus_befunde() {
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

# 1. Arbeitsbaum
if [ -n "$(git status --porcelain 2>/dev/null)" ]; then rot "Arbeitsbaum nicht sauber (git status --porcelain)"; else ok "Arbeitsbaum sauber"; fi

# PR-Text und Titel
if [ -z "${PR_BODY+x}" ]; then PR_BODY=$(gh pr view --json body --jq .body 2>/dev/null || true); fi
if [ -z "${PR_TITLE+x}" ]; then PR_TITLE=$(gh pr view --json title --jq .title 2>/dev/null || true); fi
abschnitt() {   # $1 Überschrift → Inhalt (nicht leere Zeilen) der Abschnitte ## / ### mit genau diesem Namen
  tr -d '\r' <<<"$PR_BODY" | awk -v h="$1" '/^#/ {f=0; t=$0; sub(/^##?#? +/, "", t); sub(/ +$/, "", t); if ($0 ~ /^###? / && t == h) f=1; next} f && /[^[:space:]]/'
}

# 2. Belege im PR-Text
BELEG=ja
for h in "Akzeptanzkriterien" "Getestet" "Nicht getestet"; do
  if [ -z "$(abschnitt "$h")" ]; then rot "PR-Text braucht den Abschnitt '## $h' (bei Sammel-PR je Ticket '### $h') mit Inhalt"; BELEG=nein; fi
done
[ "$BELEG" = ja ] && ok "Abschnitte im PR-Text vorhanden"

# 3. jedes Kriterium hat Test oder Beleg
if [ "$BELEG" = ja ]; then
  GETESTET=$(abschnitt "Getestet"); FEHLT=""
  for id in $(abschnitt "Akzeptanzkriterien" | grep -oE '^[[:space:]]*[-*][[:space:]]+(\*\*)?K[0-9]+' | grep -oE 'K[0-9]+' | sort -u); do
    grep -qE "(^|[^A-Za-z0-9])$id([^0-9]|\$)" <<<"$GETESTET" || FEHLT="$FEHLT $id"
  done
  if [ -n "$FEHLT" ]; then rot "Kriterium ohne Test oder Beleg im Abschnitt Getestet:$FEHLT"; else ok "jedes Kriterium hat einen Eintrag unter Getestet"; fi
fi

# 4. Beleg-Stand gehört zum aktuellen HEAD
STAENDE=$(tr -d '\r' <<<"$PR_BODY" | grep -oiE 'Stand:? +[0-9a-f]{7,40}([^0-9a-zA-Z]|$)' | grep -oiE '[0-9a-f]{7,40}' | tr 'A-F' 'a-f' || true)
if [ -z "$STAENDE" ]; then
  rot "PR-Text ohne Beleg-Stand ('Stand <sha>')"
else
  ALT=""
  for s in $STAENDE; do case "$HEAD_SHA" in "$s"*) ;; *) ALT="$ALT $s" ;; esac; done
  if [ -n "$ALT" ]; then rot "Beleg-Stand gehört nicht zum aktuellen HEAD ${HEAD_SHA:0:7}:$ALT"; else ok "Beleg-Stand = HEAD"; fi
fi

# 5. Geheimnisse über alle Commits des Branches
if BASIS=$(git merge-base "$BASE_REF" HEAD 2>/dev/null) && [ -n "$BASIS" ]; then
  if command -v gitleaks >/dev/null 2>&1; then
    if gitleaks git --no-banner --redact --ignore-gitleaks-allow --log-level error --log-opts="$BASIS..$HEAD_SHA" . ; then
      ok "Gitleaks ohne Fund (${BASIS:0:7}..${HEAD_SHA:0:7})"
    else rot "Gitleaks findet ein Geheimnis in den Commits des Branches (auch Zwischen-Commits zählen)"; fi
  else rot "gitleaks nicht installiert – Commits des Branches nicht prüfbar"; fi

  # 6. Opus-Dateien
  TICKETS=$(grep -oE '\([A-Z][A-Z0-9]*-[0-9]+\)' <<<"$PR_TITLE" | tr -d '()' | tr '\n' ' ')
  for t in $TICKETS; do   # Tag lokal fehlt: einmal vom origin holen (nicht schreibend am Remote)
    git rev-parse -q --verify "refs/tags/opus-tests/$t" >/dev/null 2>&1 \
      || git fetch --quiet --no-tags origin "refs/tags/opus-tests/$t:refs/tags/opus-tests/$t" >/dev/null 2>&1 || true
  done
  BEFUNDE=$(opus_befunde "$BASIS" "$HEAD_SHA" "$TICKETS")
  if [ -n "$BEFUNDE" ]; then
    while IFS= read -r z; do rot "Opus-Datei: $z"; done <<<"$BEFUNDE"
  else ok "Opus-Dateien unverändert (Tag opus-tests/<Ticket>: ${TICKETS:-keiner, Basis zählt})"; fi
else
  rot "Basis $BASE_REF nicht auffindbar (git merge-base)"
fi

if [ "$ROT" = 0 ]; then echo "✔ Vor-Tor: bereit"; else echo "✘ Vor-Tor: nicht bereit" >&2; fi
exit "$ROT"
