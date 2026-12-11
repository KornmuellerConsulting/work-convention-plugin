#!/usr/bin/env bash
# Stufe 1 des Merge-Tors (deterministisch, ohne Modell). Läuft aus main, liest den PR nur, führt nichts davon aus.
#   stufe1.sh pruefen      Pflicht-Checks grün, Belege im PR-Text, Gitleaks über alle Commits, Pfadklasse → $GITHUB_OUTPUT
#   stufe1.sh vorbereiten  .abnahme/ für einen Prüf-Job: diff.patch, files.txt, commits.txt, pr.md und head/ (Rohinhalt
#                          der geänderten Dateien per git cat-file, ohne Symlinks, ohne .gitattributes-Wirkung)
# Env: GH_TOKEN REPO PR HEAD_SHA BASE_SHA PR_BODY [PFLICHT_CHECKS] [WARTEN_MAX]
set -euo pipefail
PFLICHT="${PFLICHT_CHECKS:-validate-manifests hook-tests shellcheck angriffstest}"
WARTEN_MAX="${WARTEN_MAX:-1500}"   # Sekunden
OUT="${GITHUB_OUTPUT:-/dev/stdout}"
fehler() { echo "::error::Stufe 1: $*"; exit 1; }
[[ "$HEAD_SHA" =~ ^[0-9a-f]{40}$ ]] || fehler "Head-SHA ungültig"
[[ "${PR:-}" =~ ^[0-9]+$ ]] || fehler "PR-Nummer ungültig"

holen() {   # Head-Objekte holen, nie auschecken; Token nur für diesen Aufruf (auch für private Repos)
  local auth=()
  [ -n "${GH_TOKEN:-}" ] && auth=(-c "http.https://github.com/.extraheader=AUTHORIZATION: basic $(printf 'x-access-token:%s' "$GH_TOKEN" | base64 | tr -d '\n')")
  git ${auth[@]+"${auth[@]}"} fetch --quiet --no-tags origin "+refs/pull/$PR/head:refs/abnahme/head"
  [ "$(git rev-parse refs/abnahme/head)" = "$HEAD_SHA" ] || fehler "PR wurde während der Prüfung neu gepusht"
  BASIS=$(git merge-base "${BASE_SHA:-origin/main}" "$HEAD_SHA")
}
dateien() { git diff --no-ext-diff --no-textconv --no-renames --name-only "$BASIS" "$HEAD_SHA"; }

pruefen() {
  local t=0 RUNS offen z k c ROT h inhalt GL KLASSE MODELL DENK TURNS SEC
  while :; do   # 1. Pflicht-Checks des Heads abwarten; alle grün, kein anderer Check rot
    RUNS=$(gh api --paginate "repos/$REPO/commits/$HEAD_SHA/check-runs?per_page=100" \
      --jq '.check_runs[] | select(.name != "stufe1" and .name != "security" and .name != "pruefung" and .name != "urteil" and .name != "freigabe" and .name != "abnahme") | [.name, .status, (.conclusion // "-")] | @tsv')
    offen=0
    for c in $PFLICHT; do z=$(awk -F'\t' -v n="$c" '$1==n' <<<"$RUNS" | tail -1); [ -n "$z" ] && [ "$(cut -f2 <<<"$z")" = completed ] || offen=1; done
    [ -n "$(awk -F'\t' '$2!="completed"' <<<"$RUNS")" ] && offen=1
    [ "$offen" = 0 ] && break
    [ "$t" -ge "$WARTEN_MAX" ] && fehler "Pflicht-Checks nach ${WARTEN_MAX}s nicht fertig: $PFLICHT"
    sleep 20; t=$((t + 20))
  done
  for c in $PFLICHT; do k=$(awk -F'\t' -v n="$c" '$1==n {print $3}' <<<"$RUNS" | tail -1); [ "$k" = success ] || fehler "Pflicht-Check $c ist $k"; done
  ROT=$(awk -F'\t' '$3!="success" && $3!="skipped" && $3!="neutral" {print $1"="$3}' <<<"$RUNS" | tr '\n' ' ')
  [ -z "$ROT" ] || fehler "Checks nicht grün: $ROT"
  echo "✔ Checks grün: $PFLICHT"
  for h in "Akzeptanzkriterien" "Getestet" "Nicht getestet"; do   # 2. Belege im PR-Text
    inhalt=$(tr -d '\r' <<<"${PR_BODY:-}" | awk -v h="$h" '/^#/ {f=0; t=$0; sub(/^##?#? +/, "", t); sub(/ +$/, "", t); if ($0 ~ /^###? / && t == h) f=1; next} f && /[^[:space:]]/')
    [ -n "$inhalt" ] || fehler "PR-Text braucht den Abschnitt '## $h' (bei Sammel-PR je Ticket '### $h') mit Inhalt (siehe /fertig)"
  done
  echo "✔ Belege im PR-Text"
  holen; GL=gitleaks   # 3. Geheimnisse über alle Commits; gitleaks:allow im PR zählt nicht
  if ! command -v gitleaks >/dev/null; then
    d=$(mktemp -d); f=gitleaks_8.30.1_linux_x64.tar.gz
    curl -fsSL -o "$d/$f" "https://github.com/gitleaks/gitleaks/releases/download/v8.30.1/$f"
    echo "551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb  $d/$f" | sha256sum -c - >/dev/null
    tar -xzf "$d/$f" -C "$d" gitleaks; GL="$d/gitleaks"
  fi
  "$GL" git --no-banner --redact --ignore-gitleaks-allow --log-level error --log-opts="$BASIS..$HEAD_SHA" . \
    || fehler "Gitleaks findet ein Geheimnis in den PR-Commits (auch Zwischen-Commits zählen)"
  echo "✔ Gitleaks ohne Fund ($BASIS..$HEAD_SHA)"
  KLASSE=doku   # 4. Pfadklasse: Doku-Texte → Sonnet; alles andere Code; Tor und Steuerdateien → Freigabe
  [ -n "$(dateien | grep -vE '^(docs/|templates/|README\.md|CHANGELOG\.md|DECISIONS\.md|plugins/work-convention/evals/)')" ] && KLASSE=code
  [ -n "$(dateien | grep -E '^(\.github/|\.claude/|\.mcp\.json$|\.gitleaks|CLAUDE\.md$|plugins/work-convention/agents/(abnahme|security-reviewer)\.md$)')" ] && KLASSE=tor
  case "$KLASSE" in
    doku) MODELL=sonnet; DENK=medium; TURNS=15; SEC=nein ;;
    *)    MODELL=opus;   DENK=high;   TURNS=30; SEC=ja ;;   # Security-Job immer Opus + xhigh
  esac
  echo "✔ Pfadklasse $KLASSE → $MODELL/$DENK, Security $SEC ($(dateien | wc -l | tr -d ' ') Dateien)"
  { echo "klasse=$KLASSE"; echo "modell=$MODELL"; echo "denk=$DENK"; echo "turns=$TURNS"; echo "security=$SEC"; } >> "$OUT"
}

vorbereiten() {
  holen; rm -rf .abnahme; mkdir -p .abnahme/head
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
  echo "✔ .abnahme vorbereitet: $(find .abnahme/head -type f | wc -l | tr -d ' ') Head-Dateien"
}

case "${1:-}" in pruefen) pruefen ;; vorbereiten) vorbereiten ;; *) fehler "Aufruf: stufe1.sh pruefen|vorbereiten" ;; esac
