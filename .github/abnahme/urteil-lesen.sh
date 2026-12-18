#!/usr/bin/env bash
# Liest das Urteil des Prüf-Laufs (abnahme.yml) für den PR-Head (MIGRATE-033, v4 P5). Läuft in freigabe.yml, weil
# Freigabe und Endjob "abnahme" nicht mehr im selben Workflow wie das Urteil stehen und Job-Ausgaben nicht über
# Workflow-Grenzen gehen. Quelle ist ausschließlich die Actions-API von GitHub (Lauf von abnahme.yml, Auslöser
# pull_request_target, Head-SHA des PR): Das Urteil-Job-Ergebnis und die Marken-Schritte "tor-bestanden" und
# "tor-freigabe-noetig" (in abnahme.yml, Job urteil). Ein PR kann diese Läufe nicht fälschen.
# Fail-closed: alles Unklare (kein Lauf, Zeit um, Job übersprungen oder rot) = bestanden=false.
# Env: GH_TOKEN, REPO, HEAD_SHA; WARTE_PAUSE (Sekunden zwischen Abfragen, Standard 30), WARTE_MAX (Sekunden bis
#      zum Ende des Prüf-Laufs, Standard 13200), WARTE_OHNE_LAUF (Sekunden, nach denen ein nie gestarteter Lauf
#      als fehlend gilt, Standard 900). Ausgabe: bestanden=true|false, freigabe=true|false nach $GITHUB_OUTPUT,
#      zusätzlich abgebrochen=true, wenn der Prüf-Lauf wegen Rate-Limit/Zeitlimit kein Urteil hat (Marke tor-abgebrochen).
set -uo pipefail
OUT="${GITHUB_OUTPUT:-/dev/stdout}"
PAUSE="${WARTE_PAUSE:-30}"; MAX="${WARTE_MAX:-13200}"; OHNE="${WARTE_OHNE_LAUF:-900}"
: "${REPO:?REPO fehlt}" "${HEAD_SHA:?HEAD_SHA fehlt}"

ende() {   # $1 bestanden, $2 freigabe, $3 Grund
  { echo "bestanden=$1"; echo "freigabe=$2"; } >> "$OUT"
  echo "urteil-lesen: bestanden=$1 freigabe=$2 ($3)"
  exit 0
}

start=$SECONDS
while :; do
  zeile=$(gh api "repos/$REPO/actions/workflows/abnahme.yml/runs?head_sha=$HEAD_SHA&event=pull_request_target&per_page=20" 2>/dev/null \
    | jq -r --arg h "$HEAD_SHA" '[.workflow_runs[]? | select(.head_sha == $h)] | sort_by(.created_at) | last // empty
        | [.id, .status, (.conclusion // "-")] | @tsv' 2>/dev/null || true)
  vergangen=$((SECONDS - start))
  if [ -z "$zeile" ]; then
    [ "$vergangen" -lt "$OHNE" ] && [ "$vergangen" -lt "$MAX" ] || ende false false "kein Prüf-Lauf für $HEAD_SHA gefunden"
  else
    id=${zeile%%$'\t'*}; rest=${zeile#*$'\t'}; status=${rest%%$'\t'*}
    [ "$status" = completed ] && break
    [ "$vergangen" -lt "$MAX" ] || ende false false "Prüf-Lauf $id nach ${MAX}s nicht fertig (Status $status)"
  fi
  sleep "$PAUSE"
done

jobs=$(gh api "repos/$REPO/actions/runs/$id/jobs?filter=latest&per_page=100" 2>/dev/null) || ende false false "Jobs von Lauf $id nicht lesbar"
j() { jq -r "$1" <<<"$jobs" 2>/dev/null || echo "-"; }
u=$(j '[.jobs[]? | select(.name == "urteil")] | first | .conclusion // "-"')
best=$(j '[.jobs[]? | select(.name == "urteil")] | first | [.steps[]? | select(.name == "tor-bestanden")] | first | .conclusion // "-"')
frei=$(j '[.jobs[]? | select(.name == "urteil")] | first | [.steps[]? | select(.name == "tor-freigabe-noetig")] | first | .conclusion // "-"')
abg=$(j '[.jobs[]? | select(.name == "urteil")] | first | [.steps[]? | select(.name == "tor-abgebrochen")] | first | .conclusion // "-"')
# Prüfer abgebrochen (Rate-Limit/Zeitlimit, kein Urteil): nie bestanden, aber als „abgebrochen“ kenntlich (Ausgabe
# abgebrochen=true, nur in diesem Fall). Der Endjob abnahme meldet dann „abgebrochen“ statt „nicht bestanden“.
if [ "$u" = success ] && [ "$abg" = success ] && [ "$best" != success ]; then
  echo "abgebrochen=true" >> "$OUT"
  ende false false "Lauf $id: Prüfer abgebrochen, kein Urteil"
fi
if [ "$u" = success ] && [ "$best" = success ]; then
  [ "$frei" = success ] && ende true true "Lauf $id: bestanden, Freigabe nötig"
  ende true false "Lauf $id: bestanden"
fi
ende false false "Lauf $id: urteil=$u bestanden=$best"
