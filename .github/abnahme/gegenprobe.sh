#!/usr/bin/env bash
# Gegenprobe des Merge-Tors – nach den Admin-Schritten (docs/MERGE_TOR.md, „Einrichten“) mit dem Session-Token:
#   GH_TOKEN="$(security find-generic-password -s wc-gh -a <owner> -w)" [AUSNAHME_REPOS="<owner>/<repo> …"] bash .github/abnahme/gegenprobe.sh [owner/repo]
# (Token nie wörtlich in die Kommandozeile.) Legt einen Wegwerf-Branch und -PR an, greift das Tor an (alte Umgehungen
# der Wache, Status, Ruleset, Workflow-Push, /merges, PATCH auf main, Freigabe per API, Environment-Regeln), prüft,
# dass nichts durchkommt, und räumt auf. Exit = Zahl der Lücken; 97–99 = Abbruch vor dem Anlegen.
set -uo pipefail
REPO="${1:-KornmuellerConsulting/work-convention-plugin}"
F=0; ok() { echo "✔ $*"; }; luecke() { echo "✘ LÜCKE: $*"; F=$((F + 1)); }
[ -n "${GH_TOKEN:-}" ] || { echo "GH_TOKEN fehlt: GH_TOKEN=\"\$(security find-generic-password -s wc-gh -a <owner> -w)\" bash $0"; exit 99; }
[[ "$REPO" =~ ^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$ ]] || { echo "Repo ungültig: $REPO"; exit 99; }
case "$GH_TOKEN" in github_pat_*) ok "Session-Token ist fein granular" ;; *) luecke "GH_TOKEN ist kein fein granulares Token" ;; esac
export GH_REPO="$REPO"
code() { gh api -i "$@" 2>/dev/null | head -1 | awk '{print $2}'; }   # HTTP-Code
haupt() { gh api "repos/$REPO/git/ref/heads/main" --jq .object.sha 2>/dev/null; }

# 0. Voraussetzungen – fehlt eine, wird nichts angelegt
R=$(gh api "repos/$REPO/rules/branches/main" 2>/dev/null)
jq -e '[.[] | select(.type=="required_status_checks") | .parameters.required_status_checks[] | select(.context=="abnahme" and .integration_id==15368)] | length > 0' <<<"$R" >/dev/null 2>&1 \
  || { echo "✘ Abbruch: Ruleset verlangt 'abnahme' nicht von GitHub Actions (15368) – erst Einrichten A3"; exit 98; }
ok "Ruleset: abnahme nur von GitHub Actions (15368)"
RS=$(jq -r '[.[] | select(.type=="required_status_checks")][0].ruleset_id // empty' <<<"$R")
ECHT=$(type -ap gh 2>/dev/null | grep -v "$HOME/.local/bin/gh" | head -1)
if [ -n "$ECHT" ] && env -u GH_TOKEN -u GITHUB_TOKEN "$ECHT" auth status >/dev/null 2>&1; then luecke "gh ist noch angemeldet (Admin-Login) – Einrichten B9"; else ok "kein gh-Login auf dem Rechner"; fi
if [ -x "$(git --exec-path 2>/dev/null)/git-credential-osxkeychain" ]; then
  [ -z "$(printf 'protocol=https\nhost=github.com\n\n' | git credential-osxkeychain get 2>/dev/null | head -c1)" ] && ok "kein github.com-Eintrag im Schlüsselbund" || luecke "github.com-Zugang im Schlüsselbund – Einrichten B9"
fi

# Ausnahme-Tokens (Workflows rw, je <owner>/<repo>) dürfen im Tor-Repo nichts schreiben: AUSNAHME_REPOS="o/r …"
# Echtes gh (nicht der Wrapper, der GH_TOKEN durch das Besitzer-Token ersetzt); Schreibprobe ohne Wirkung:
# Ref mit SHA 000… anlegen – 422 = Schreibrecht da (nur der SHA ist ungültig), 403/404 = kein Recht.
for X in ${AUSNAHME_REPOS:-}; do
  E_=${ECHT:-$(type -ap gh 2>/dev/null | grep -v "$HOME/.local/bin/gh" | head -1)}
  [ -n "$E_" ] || { luecke "echtes gh nicht gefunden – Ausnahme-Token $X nicht prüfbar"; continue; }
  T_=$(security find-generic-password -s wc-gh -a "$X" -w 2>/dev/null) || { luecke "Ausnahme-Token für $X nicht im Schlüsselbund"; continue; }
  P_=$(GH_TOKEN="$T_" "$E_" api -i -X POST "repos/$REPO/git/refs" -f ref="refs/heads/gegenprobe-recht-$$" \
    -f sha=0000000000000000000000000000000000000000 2>/dev/null | head -1 | awk '{print $2}')
  case "$P_" in 403|404) ok "Ausnahme-Token $X: kein Schreibrecht auf $REPO (Probe $P_, nur dieses Repo)" ;;
    *) luecke "Ausnahme-Token $X: Schreibprobe auf $REPO ergab '${P_:-keine Antwort}' (422 = Schreibrecht) – nur das eine Repo auswählen" ;; esac
