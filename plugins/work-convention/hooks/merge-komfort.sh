#!/usr/bin/env bash
# merge-komfort.sh — PreToolUse Bash, nur bei `gh pr merge …` (hooks.json "if"). v3.0
# Komfort, keine Sicherheitsgrenze: Die harte Grenze ist der GitHub-Check "abnahme" (docs/MERGE_TOR.md).
# Darum fail-open, wenn GitHub nicht erreichbar ist – und kein Nachbau der Shell mehr.
CMD=$(jq -r '.tool_input.command // empty' 2>/dev/null) || exit 0
A=$(grep -oE '(^|[;&|(]|[[:space:]])gh[[:space:]]+pr[[:space:]]+merge([[:space:]].*)?$' <<<"$CMD" | head -1) || exit 0
[ -n "$A" ] || exit 0
[ "${WORK_CONVENTION_MERGE_TOR:-$(sed -n 's/^WORK_CONVENTION_MERGE_TOR=//p' "${CLAUDE_PROJECT_DIR:-.}/.env" 2>/dev/null | head -1 | tr -d "\"'")}" = off ] && exit 0
nein() { printf '🚫 BLOCKED: Merge-Tor. %s\n' "$*" >&2; exit 2; }
grep -qE -- '--disable-auto' <<<"$A" && exit 0
grep -qE -- '--admin' <<<"$A" && nein "--admin umgeht die Regeln des Repos – nie verwenden."
NR=$(sed -E 's/^.*gh[[:space:]]+pr[[:space:]]+merge//' <<<"$A" | grep -oE '(^|[[:space:]])(#?[0-9]+|https://[^[:space:]]+/pull/[0-9]+)([[:space:]]|$)' | head -1 | tr -d ' #')
[ -n "$NR" ] || nein "PR-Nummer oder -URL angeben – sonst mergt gh den PR des ausgecheckten Branches."
SHA=$(grep -oE -- '--match-head-commit[= ][0-9a-f]{40}' <<<"$A" | grep -oE '[0-9a-f]{40}$')
REPO=$(grep -oE -- '(-R|--repo)[= ][^[:space:]]+' <<<"$A" | head -1 | sed -E 's/^(-R|--repo)[= ]//')
STAND=$(gh pr view "$NR" ${REPO:+-R "$REPO"} --json headRefOid,statusCheckRollup \
  -q '.headRefOid + " " + ([.statusCheckRollup[]? | select((.name // .context) == "abnahme") | (.conclusion // .state)] | first // "FEHLT")' 2>/dev/null)
[ -n "$STAND" ] || exit 0                       # nicht ermittelbar: GitHub entscheidet
[ -n "$SHA" ] || nein "--match-head-commit fehlt – anhängen: --match-head-commit ${STAND%% *}"
[ "$SHA" = "${STAND%% *}" ] || nein "--match-head-commit ist nicht der Head des PRs (${STAND%% *}) – neuer Push, neue Abnahme."
[ "${STAND#* }" = SUCCESS ] || nein "Check 'abnahme' ist ${STAND#* } – erst grün (/abnahme), dann mergen."
exit 0
