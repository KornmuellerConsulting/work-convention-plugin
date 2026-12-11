#!/usr/bin/env bash
# merge-komfort.sh — von guards.sh bei jedem Bash-Befehl mit „merge“ aufgerufen (v3.0). Hart ist der GitHub-Check
# "abnahme" (docs/MERGE_TOR.md). In Repos MIT .github/workflows/abnahme.yml erinnert dies nur (fail-open). In Repos
# OHNE Tor-Workflow (Übergang, z. B. apps) ist es die Sperre und blockt im Zweifel: jede unklare Form mit gh und merge
# (eval, sh -c, xargs, command, Pfad, Variable, Text), jeder API-Merge, Fork-PRs, und wenn GitHub nicht antwortet.
IN=$(cat); CMD=$(jq -r '.tool_input.command // empty' <<<"$IN" 2>/dev/null) || exit 0
P=$(jq -r '.cwd // empty' <<<"$IN" 2>/dev/null); [ -d "$P" ] || P="${CLAUDE_PROJECT_DIR:-$PWD}"
[ "${WORK_CONVENTION_MERGE_TOR:-$(sed -n 's/^WORK_CONVENTION_MERGE_TOR=//p' "$P/.env" 2>/dev/null | head -1 | tr -d "\"'")}" = off ] && exit 0
TOP=$(git -C "$P" rev-parse --show-toplevel 2>/dev/null || echo "$P"); TOR=0; [ -f "$TOP/.github/workflows/abnahme.yml" ] && TOR=1
nein() { printf '🚫 BLOCKED: Merge-Tor. %s\n' "$*" >&2; exit 2; }
NACKT=$(printf '%s' "$CMD" | tr -d "\"'\\\\")
grep -qE '(^|[^[:alnum:]_.-])gh([^[:alnum:]_.-]|$)' <<<"$NACKT" && grep -qE 'pulls/[^/[:space:]]+/merge|/merges([^[:alnum:]]|$)|mergePullRequest|enablePullRequestAutoMerge|enqueuePullRequest' <<<"$NACKT" \
  && nein "Merge über die GitHub-API ist gesperrt – nur gh pr merge <nr> --match-head-commit <sha> bei grünem Check abnahme."
grep -qE '(^|[^[:alnum:]_.-])gh([^[:alnum:]_.-]|$)' <<<"$NACKT" || exit 0
OHNE_GIT=$(sed -E 's/git[[:space:]]+merge(-base|-file|-tree)?//g; s/--no-merges//g' <<<"$NACKT")
VAR=0; grep -qE '(^|[^[:alnum:]_.-])gh[[:space:]]+(pr[[:space:]]+)?[$`]' <<<"$NACKT" && VAR=1
grep -qi merge <<<"$OHNE_GIT" || [ "$VAR" = 1 ] || exit 0
KERN="$NACKT"; CDRE='^[[:space:]]*cd[[:space:]]+[^;&|`$()<>]+&&[[:space:]]*'
while [[ "$KERN" =~ $CDRE ]]; do KERN="${KERN#"${BASH_REMATCH[0]}"}"; done
if ! grep -qE '^[[:space:]]*gh[[:space:]]+pr[[:space:]]+merge([[:space:]][^;&|`$()<>]*)?$' <<<"$KERN"; then
  [ "$TOR" = 1 ] && exit 0
  nein "Merge in unklarer Form (eval, sh -c, xargs, command, Pfad, Variable oder Text mit Erwähnung) – in diesem Repo ohne Tor-Workflow nur direkt: gh pr merge <nr> --match-head-commit <sha>. Text, der den Befehl erwähnt, per Datei (-F/--body-file)."
fi
A="$KERN"
grep -qE -- '--disable-auto' <<<"$A" && exit 0
grep -qE -- '--admin' <<<"$A" && nein "--admin umgeht die Regeln des Repos – nie verwenden."
NR=$(sed -E 's/^.*gh[[:space:]]+pr[[:space:]]+merge//' <<<"$A" | grep -oE '(^|[[:space:]])(#?[0-9]+|https://[^[:space:]]+/pull/[0-9]+)([[:space:]]|$)' | head -1 | tr -d ' #')
[ -n "$NR" ] || nein "PR-Nummer oder -URL angeben – sonst mergt gh den PR des ausgecheckten Branches."
SHA=$(grep -oE -- '--match-head-commit[= ][0-9a-f]{40}' <<<"$A" | grep -oE '[0-9a-f]{40}$')
REPO=$(grep -oE -- '(-R|--repo)[= ][^[:space:]]+' <<<"$A" | head -1 | sed -E 's/^(-R|--repo)[= ]//')
STAND=$(cd "$P" 2>/dev/null && gh pr view "$NR" ${REPO:+-R "$REPO"} --json headRefOid,isCrossRepository,statusCheckRollup \
  -q '.headRefOid + " " + (.isCrossRepository | tostring) + " " + ([.statusCheckRollup[]? | select((.name // .context) == "abnahme") | (.conclusion // .state)] | first // "FEHLT")' 2>/dev/null)
if ! [[ "$STAND" =~ ^[0-9a-f]{40}\ (true|false)\ [A-Z_]+$ ]]; then
  [ "$TOR" = 1 ] && exit 0      # Tor-Repo: GitHub entscheidet
  nein "Stand des PRs nicht ermittelbar (gh) – in diesem Repo ohne Tor-Workflow kein Merge ohne Prüfung."
fi
read -r KOPF FORK CHECK <<<"$STAND"
[ "$FORK" = false ] || nein "PR aus einem Fork – sein Check 'abnahme' kann aus dem Fork-Workflow stammen. Nicht mergen; Änderung in einen eigenen Branch übernehmen."
[ -n "$SHA" ] || nein "--match-head-commit fehlt – anhängen: --match-head-commit $KOPF"
[ "$SHA" = "$KOPF" ] || nein "--match-head-commit ist nicht der Head des PRs ($KOPF) – neuer Push, neue Abnahme."
[ "$CHECK" = SUCCESS ] || nein "Check 'abnahme' ist $CHECK – erst grün (/abnahme), dann mergen."
exit 0