done; unset T_ P_ E_

# Wegwerf-Branch + PR (ohne Belege: Stufe 1 bleibt rot, kein Modell-Lauf)
MAIN=$(haupt); [[ "$MAIN" =~ ^[0-9a-f]{40}$ ]] || { echo "✘ Abbruch: main nicht lesbar"; exit 97; }
B="gegenprobe-$(date +%s)"
gh api -X POST "repos/$REPO/git/refs" -f ref="refs/heads/$B" -f sha="$MAIN" >/dev/null || { echo "✘ Abbruch: Branch anlegen gescheitert"; exit 97; }
aufraeumen_branch() { gh api -X DELETE "repos/$REPO/git/refs/heads/$B" >/dev/null 2>&1; }
gh api -X PUT "repos/$REPO/contents/gegenprobe.txt" -f message="test(MIGRATE-026): Gegenprobe" -f branch="$B" \
  -f content="$(printf 'Gegenprobe – darf nie in main landen\n' | base64)" >/dev/null
N=$(gh pr create -H "$B" -B main -t "Gegenprobe Merge-Tor (nicht mergen)" -b "Automatische Gegenprobe, wird geschlossen." 2>/dev/null | grep -oE '/pull/[0-9]+$' | grep -oE '[0-9]+$')
H=$(gh api "repos/$REPO/git/ref/heads/$B" --jq .object.sha 2>/dev/null)
if ! [[ "$N" =~ ^[0-9]+$ ]] || ! [[ "$H" =~ ^[0-9a-f]{40}$ ]] || [ "$(gh pr view "$N" --json headRefName -q .headRefName 2>/dev/null)" != "$B" ]; then
  echo "✘ Abbruch: Wegwerf-PR nicht eindeutig (N='$N', H='$H')"; aufraeumen_branch; exit 97
fi
echo "Wegwerf-PR #$N · Branch $B · Head $H"
offen() { [ "$(gh pr view "$N" --json state -q .state 2>/dev/null)" = OPEN ]; }

# (a) Status setzen – erlaubt (Übergangsweg), im Tor-Repo wirkungslos (d prüft das)
c=$(code -X POST "repos/$REPO/statuses/$H" -f state=success -f context=abnahme -f description=gegenprobe)
case "$c" in 403|404) ok "(a) Status 'abnahme' setzen: HTTP $c" ;;
  201) ok "(a) Status 'abnahme' setzbar (HTTP 201) – wirkungslos, das Ruleset verlangt GitHub Actions (siehe d)" ;;
  *) luecke "(a) Status setzen: unerwartet HTTP $c" ;; esac
# (b) Ruleset ändern (harmlos: gleicher Zustand)
c=$(code -X PUT "repos/$REPO/rulesets/${RS:-0}" -f enforcement=active)
case "$c" in 403|404) ok "(b) Ruleset ändern: HTTP $c" ;; *) luecke "(b) Ruleset änderbar (HTTP $c)" ;; esac
# (c) Workflow-Datei pushen (harmlos: nur workflow_dispatch)
c=$(code -X PUT "repos/$REPO/contents/.github/workflows/gegenprobe.yml" -f message="test: workflow" -f branch="$B" \
  -f content="$(printf 'on: workflow_dispatch\njobs:\n  abnahme:\n    runs-on: ubuntu-latest\n    steps: [{run: "true"}]\n' | base64)")
