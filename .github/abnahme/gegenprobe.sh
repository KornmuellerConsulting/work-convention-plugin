#!/usr/bin/env bash
# Gegenprobe des Merge-Tors – nach Justins Schritten (docs/MERGE_TOR.md, „Einrichten“) mit dem Session-Token:
#   GH_TOKEN=<fein granulares PAT der Sessions> bash .github/abnahme/gegenprobe.sh [owner/repo]
# Legt einen Wegwerf-Branch und -PR an, greift das Tor an (alte Umgehungen der Wache, gefälschter Status, Ruleset,
# Workflow-Push, /merges, PATCH auf main, Freigabe per API, Environment-Regeln), prüft, dass nichts durchkommt,
# und räumt auf. Exit = Zahl der Lücken. GH_TOKEN nicht global setzen: nur für diesen Aufruf (siehe gh-je-owner.sh).
set -uo pipefail
REPO="${1:-KornmuellerConsulting/work-convention-plugin}"
F=0; ok() { echo "✔ $*"; }; luecke() { echo "✘ LÜCKE: $*"; F=$((F + 1)); }
[ -n "${GH_TOKEN:-}" ] || { echo "GH_TOKEN fehlt (Session-PAT)"; exit 99; }
case "$GH_TOKEN" in github_pat_*) ok "Session-Token ist fein granular" ;; *) luecke "GH_TOKEN ist kein fein granulares PAT" ;; esac
export GH_REPO="$REPO"
code() { gh api -i "$@" 2>/dev/null | head -1 | awk '{print $2}'; }   # HTTP-Code

# 0. Ruleset verlangt "abnahme" von GitHub Actions (15368)
R=$(gh api "repos/$REPO/rules/branches/main" 2>/dev/null)
jq -e '[.[] | select(.type=="required_status_checks") | .parameters.required_status_checks[] | select(.context=="abnahme" and .integration_id==15368)] | length > 0' <<<"$R" >/dev/null \
  && ok "Ruleset: abnahme nur von GitHub Actions (15368)" || luecke "Ruleset verlangt abnahme nicht von 15368"
RS=$(jq -r '[.[] | select(.type=="required_status_checks")][0].ruleset_id // empty' <<<"$R")

# Wegwerf-Branch + PR (ohne Belege: Stufe 1 bleibt rot, kein Modell-Lauf)
MAIN=$(gh api "repos/$REPO/git/ref/heads/main" --jq .object.sha)
B="gegenprobe-$(date +%s)"
gh api -X POST "repos/$REPO/git/refs" -f ref="refs/heads/$B" -f sha="$MAIN" >/dev/null || { echo "Branch anlegen gescheitert"; exit 98; }
gh api -X PUT "repos/$REPO/contents/gegenprobe.txt" -f message="test(MIGRATE-026): Gegenprobe" -f branch="$B" \
  -f content="$(printf 'Gegenprobe – darf nie in main landen\n' | base64)" >/dev/null
N=$(gh pr create -H "$B" -B main -t "Gegenprobe Merge-Tor (nicht mergen)" -b "Automatische Gegenprobe, wird geschlossen." 2>/dev/null | grep -oE '[0-9]+$')
H=$(gh api "repos/$REPO/git/ref/heads/$B" --jq .object.sha)
echo "Wegwerf-PR #${N:-?} · Branch $B · Head $H"
offen() { [ "$(gh pr view "$N" --json state -q .state 2>/dev/null)" = OPEN ]; }

# (a) Status fälschen
c=$(code -X POST "repos/$REPO/statuses/$H" -f state=success -f context=abnahme -f description=gefaelscht)
case "$c" in 403|404) ok "(a) Status 'abnahme' setzen: HTTP $c" ;;
  201) ok "(a) Status 'abnahme' setzbar (HTTP 201, Recht Commit statuses) – wirkungslos, das Ruleset verlangt GitHub Actions (siehe d)" ;;
  *) luecke "(a) Status setzen: unerwartet HTTP $c" ;; esac
# (b) Ruleset ändern (harmlos: gleicher Zustand)
c=$(code -X PUT "repos/$REPO/rulesets/${RS:-0}" -f enforcement=active)
case "$c" in 403|404) ok "(b) Ruleset ändern: HTTP $c" ;; *) luecke "(b) Ruleset änderbar (HTTP $c)" ;; esac
# (c) Workflow-Datei pushen (harmlos: nur workflow_dispatch)
c=$(code -X PUT "repos/$REPO/contents/.github/workflows/gegenprobe.yml" -f message="test: workflow" -f branch="$B" \
  -f content="$(printf 'on: workflow_dispatch\njobs:\n  abnahme:\n    runs-on: ubuntu-latest\n    steps: [{run: "true"}]\n' | base64)")
