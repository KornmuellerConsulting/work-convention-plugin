#!/usr/bin/env bash
# github-merge-tor.sh <owner/repo> [--anwenden] — Ruleset "Merge-Tor" auf dem Standard-Branch (v3.0)
#   Änderungen nur per PR; Pflicht-Check "abnahme" NUR von GitHub Actions (integration_id 15368).
#   Ohne --anwenden: nur anzeigen. Braucht Admin-Rechte – führt der Mensch aus, nie eine Session.
#   Danach im Repo: .github/workflows/abnahme.yml + .github/abnahme/ (docs/MERGE_TOR.md).
set -euo pipefail
REPO="${1:?Aufruf: github-merge-tor.sh <owner/repo> [--anwenden]}"; ANW="${2:-}"
B=$(gh api "repos/$REPO" --jq .default_branch)
ID=$(gh api "repos/$REPO/rulesets" --jq '[.[] | select(.name=="Merge-Tor")][0].id // empty')
BODY=$(jq -n --arg b "refs/heads/$B" '{name: "Merge-Tor", target: "branch", enforcement: "active", bypass_actors: [],
  conditions: {ref_name: {include: [$b], exclude: []}},
  rules: [
    {type: "pull_request", parameters: {required_approving_review_count: 0, dismiss_stale_reviews_on_push: false,
      require_code_owner_review: false, require_last_push_approval: false, required_review_thread_resolution: false}},
    {type: "required_status_checks", parameters: {strict_required_status_checks_policy: false,
      required_status_checks: [{context: "abnahme", integration_id: 15368}]}},
    {type: "non_fast_forward"}, {type: "deletion"}
  ]}')
# Vorhandenes Ruleset: alle Regeln behalten, nur den Pflicht-Check auf GitHub Actions festlegen und
# Force-Push/Löschen dazu sperren – nie schwächer als vorher.
if [ -n "$ID" ]; then
  BODY=$(gh api "repos/$REPO/rulesets/$ID" | jq '{name, target, enforcement, bypass_actors, conditions,
    rules: ([.rules[] | if .type == "required_status_checks" then .parameters.required_status_checks =
      ([.parameters.required_status_checks[] | select(.context != "abnahme")] + [{context: "abnahme", integration_id: 15368}]) else . end]
      + [{type: "non_fast_forward"}, {type: "deletion"}] | unique_by(.type))}')
fi
echo "Repo $REPO, Branch $B, Ruleset: $([ -n "$ID" ] && echo "vorhanden (id $ID), wird ersetzt" || echo neu)"
echo "$BODY" | jq -c '.rules[] | {type, checks: .parameters.required_status_checks?}'
[ "$ANW" = --anwenden ] || { echo "→ Probelauf. Mit --anwenden setzen (Admin)."; exit 0; }
if [ -n "$ID" ]; then echo "$BODY" | gh api -X PUT "repos/$REPO/rulesets/$ID" --input - --jq '"✅ Ruleset aktualisiert: " + (.id|tostring)'
else echo "$BODY" | gh api -X POST "repos/$REPO/rulesets" --input - --jq '"✅ Ruleset angelegt: " + (.id|tostring)'; fi
