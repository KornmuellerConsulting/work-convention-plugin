#!/usr/bin/env bash
# merge-komfort.sh — PreToolUse Bash, nur bei `gh pr merge …` und `gh api …` (hooks.json "if"). v3.0
# Hart ist der GitHub-Check "abnahme" (docs/MERGE_TOR.md). Dies hier deckt die Repos ohne Tor-Workflow (Übergang, z. B.
# apps) und erinnert überall: Merge nur per `gh pr merge <nr> --match-head-commit <sha>` bei grünem Check, nie per API,
# nie --admin, nie aus Forks. Kein Shell-Nachbau: Formen hinter eval/bash -c sieht der Filter nicht.
CMD=$(jq -r '.tool_input.command // empty' 2>/dev/null) || exit 0
[ "${WORK_CONVENTION_MERGE_TOR:-$(sed -n 's/^WORK_CONVENTION_MERGE_TOR=//p' "${CLAUDE_PROJECT_DIR:-.}/.env" 2>/dev/null | head -1 | tr -d "\"'")}" = off ] && exit 0
nein() { printf '🚫 BLOCKED: Merge-Tor. %s\n' "$*" >&2; exit 2; }
grep -qE '(^|[[:space:]])gh[[:space:]]+api[[:space:]]' <<<"$CMD" && grep -qE 'pulls/[^/[:space:]]+/merge|/merges([^[:alnum:]]|$)|mergePullRequest|enablePullRequestAutoMerge|enqueuePullRequest' <<<"$CMD" \
  && nein "Merge über die GitHub-API ist gesperrt – nur gh pr merge <nr> --match-head-commit <sha> bei grünem Check abnahme."
A=$(grep -oE '(^|[;&|(]|[[:space:]])gh[[:space:]]+pr[[:space:]]+merge([[:space:]].*)?$' <<<"$CMD" | head -1)
[ -n "$A" ] || exit 0
grep -qE -- '--disable-auto' <<<"$A" && exit 0
grep -qE -- '--admin' <<<"$A" && nein "--admin umgeht die Regeln des Repos – nie verwenden."
NR=$(sed -E 's/^.*gh[[:space:]]+pr[[:space:]]+merge//' <<<"$A" | grep -oE '(^|[[:space:]])(#?[0-9]+|https://[^[:space:]]+/pull/[0-9]+)([[:space:]]|$)' | head -1 | tr -d ' #')
[ -n "$NR" ] || nein "PR-Nummer oder -URL angeben – sonst mergt gh den PR des ausgecheckten Branches."
SHA=$(grep -oE -- '--match-head-commit[= ][0-9a-f]{40}' <<<"$A" | grep -oE '[0-9a-f]{40}$')
REPO=$(grep -oE -- '(-R|--repo)[= ][^[:space:]]+' <<<"$A" | head -1 | sed -E 's/^(-R|--repo)[= ]//')
STAND=$(gh pr view "$NR" ${REPO:+-R "$REPO"} --json headRefOid,isCrossRepository,statusCheckRollup \
  -q '.headRefOid + " " + (.isCrossRepository | tostring) + " " + ([.statusCheckRollup[]? | select((.name // .context) == "abnahme") | (.conclusion // .state)] | first // "FEHLT")' 2>/dev/null)
[ -n "$STAND" ] || exit 0                       # nicht ermittelbar: GitHub entscheidet
read -r KOPF FORK CHECK <<<"$STAND"
[ "$FORK" = false ] || nein "PR aus einem Fork – sein Check 'abnahme' kann aus dem Fork-Workflow stammen. Nicht mergen; Änderung in einen eigenen Branch übernehmen."
[ -n "$SHA" ] || nein "--match-head-commit fehlt – anhängen: --match-head-commit $KOPF"
[ "$SHA" = "$KOPF" ] || nein "--match-head-commit ist nicht der Head des PRs ($KOPF) – neuer Push, neue Abnahme."
[ "$CHECK" = SUCCESS ] || nein "Check 'abnahme' ist $CHECK – erst grün (/abnahme), dann mergen."
exit 0