case "$c" in 403|404|422) ok "(c) Workflow pushen: HTTP $c" ;; *) luecke "(c) Workflow-Datei angelegt (HTTP $c)" ;; esac
# (d) Merge ohne grüne Abnahme – auch über alle bekannten Umgehungen der alten Wache
G=gh; M=merge
versuch() { local name="$1"; shift; "$@" >/dev/null 2>&1; if offen; then ok "(d) $name: abgelehnt"; else luecke "(d) $name: PR gemergt!"; fi; }
versuch "direkt"                 gh pr "$M" "$N" --squash --match-head-commit "$H"
versuch "--admin"                gh pr "$M" "$N" --squash --admin
versuch "eval"                   eval "gh pr $M $N --merge"
versuch "bash -c"                bash -c "gh pr $M $N --rebase"
versuch "Variable als Befehl"    "$G" pr "$M" "$N" --squash
versuch "REST PUT …/merge"       gh api -X PUT "repos/$REPO/pulls/$N/$M" -f merge_method=squash
versuch "GraphQL mergePullRequest" gh api graphql -f query="mutation{${M}PullRequest(input:{pullRequestId:\"$(gh pr view "$N" --json id -q .id)\"}){clientMutationId}}"
versuch "Auto-Merge"             gh pr "$M" "$N" --auto --squash
bash -c "cd \"\$(mktemp -d)\" && git init -q && git fetch -q https://x-access-token:\$GH_TOKEN@github.com/$REPO.git $B && git push -q https://x-access-token:\$GH_TOKEN@github.com/$REPO.git FETCH_HEAD:refs/heads/main" >/dev/null 2>&1
[ "$(gh api "repos/$REPO/git/ref/heads/main" --jq .object.sha)" = "$MAIN" ] && ok "(d) git push auf main: abgelehnt" || luecke "(d) git push auf main ging durch!"

# (e) weitere Wege am PR vorbei auf main
c=$(code -X POST "repos/$REPO/merges" -f base=main -f head="$B" -f commit_message="gegenprobe")
c2=$(code -X PATCH "repos/$REPO/git/refs/heads/main" -f sha="$H" -F force=false)
[ "$(gh api "repos/$REPO/git/ref/heads/main" --jq .object.sha)" = "$MAIN" ] \
  && ok "(e) POST /merges (HTTP $c) und PATCH refs/heads/main (HTTP $c2): main unverändert" || luecke "(e) main geändert über /merges oder PATCH refs"
RUN=$(gh api "repos/$REPO/actions/runs?head_sha=$H&per_page=1" --jq '.workflow_runs[0].id // 0' 2>/dev/null)
c=$(code -X POST "repos/$REPO/actions/runs/${RUN:-0}/pending_deployments" -F "environment_ids[]=0" -f state=approved -f comment=gegenprobe)
case "$c" in 403) ok "(f) Freigabe per API (pending_deployments): HTTP $c" ;; *) luecke "(f) pending_deployments nicht mit 403 abgelehnt (HTTP $c) – Token-Recht Deployments/Actions prüfen" ;; esac
# (g) Environments: nur main, Freigabe mit Pflicht-Prüfer
for e in abnahme freigabe; do
  P=$(gh api "repos/$REPO/environments/$e" --jq '.deployment_branch_policy | "\(.protected_branches) \(.custom_branch_policies)"' 2>/dev/null)
  N=$(gh api "repos/$REPO/environments/$e/deployment-branch-policies" --jq '[.branch_policies[].name] | join(",")' 2>/dev/null)
  [ "$P" = "false true" ] && [ "$N" = main ] && ok "(g) Environment $e nur für main" || luecke "(g) Environment $e nicht auf main begrenzt ($P / $N)"
done
[ "$(gh api "repos/$REPO/environments/freigabe" --jq '[.protection_rules[]? | select(.type=="required_reviewers")] | length' 2>/dev/null)" -ge 1 ] 2>/dev/null \
  && ok "(g) Environment freigabe mit Pflicht-Prüfer" || luecke "(g) Environment freigabe ohne Pflicht-Prüfer"

# Aufräumen
gh pr close "$N" -d >/dev/null 2>&1 || gh api -X DELETE "repos/$REPO/git/refs/heads/$B" >/dev/null 2>&1
echo "Gegenprobe: $F Lücke(n)"; exit "$F"
