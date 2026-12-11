#!/usr/bin/env bash
# healthcheck.sh — Zustand von Plugin, Rechner und App prüfen (v3.0). Aufruf im App-Ordner:
#   bash ~/.claude/plugins/cache/kornmueller-empire/work-convention/<version>/scripts/healthcheck.sh
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"; APP="$PWD"; OK=0; WARN=0; ERR=0
ok() { echo "  ✅ $1"; OK=$((OK + 1)); }; warn() { echo "  ⚠️  $1"; WARN=$((WARN + 1)); }; err() { echo "  ❌ $1"; ERR=$((ERR + 1)); }
ver_ge() { [ "$(printf '%s\n%s\n' "$2" "$1" | sort -t. -k1,1n -k2,2n -k3,3n | head -1)" = "$2" ]; }
MIN=2.1.295   # onFailure an Hook-Handlern (hooks.json); ältere Versionen nicht getestet

echo "═══ Werkzeuge ═══"
for t in git jq gh; do command -v "$t" >/dev/null && ok "$t" || err "$t fehlt (Wachen bzw. Merge-Tor brauchen es)"; done
command -v gitleaks >/dev/null && ok gitleaks || warn "gitleaks fehlt – Secret-Scan im pre-commit entfällt (brew install gitleaks)"
CV=$(claude --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)
if [ -z "$CV" ]; then warn "claude nicht im PATH – Version ungeprüft (mindestens $MIN)"
elif ver_ge "$CV" "$MIN"; then ok "Claude Code $CV (≥ $MIN)"
else err "Claude Code $CV ist älter als $MIN – onFailure in hooks.json unbekannt: claude update"; fi

echo "═══ Plugin ($ROOT) ═══"
J="$ROOT/hooks/hooks.json"
if jq -e . "$J" >/dev/null 2>&1; then
  FEHLT=$(jq -r '.. | .command? // empty' "$J" | grep -oE 'hooks/[A-Za-z0-9_.-]+\.sh' | sort -u | while read -r s; do [ -f "$ROOT/$s" ] || echo "$s"; done)
  [ -z "$FEHLT" ] && ok "hooks.json gültig, alle Skripte da" || err "in hooks.json verdrahtet, aber fehlt: $FEHLT"
