#!/usr/bin/env bash
# =============================================================================
# github-merge-tor.sh — Merge-Tor auf GitHub erzwingen (v2.2)
#
# Legt auf dem Standard-Branch eines Repos ein Ruleset "Merge-Tor" an:
#   - Änderungen nur per Pull Request
#   - Pflicht-Prüfung "abnahme" (Commit-Status, gesetzt vom Skill /abnahme)
# Damit lässt sich auch über die GitHub-Weboberfläche nichts ohne bestandene
# Abnahme mergen.
#
# Aufruf:
#   github-merge-tor.sh <owner/repo>                 # nur anzeigen (Standard)
#   github-merge-tor.sh <owner/repo> --anwenden      # wirklich anlegen
#   … --bots-durchlassen                             # GitHub Actions darf direkt pushen
#
# ACHTUNG: Repos, in die Bots oder Pipelines direkt auf main pushen (z. B. apps),
# brechen sonst. Vorher prüfen: Direkt-Commits ohne "(#PR)" auf main.
# =============================================================================
set -euo pipefail

REPO="${1:?Aufruf: github-merge-tor.sh <owner/repo> [--anwenden] [--bots-durchlassen]}"
shift
ANWENDEN=0; BOTS=0
for a in "$@"; do
  case "$a" in
    --anwenden) ANWENDEN=1 ;;
    --bots-durchlassen) BOTS=1 ;;
  esac
done

BRANCH=$(gh api "repos/$REPO" --jq .default_branch)
# v2.7.4: --paginate – ohne zählte das Skript nur die letzten 100 Commits
# (apps: 33 statt 197 Direkt-Commits in 30 Tagen).
DIREKT=$(gh api --paginate "repos/$REPO/commits?sha=$BRANCH&since=$(date -u -v-30d +%Y-%m-%dT00:00:00Z 2>/dev/null || date -u -d '30 days ago' +%Y-%m-%dT00:00:00Z)&per_page=100" \
  --jq '.[] | select((.commit.message|split("\n")[0]|test("\\(#[0-9]+\\)$"))|not) | .sha' | wc -l | tr -d ' ')   # wc statt grep -c: 0 Treffer ist kein Fehler (set -e)
VORHANDEN=$(gh api "repos/$REPO/rulesets" --jq '[.[] | select(.name=="Merge-Tor")] | length')

BYPASS='[]'
# 15368 = GitHub-Actions-App
[ "$BOTS" -eq 1 ] && BYPASS='[{"actor_id":15368,"actor_type":"Integration","bypass_mode":"always"}]'

BODY=$(jq -n --arg b "refs/heads/$BRANCH" --argjson bypass "$BYPASS" '{
  name: "Merge-Tor",
  target: "branch",
  enforcement: "active",
  bypass_actors: $bypass,
  conditions: { ref_name: { include: [$b], exclude: [] } },
  rules: [
    { type: "pull_request", parameters: {
        required_approving_review_count: 0, dismiss_stale_reviews_on_push: false,
        require_code_owner_review: false, require_last_push_approval: false,
        required_review_thread_resolution: false } },
    { type: "required_status_checks", parameters: {
        strict_required_status_checks_policy: false,
        required_status_checks: [ { context: "abnahme" } ] } }
  ] }')

echo "Repo:              $REPO (Branch $BRANCH)"
echo "Direkt-Commits 30d: $DIREKT (ohne PR auf $BRANCH)"
echo "Ruleset vorhanden: $([ "$VORHANDEN" -gt 0 ] && echo ja || echo nein)"
echo "Bots durchlassen:  $([ "$BOTS" -eq 1 ] && echo ja || echo nein)"

if [ "$VORHANDEN" -gt 0 ]; then echo "→ nichts zu tun"; exit 0; fi
if [ "$DIREKT" -gt 0 ] && [ "$BOTS" -eq 0 ]; then
  echo "⚠️  Es gibt Direkt-Commits auf $BRANCH. Ohne --bots-durchlassen (oder Umbau der Pushes) würden sie künftig abgewiesen."
fi
if [ "$ANWENDEN" -eq 0 ]; then
  echo "→ Probelauf. Mit --anwenden wird das Ruleset angelegt."
  exit 0
fi
echo "$BODY" | gh api -X POST "repos/$REPO/rulesets" --input - --jq '"✅ Ruleset angelegt: id " + (.id|tostring)'
