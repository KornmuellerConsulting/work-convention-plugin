#!/usr/bin/env bash
# github-merge-tor.sh <owner/repo> [--anwenden] — Ruleset "Merge-Tor" auf dem Standard-Branch (v3.0)
#   Immer: Änderungen nur per PR, kein Force-Push, kein Löschen, Pflicht-Check "abnahme".
#   Hat das Repo .github/workflows/abnahme.yml: Check NUR von GitHub Actions (integration_id 15368, nicht fälschbar).
#   Sonst (Übergang, z. B. apps): Check von beliebiger Quelle – sperrt API-Merge und Direkt-Push, der Status bleibt
#   aber fälschbar wie vor v3. Ohne --anwenden nur anzeigen. Admin-Recht nötig – führt der Mensch aus, nie eine Session.
set -euo pipefail
REPO="${1:?Aufruf: github-merge-tor.sh <owner/repo> [--anwenden]}"; shift
ANW=0; for a in "$@"; do case "$a" in --anwenden) ANW=1 ;;
  --bots-durchlassen) echo "✘ --bots-durchlassen ist entfernt: bypass_mode always für GitHub Actions ließe jeden Workflow am Tor vorbei. Pipelines auf PRs umstellen (eigener Auftrag)." >&2; exit 2 ;;
  *) echo "✘ unbekannte Option: $a" >&2; exit 2 ;; esac; done
B=$(gh api "repos/$REPO" --jq .default_branch)
if gh api "repos/$REPO/contents/.github/workflows/abnahme.yml?ref=$B" >/dev/null 2>&1; then
  CHECK='{"context":"abnahme","integration_id":15368}'; ART="hart (Workflow vorhanden)"
else CHECK='{"context":"abnahme"}'; ART="Übergang ohne Workflow (Status fälschbar, API-Merge und Direkt-Push gesperrt)"; fi
SEIT=$(date -u -v-30d +%FT00:00:00Z 2>/dev/null || date -u -d '30 days ago' +%FT00:00:00Z)
# Direkt-Commits = auf der first-parent-Kette von $B, ein Elternteil, kein „(#nr)“ – Commits aus Merges ohne Squash zählen nicht.
DIREKT=$(gh api --paginate "repos/$REPO/commits?sha=$B&since=$SEIT&per_page=100" --jq '.[] | {sha, p: [.parents[].sha], m: (.commit.message | split("\n")[0])}' \
  | jq -s 'INDEX(.sha) as $i | def kette($s): if $i[$s] then $i[$s], kette($i[$s].p[0] // "") else empty end;
      [if length > 0 then kette(.[0].sha) else empty end | select((.p | length) == 1 and (.m | test("\\(#[0-9]+\\)$") | not))] | length')
ID=$(gh api "repos/$REPO/rulesets" --jq '[.[] | select(.name=="Merge-Tor")][0].id // empty')
ALT='{"name":"Merge-Tor","target":"branch","enforcement":"active","bypass_actors":[],"rules":[]}'
[ -n "$ID" ] && ALT=$(gh api "repos/$REPO/rulesets/$ID")
# Vorhandene Regeln bleiben; Pflicht-Check, PR-Pflicht, Force-Push- und Löschsperre kommen dazu – nie schwächer.
BODY=$(jq --arg b "refs/heads/$B" --argjson c "$CHECK" '{name, target, enforcement: "active",
  bypass_actors: (.bypass_actors // []), conditions: (.conditions // {ref_name: {include: [$b], exclude: []}}),
  rules: ((.rules // []) as $r | ($r | map(if .type == "required_status_checks" then .parameters.required_status_checks =
      ([.parameters.required_status_checks[] | select(.context != "abnahme")] + [$c]) else . end))
    + (if any($r[]; .type == "required_status_checks") then [] else [{type: "required_status_checks", parameters: {strict_required_status_checks_policy: false, required_status_checks: [$c]}}] end)
    + [{type: "pull_request", parameters: {required_approving_review_count: 0, dismiss_stale_reviews_on_push: false,
        require_code_owner_review: false, require_last_push_approval: false, required_review_thread_resolution: false}},
       {type: "non_fast_forward"}, {type: "deletion"}] | unique_by(.type))}' <<<"$ALT")
echo "Repo $REPO, Branch $B, Ruleset: $([ -n "$ID" ] && echo "vorhanden (id $ID), wird ergänzt" || echo neu) · Tor: $ART"
echo "$BODY" | jq -c '.rules[] | {type, checks: .parameters.required_status_checks?}'
echo "bypass_actors: $(jq -c '.bypass_actors' <<<"$BODY")"
jq -e '[.bypass_actors[]? | select(.bypass_mode == "always")] | length > 0' <<<"$BODY" >/dev/null \
  && echo "⚠️  bypass_mode always im Ruleset: diese Akteure umgehen ALLE Regeln, auch das Tor – im Ruleset prüfen und entfernen."
[ "$DIREKT" -gt 0 ] && echo "⚠️  $DIREKT Direkt-Commits auf $B in 30 Tagen. Sie werden künftig abgewiesen – vorher die Pushes auf PRs umstellen."
[ "$ANW" = 1 ] || { echo "→ Probelauf. Mit --anwenden setzen (Admin)."; exit 0; }
if [ -n "$ID" ]; then echo "$BODY" | gh api -X PUT "repos/$REPO/rulesets/$ID" --input - --jq '"✅ Ruleset aktualisiert: " + (.id|tostring)'
else echo "$BODY" | gh api -X POST "repos/$REPO/rulesets" --input - --jq '"✅ Ruleset angelegt: " + (.id|tostring)'; fi
