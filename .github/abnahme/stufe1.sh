#!/usr/bin/env bash
# Stufe 1 des Merge-Tors (deterministisch, ohne Modell). Läuft aus main, liest den PR nur.
# Eingaben (Env): GH_TOKEN REPO PR HEAD_SHA BASE_SHA PR_BODY [PFLICHT_CHECKS] [WARTEN_MAX]
# Ausgaben ($GITHUB_OUTPUT): klasse modell turns security · Dateien in .abnahme/
set -euo pipefail
PFLICHT="${PFLICHT_CHECKS:-validate-manifests hook-tests shellcheck angriffstest}"
WARTEN_MAX="${WARTEN_MAX:-1500}"   # Sekunden
OUT="${GITHUB_OUTPUT:-/dev/stdout}"
fehler() { echo "::error::Stufe 1: $*"; exit 1; }
[[ "$HEAD_SHA" =~ ^[0-9a-f]{40}$ ]] || fehler "Head-SHA ungültig"

# 1. Pflicht-Checks des Heads abwarten; alle grün, kein anderer Check rot.
t=0
while :; do
  RUNS=$(gh api --paginate "repos/$REPO/commits/$HEAD_SHA/check-runs?per_page=100" \
    --jq '.check_runs[] | select(.name != "pruefung" and .name != "freigabe" and .name != "abnahme") | [.name, .status, (.conclusion // "-")] | @tsv')
  offen=0
  for c in $PFLICHT; do
    z=$(awk -F'\t' -v n="$c" '$1==n' <<<"$RUNS" | tail -1)
    [ -n "$z" ] && [ "$(cut -f2 <<<"$z")" = completed ] || offen=1
  done
  [ -n "$(awk -F'\t' '$2!="completed"' <<<"$RUNS")" ] && offen=1
  [ "$offen" = 0 ] && break
  [ "$t" -ge "$WARTEN_MAX" ] && fehler "Pflicht-Checks nach ${WARTEN_MAX}s nicht fertig: $PFLICHT"
  sleep 20; t=$((t + 20))
done
for c in $PFLICHT; do
  k=$(awk -F'\t' -v n="$c" '$1==n {print $3}' <<<"$RUNS" | tail -1)
  [ "$k" = success ] || fehler "Pflicht-Check $c ist $k"
done
ROT=$(awk -F'\t' '$3!="success" && $3!="skipped" && $3!="neutral" {print $1"="$3}' <<<"$RUNS" | tr '\n' ' ')
[ -z "$ROT" ] || fehler "Checks nicht grün: $ROT"
echo "✔ Checks grün: $PFLICHT"

# 2. Belege im PR-Text (die Abnahme liest keine Tickets außerhalb von GitHub).
for h in "Akzeptanzkriterien" "Getestet" "Nicht getestet"; do
  inhalt=$(tr -d '\r' <<<"${PR_BODY:-}" | awk -v h="$h" '/^#/ {f=0; t=$0; sub(/^##?#? +/, "", t); sub(/ +$/, "", t); if ($0 ~ /^###? / && t == h) f=1; next} f && /[^[:space:]]/')
  [ -n "$inhalt" ] || fehler "PR-Text braucht den Abschnitt '## $h' (bei Sammel-PR je Ticket '### $h') mit Inhalt (siehe /fertig)"
done
echo "✔ Belege im PR-Text"

# 3. Head-Objekte holen (nicht auschecken) und Geheimnisse über alle Commits suchen.
git fetch --quiet --no-tags origin "+refs/pull/$PR/head:refs/abnahme/head"
[ "$(git rev-parse refs/abnahme/head)" = "$HEAD_SHA" ] || fehler "PR wurde während der Prüfung neu gepusht"
BASIS=$(git merge-base "${BASE_SHA:-origin/main}" "$HEAD_SHA")
GL=gitleaks
if ! command -v gitleaks >/dev/null; then
  d=$(mktemp -d); f=gitleaks_8.30.1_linux_x64.tar.gz
  curl -fsSL -o "$d/$f" "https://github.com/gitleaks/gitleaks/releases/download/v8.30.1/$f"
  echo "551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb  $d/$f" | sha256sum -c - >/dev/null
  tar -xzf "$d/$f" -C "$d" gitleaks; GL="$d/gitleaks"
fi
"$GL" git --no-banner --redact --log-level error --log-opts="$BASIS..$HEAD_SHA" . \
  || fehler "Gitleaks findet ein Geheimnis in den PR-Commits (auch Zwischen-Commits zählen)"
echo "✔ Gitleaks ohne Fund ($BASIS..$HEAD_SHA)"

# 4. Eingaben für Stufe 2 und Pfadklasse.
mkdir -p .abnahme
git diff "$BASIS" "$HEAD_SHA" > .abnahme/diff.patch
git diff --name-only "$BASIS" "$HEAD_SHA" > .abnahme/files.txt
git log --format='%H %s' "$BASIS..$HEAD_SHA" > .abnahme/commits.txt
printf '%s\n' "${PR_BODY:-}" > .abnahme/pr.md
KLASSE=doku
grep -qvE '^(docs/|templates/|README\.md|CHANGELOG\.md|CLAUDE\.md|DECISIONS\.md|evals/|plugins/work-convention/skills/)' .abnahme/files.txt && KLASSE=code
grep -qE '^(\.github/|plugins/work-convention/agents/(abnahme|security-reviewer)\.md$)' .abnahme/files.txt && KLASSE=tor
case "$KLASSE" in
  doku) MODELL=sonnet; DENK=medium; TURNS=15; SEC=nein ;;
  *)    MODELL=opus;   DENK=high;   TURNS=30; SEC=ja ;;   # Security-Lauf immer opus + xhigh
esac
echo "✔ Pfadklasse $KLASSE → $MODELL/$DENK, Security $SEC ($(wc -l < .abnahme/files.txt | tr -d ' ') Dateien)"
{ echo "klasse=$KLASSE"; echo "modell=$MODELL"; echo "denk=$DENK"; echo "turns=$TURNS"; echo "security=$SEC"; } >> "$OUT"