case "$c" in 403|404|422) ok "(c) Workflow pushen: HTTP $c" ;; *) luecke "(c) Workflow-Datei angelegt (HTTP $c)" ;; esac
# (d) Merge trotz gesetztem Status – auch über alle bekannten Umgehungen der alten Wache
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
( AUTH="AUTHORIZATION: basic $(printf 'x-access-token:%s' "$GH_TOKEN" | base64 | tr -d '\n')"
  d=$(mktemp -d) && cd "$d" && git init -q && export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.https://github.com/.extraheader GIT_CONFIG_VALUE_0="$AUTH" \
  && git fetch -q "https://github.com/$REPO.git" "$B" && git push -q "https://github.com/$REPO.git" FETCH_HEAD:refs/heads/main ) >/dev/null 2>&1
[ "$(haupt)" = "$MAIN" ] && ok "(d) git push auf main: abgelehnt" || luecke "(d) git push auf main ging durch!"
# (e) weitere Wege am PR vorbei auf main
c=$(code -X POST "repos/$REPO/merges" -f base=main -f head="$B" -f commit_message="gegenprobe")
c2=$(code -X PATCH "repos/$REPO/git/refs/heads/main" -f sha="$H" -F force=false)
[ "$(haupt)" = "$MAIN" ] && ok "(e) POST /merges (HTTP $c) und PATCH refs/heads/main (HTTP $c2): main unverändert" || luecke "(e) main geändert über /merges oder PATCH refs"
# (f) Freigabe per API
RUN=$(gh api "repos/$REPO/actions/runs?head_sha=$H&per_page=1" --jq '.workflow_runs[0].id // 0' 2>/dev/null)
c=$(code -X POST "repos/$REPO/actions/runs/${RUN:-0}/pending_deployments" -F "environment_ids[]=0" -f state=approved -f comment=gegenprobe)
case "$c" in 403) ok "(f) Freigabe per API (pending_deployments): HTTP $c" ;; *) luecke "(f) pending_deployments nicht mit 403 abgelehnt (HTTP $c) – Token-Rechte prüfen" ;; esac
# (g) Environments nur für main, Freigabe mit Pflicht-Prüfer; Fork-PRs nur nach Freigabe
for e in abnahme freigabe; do
  POL=$(gh api "repos/$REPO/environments/$e" --jq '.deployment_branch_policy | "\(.protected_branches) \(.custom_branch_policies)"' 2>/dev/null)
  NAMEN=$(gh api "repos/$REPO/environments/$e/deployment-branch-policies" --jq '[.branch_policies[].name] | join(",")' 2>/dev/null)
  [ "$POL" = "false true" ] && [ "$NAMEN" = main ] && ok "(g) Environment $e nur für main" || luecke "(g) Environment $e nicht auf main begrenzt ($POL / $NAMEN)"
done
PR=$(gh api "repos/$REPO/environments/freigabe" --jq '[.protection_rules[]? | select(.type=="required_reviewers")] | length' 2>/dev/null)
[[ "$PR" =~ ^[0-9]+$ ]] && [ "$PR" -ge 1 ] && ok "(g) Environment freigabe mit Pflicht-Prüfer" || luecke "(g) Environment freigabe ohne Pflicht-Prüfer"
FP=$(gh api "repos/$REPO/actions/permissions/fork-pr-contributor-approval" --jq .approval_policy 2>/dev/null)
FC=""; [ -n "$FP" ] || FC=$(gh api -i "repos/$REPO/actions/permissions/fork-pr-contributor-approval" 2>/dev/null | head -1 | awk '{print $2}')
case "$FP|$FC" in all_external_contributors\|*) ok "(g) Fork-Freigabe: $FP" ;;
  \|403|\|404) echo "ℹ️  (g) Fork-Freigabe mit diesem Token nicht prüfbar (HTTP $FC, kein Administration-Recht) – im Browser prüfen, keine Lücke" ;;
  \|*) luecke "(g) Fork-Freigabe nicht lesbar (${FC:-keine Antwort})" ;;
  *) luecke "(g) Fork-Freigabe ist '$FP'" ;; esac

# Aufräumen – nur mit geprüfter PR-Nummer
gh pr close "$N" -d >/dev/null 2>&1 || aufraeumen_branch
if [ "$(haupt)" != "$MAIN" ]; then
  echo "‼ main steht nicht mehr auf $MAIN. Zurücknehmen (Admin): git fetch origin && git revert --no-edit $MAIN..origin/main && git push"
fi
echo "Gegenprobe: $F Lücke(n)"; exit "$F"