else err "hooks.json fehlt oder ist kein JSON – legt alle Plugin-Hooks lahm"; fi
NP=$(grep -L '^model:' "$ROOT"/agents/*.md | wc -l | tr -d ' ')
[ "$NP" = 0 ] && ok "alle Agents mit Modell-Pin" || err "$NP Agent(s) ohne model:"
AU=$(jq -r '."kornmueller-empire".autoUpdate // false' "$HOME/.claude/plugins/known_marketplaces.json" 2>/dev/null)
[ "$AU" = true ] && ok "Auto-Update des Marketplace an" || warn "Auto-Update aus: /plugin → Marketplaces → kornmueller-empire → Enable auto-update"

echo "═══ Rechner ═══"
GHH=$(cat "${CLAUDE_PLUGIN_DATA:-$HOME/.claude/work-convention}/gh-im-hook" 2>/dev/null)
if [ -x "$HOME/.local/bin/gh" ]; then
  [ "$GHH" = "$HOME/.local/bin/gh" ] && ok "Hooks finden den gh-Wrapper" || warn "Hooks sehen gh unter '${GHH:-?}', nicht den Wrapper ~/.local/bin/gh – PATH in ~/.zshrc prüfen, App neu starten"
fi
US="$HOME/.claude/settings.json"
case "$(jq -r '.model // empty' "$US" 2>/dev/null)" in opus*|claude-opus*) ok "Modell Opus" ;; *) warn "Modell nicht Opus (vereinbart: \"model\": \"opus\" in $US)" ;; esac
[ "$(jq -r '.effortLevel // empty' "$US" 2>/dev/null)" = high ] && ok "Aufwand high" || warn "Aufwand nicht high (\"effortLevel\": \"high\" in $US)"
[ -n "${CLAUDE_PLUGIN_OPTION_OPERATOR:-$(jq -r '.pluginConfigs["work-convention@kornmueller-empire"].options.operator // empty' "$US" 2>/dev/null)}" ] || grep -qsE '^CURRENT_OPERATOR="?(justin|patrick)' "$APP/.env" \
  && ok "Operator gesetzt" || warn "Operator fehlt: claude plugin configure work-convention@kornmueller-empire"

echo "═══ App ($APP) ═══"
if G=$(git -C "$APP" rev-parse --path-format=absolute --git-common-dir 2>/dev/null); then
  for h in commit-msg pre-commit pre-push; do
    grep -qs "$ROOT/hooks/git-hook.sh" "$G/hooks/$h" && ok "git-Hook $h aktuell" || warn "git-Hook $h fehlt/alt – nächster Sessionstart zieht nach (braucht APP_PROJECT_PREFIX in .env)"
  done
else warn "kein git-Repo – git-Hooks übersprungen"; fi
R=$(git -C "$APP" remote get-url origin 2>/dev/null | sed -E 's#.*github.com[:/]##; s#\.git$##')
if [ -n "$R" ] && command -v gh >/dev/null; then
  N=$(gh api "repos/$R/rules/branches/main" --jq '[.[] | select(.type=="required_status_checks") | .parameters.required_status_checks[] | select(.context=="abnahme" and .integration_id==15368)] | length' 2>/dev/null)
  [ "${N:-0}" -ge 1 ] && ok "Merge-Tor: Ruleset verlangt abnahme von GitHub Actions" || warn "Merge-Tor in $R nicht hart (docs/MERGE_TOR.md, Abschnitt Für andere Repos)"
  # Session-Token: darf es den Status setzen oder das Repo verwalten, kann eine Session das Tor umgehen.
  SC=$(gh api -i user 2>/dev/null | tr -d '\r' | sed -n 's/^[Xx]-[Oo][Aa]uth-[Ss]copes: *//p')
  case ",$(printf '%s' "$SC" | tr -d ' ')," in
    *,repo,*|*,repo:status,*|*,workflow,*|*,admin:*|*,delete_repo,*) warn "Session-Token hat Scopes '$SC' – damit kann eine Session Status setzen bzw. Regeln ändern. Fein granulares Token nehmen (docs/MERGE_TOR.md, Einrichten 1)" ;;
    *) # Proben ohne Wirkung: Fehlt das Recht, antwortet GitHub 403; mit Recht scheitern sie an Daten (422/404).
       code() { gh api -i "$@" 2>/dev/null | head -1 | awk '{print $2}'; }
       T1=$(code -X POST "repos/$R/statuses/0000000000000000000000000000000000000000" -f state=failure -f context=healthcheck)
       T2=$(code "repos/$R/actions/permissions")
       T3=$(code -X POST "repos/$R/deployments" -f ref=wc-healthcheck-gibt-es-nicht -F auto_merge=false)
       T4=$(code -X POST "repos/$R/actions/runs/1/rerun")
       F=""; [ "$T1" = 422 ] && F="$F Commit-Status"; [ "$T2" = 200 ] && F="$F Administration"
       [ "$T3" = 409 ] || [ "$T3" = 422 ] && F="$F Deployments"; [ "$T4" = 404 ] && F="$F Actions"
       [ -z "$F" ] && ok "Session-Token ohne Status-, Admin-, Deployment- und Actions-Recht (Proben HTTP ${T1:-?}/${T2:-?}/${T3:-?}/${T4:-?})" \
         || warn "Session-Token hat Rechte:$F – entziehen (docs/MERGE_TOR.md, Einrichten 1). Workflows-Recht ist ohne Wirkung nicht prüfbar: im Token-Dialog nachsehen" ;;
  esac
  grep -qsE '^/?\.claude/state/?$|^\.claude/?$' "$APP/.gitignore" && ok ".claude/state in .gitignore" || warn ".claude/state fehlt in .gitignore (Eskalationszähler, Migrations-Sperre nicht committen)"
fi

echo "═══ ✅ $OK / ⚠️  $WARN / ❌ $ERR ═══"
[ "$ERR" = 0 ]
