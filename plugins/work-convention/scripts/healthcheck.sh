#!/usr/bin/env bash
# healthcheck.sh — Zustand von Plugin, Rechner und App prüfen (v3.0). Aufruf im App-Ordner:
#   bash ~/.claude/plugins/cache/kornmueller-empire/work-convention/<version>/scripts/healthcheck.sh
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"; APP="$PWD"; OK=0; WARN=0; ERR=0
ok() { echo "  ✅ $1"; OK=$((OK + 1)); }; warn() { echo "  ⚠️  $1"; WARN=$((WARN + 1)); }; err() { echo "  ❌ $1"; ERR=$((ERR + 1)); }
ver_ge() { [ "$(printf '%s\n%s\n' "$2" "$1" | sort -t. -k1,1n -k2,2n -k3,3n | head -1)" = "$2" ]; }
MIN=2.1.328   # onFailure (2.1.295) und network.hosts (2.1.328) im Manifest; ältere Versionen nicht getestet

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
# Beschreibungsbudget (v4 P2, MIGRATE-030): Skills höchstens 300, Agents höchstens 250 Zeichen; abnahme und security-reviewer
# sind ausgenommen (ihre description bleibt unverändert). Jede Beschreibung steht in der Frontmatter auf einer Zeile.
BS=0; BA=0; ZU=""
for f in "$ROOT"/skills/*/SKILL.md "$ROOT"/agents/*.md; do
  [ -f "$f" ] || continue
  d=$(sed -n '2,/^---$/s/^description:[[:space:]]*//p' "$f" | head -1); d="${d#\"}"; d="${d%\"}"
  case "$f" in */skills/*) G=300; BS=$((BS + ${#d})) ;; *) G=250; BA=$((BA + ${#d})) ;; esac
  case "$(basename "$(dirname "$f")")/$(basename "$f" .md)" in */abnahme|*/security-reviewer|abnahme/SKILL) continue ;; esac
  [ "${#d}" -le "$G" ] || ZU="$ZU $(basename "$f" .md)(${#d}>$G)"
done
[ -z "$ZU" ] && ok "Beschreibungen im Budget (Skills $BS, Agents $BA Zeichen)" || warn "Beschreibung zu lang:$ZU – kürzen, Auslöse-Wörter behalten (Skills ≤ 300, Agents ≤ 250 Zeichen)"
RV=$(bash "$ROOT/scripts/routing-verifizieren.sh" --kurz 2>&1) && ok "Agent-Routing: $RV" || err "Agent-Routing: $RV"
VALID='SessionStart|SessionEnd|UserPromptSubmit|UserPromptExpansion|PreToolUse|PostToolUse|PostToolUseFailure|PostToolBatch|Notification|Stop|StopFailure|SubagentStart|SubagentStop|PreCompact|PostCompact|PermissionRequest|PermissionDenied|Setup|TeammateIdle|TaskCreated|TaskCompleted|Elicitation|ElicitationResult|ConfigChange|WorktreeCreate|WorktreeRemove|InstructionsLoaded|CwdChanged|FileChanged|PreSkillShellCommand|DirectoryAdded|MessageDisplay|PreModelSwitch|PostModelSwitch'
EV=$(jq -r '.hooks | keys[]' "$J" 2>/dev/null | grep -vE "^($VALID)$" | tr '\n' ' ')
[ -z "$EV" ] && ok "hooks.json nur gültige Events" || err "hooks.json mit ungültigem Event ($EV) – legt alle Plugin-Hooks lahm"
AU=$(jq -r '."kornmueller-empire".autoUpdate // false' "$HOME/.claude/plugins/known_marketplaces.json" 2>/dev/null)
[ "$AU" = true ] && ok "Auto-Update des Marketplace an" || warn "Auto-Update aus: /plugin → Marketplaces → kornmueller-empire → Enable auto-update"

echo "═══ Rechner ═══"
GHH=$(cat "${CLAUDE_PLUGIN_DATA:-$HOME/.claude/work-convention}/gh-im-hook" 2>/dev/null)
if [ -x "$HOME/.local/bin/gh" ]; then
  [ "$GHH" = "$HOME/.local/bin/gh" ] && ok "Hooks finden den gh-Wrapper" || warn "Hooks sehen gh unter '${GHH:-?}', nicht den Wrapper ~/.local/bin/gh – PATH in ~/.zshrc prüfen, App neu starten"
else warn "kein gh-Wrapper ~/.local/bin/gh – Sessions nutzen sonst das globale gh (Einrichten B6)"
fi
US="$HOME/.claude/settings.json"
# Globale Sollwerte (v4 P1, MIGRATE-028; PLUGIN-049: vereinbart ist opusplan, Sonnet bleibt ok): Standard opusplan/high, Subagenten Sonnet; HQs stellt /hq per set_session_model auf Opus.
# Bewusst NICHT gesetzt: die Erzwingen-Variante für Subagent-Modelle und die globale Aufwand-Variable (beide überstimmen die Opus-Prüfer).
case "$(jq -r '.model // empty' "$US" 2>/dev/null)" in
  opusplan) ok "Modell opusplan (vereinbart: Plan-Modus läuft auf Opus, alles andere auf Sonnet)" ;;
  sonnet*|claude-sonnet*) ok "Modell Sonnet (Standard ab v3.2.0)" ;;
  *) warn "Standardmodell nicht opusplan (vereinbart ist \"model\": \"opusplan\" in $US: Plan-Modus auf Opus, alles andere auf Sonnet; HQs laufen über /hq auf Opus)" ;; esac
[ "$(jq -r '.effortLevel // empty' "$US" 2>/dev/null)" = high ] && ok "Aufwand high" || warn "Aufwand nicht high (\"effortLevel\": \"high\" in $US)"
SM=$(jq -r '.env.CLAUDE_CODE_SUBAGENT_MODEL // empty' "$US" 2>/dev/null); SM="${SM:-$(printenv CLAUDE_CODE_SUBAGENT_MODEL)}"
case "$SM" in sonnet*|claude-sonnet*) ok "Subagent-Standardmodell Sonnet" ;; *) warn "Subagent-Standardmodell nicht Sonnet (Sollwert: \"env\": {\"CLAUDE_CODE_SUBAGENT_MODEL\": \"sonnet\"} in $US)" ;; esac
for k in CLAUDE_CODE_SUBAGENT_MODEL_FORCE CLAUDE_CODE_EFFORT_LEVEL; do
  [ -z "$(jq -r ".env.$k // empty" "$US" 2>/dev/null)$(printenv "$k")" ] && ok "$k nicht gesetzt (richtig)" \
    || warn "$k ist gesetzt – überstimmt die Opus-Prüfer (abnahme, security-reviewer, solver, deployer); entfernen (docs/MODEL_ROUTING.md)"
done
if [ -f "$APP/.claude/state/rolle" ]; then ok "Rolle dieser Session: $(tr '\n' ' ' < "$APP/.claude/state/rolle" | cut -c1-80)"; fi
# Compact-Deckel (v4, MIGRATE-027): wirksames Fenster je genutztem Modell (modelSettings vor Top-Level, sonst „auto“ = 400k)
# und jeder weitere modelSettings-Eintrag; das größte zählt
DK=$(jq -r '. as $s | [("claude-opus-5-5","claude-sonnet-5-5","claude-haiku-5-5") | ($s.modelSettings[.].autoCompactWindow // $s.autoCompactWindow // 400000)]
  + [($s.modelSettings // {}) | .[] | .autoCompactWindow // empty] | map(numbers) | max' "$US" 2>/dev/null)
[[ "$DK" =~ ^[0-9]+$ ]] && [ "$DK" -le 300000 ] && ok "Compact-Deckel ≤ 300k (größtes Fenster $DK)" \
  || warn "Compact-Deckel fehlt: größtes autoCompactWindow ${DK:-?} – in $US alle modelSettings.*.autoCompactWindow auf 300000 (docs/belege/MIGRATE-027-p0.md); laufende Sessions erst nach Neustart"
[ -n "${CLAUDE_PLUGIN_OPTION_OPERATOR:-$(jq -r '.pluginConfigs["work-convention@kornmueller-empire"].options.operator // empty' "$US" 2>/dev/null)}" ] || grep -qsE '^CURRENT_OPERATOR="?(justin|patrick|saskia)' "$APP/.env" \
  && ok "Operator gesetzt" || warn "Operator fehlt: claude plugin configure work-convention@kornmueller-empire"
# Tor-Kosten je Woche (v4 P5, MIGRATE-033): Summe aus ${USAGE_DATEN:-…}/tor-kosten.tsv, je Prüf-Lauf eine Zeile, durch Tab getrennt:
# ISO-Zeit, Lauf-ID, total_cost_usd, num_turns (beides steht in der Zusammenfassung des Laufs, `gh run view <Lauf-ID>`).
# Nur Anzeige, zählt weder als Warnung noch als Fehler. Wochen beginnen am Montag (UTC), gezeigt werden die letzten vier.
TK="${USAGE_DATEN:-${CLAUDE_PLUGIN_DATA:-$HOME/.claude/work-convention}}/tor-kosten.tsv"
TKW=$(awk -F'\t' -v heute="$(date -u +%Y-%m-%d)" '
  function tage(d,  y, m, e, yoe, doy, doe) {   # Tage seit 1970-01-01
    y = substr(d, 1, 4) + 0; m = substr(d, 6, 2) + 0; if (m <= 2) y--
    e = int(y / 400); yoe = y - e * 400; doy = int((153 * (m + (m > 2 ? -3 : 9)) + 2) / 5) + substr(d, 9, 2) - 1
    doe = yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy; return e * 146097 + doe - 719468
  }
  function datum(z,  e, doe, yoe, y, doy, mp, d, m) {
    z += 719468; e = int(z / 146097); doe = z - e * 146097
    yoe = int((doe - int(doe / 1460) + int(doe / 36524) - int(doe / 146096)) / 365); y = yoe + e * 400
    doy = doe - (365 * yoe + int(yoe / 4) - int(yoe / 100)); mp = int((5 * doy + 2) / 153)
    d = doy - int((153 * mp + 2) / 5) + 1; m = mp + (mp < 10 ? 3 : -9); return sprintf("%04d-%02d-%02d", y + (m <= 2), m, d)
  }
  BEGIN { h = tage(heute); mo = h - ((h + 3) % 7) }
  $1 ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/ && $3 ~ /^[0-9]+(\.[0-9]+)?$/ {
    z = tage($1); if (z > mo + 6) next
    w = (z >= mo) ? 0 : int((mo - z + 6) / 7); if (w > 3) next
    k[w] += $3; t[w] += $4; n[w]++
  }
  END { for (w = 0; w <= 3; w++) if (n[w]) printf "  ℹ️  Tor-Kosten Woche ab %s: %.2f USD, Läufe %d, Turns %d\n", datum(mo - 7 * w), k[w], n[w], t[w] }' "$TK" 2>/dev/null)
if [ -n "$TKW" ]; then echo "$TKW"
else echo "  ℹ️  Tor-Kosten: keine Daten in $TK (je Prüf-Lauf eine Zeile: ISO-Zeit, Lauf-ID, total_cost_usd, num_turns, durch Tab getrennt; die Werte stehen in der Zusammenfassung des Laufs)"; fi

# wc-gh-Einträge (Session-Tokens je Besitzer): nur Länge und Präfix prüfen, nie den Wert ausgeben (Vorfall 13.12.2026)
wcgh_konten() { security dump-keychain 2>/dev/null | awk '/^keychain:/{s="";a=""} /"svce"<blob>="wc-gh"/{s=1}
  /"acct"<blob>=/{x=$0; sub(/.*"acct"<blob>="/,"",x); sub(/"$/,"",x); a=x} s && a {print a; s=""; a=""}' | sort -u; }
if command -v security >/dev/null 2>&1; then
  while IFS= read -r A_; do
    [[ "$A_" =~ ^[A-Za-z0-9._/-]+$ ]] || continue
    T_=$(security find-generic-password -s wc-gh -a "$A_" -w 2>/dev/null)
    if [[ "$T_" =~ ^(github_pat_|ghp_)[A-Za-z0-9_]{20,}$ ]]; then ok "wc-gh/$A_: plausibles Token (${#T_} Zeichen)"
    else warn "wc-gh/$A_: kein gültiges Token (${#T_} Zeichen) – gh-je-owner.sh ignoriert es; neu ablegen und prüfen (docs/MERGE_TOR.md B5/5a)"; fi
  done < <(wcgh_konten); unset T_ A_
fi
# Admin-Reste: kein gh-Login, kein github.com-Eintrag im Schlüsselbund, keine weiteren Ablagen (nur Exit-Code/Leere, nie der Wert)
grep -qE '/\.local/bin/gh git-credential' <<<"$(git config --global --includes --get-regexp '^credential\..*helper$' 2>/dev/null)" \
  && warn "git-Helfer hängt am gh-Wrapper (~/.local/bin/gh) – eigene Datei ~/.local/bin/wc-git-credential nutzen (docs/MERGE_TOR.md B7)"
grep -qs 'github\.com' "$HOME/.git-credentials" && warn ".git-credentials im Home enthält github.com – Datei löschen (Einrichten B9)" || ok "keine .git-credentials für github.com im Home"
grep -qi manager <<<"$(git config --global --includes --get-regexp '^credential\..*helper$' 2>/dev/null)" && warn "Git Credential Manager als globaler Helfer – entfernen (Einrichten B7/B9)"
grep -qsiE '(^|[[:space:]])(default|machine[[:space:]]+([a-z0-9.-]*\.)?github\.com)([[:space:]]|$)' "$HOME/.netrc" && warn ".netrc im Home enthält github.com – Eintrag löschen (Einrichten B9)" || ok "keine .netrc für github.com im Home"
grep -qiE 'password=|gh[pousr]_[A-Za-z0-9]|github_pat_|store([[:space:]]|$)' <<<"$(git config --global --includes --get-regexp '^credential\..*helper$' 2>/dev/null)" \
  && warn "globaler git-Credential-Helfer mit Token im Befehl oder store (Klartext-Datei) – entfernen, nur den Wrapper (Einrichten B7)"
RC=$(grep -lsE '^[[:space:]]*(export[[:space:]]+)?(GH_TOKEN|GITHUB_TOKEN)=' "$HOME/.zshrc" "$HOME/.zshenv" "$HOME/.zprofile" "$HOME/.bashrc" "$HOME/.bash_profile" "$HOME/.profile" | tr '\n' ' ')
[ -z "$RC" ] && ok "kein GH_TOKEN/GITHUB_TOKEN in Shell-Startdateien" || warn "GH_TOKEN/GITHUB_TOKEN gesetzt in: $RC– entfernen, Token nur über den Wrapper (Einrichten B)"
ECHT=$(type -ap gh 2>/dev/null | grep -v "$HOME/.local/bin/gh" | head -1)
if [ -n "$ECHT" ] && env -u GH_TOKEN -u GITHUB_TOKEN "$ECHT" auth status >/dev/null 2>&1; then warn "gh ist noch angemeldet (Admin-Login) – gh auth logout für jedes Konto (Einrichten B)"; else ok "kein gh-Login (Admin-Token nicht auf dem Rechner)"; fi
if [ -x "$(git --exec-path 2>/dev/null)/git-credential-osxkeychain" ]; then
  [ -z "$(printf 'protocol=https\nhost=github.com\n\n' | git credential-osxkeychain get 2>/dev/null | head -c1)" ] && ok "kein github.com-Eintrag im Schlüsselbund" || warn "github.com-Zugang im Schlüsselbund (git credential-osxkeychain) – entfernen (Einrichten B)"
fi

echo "═══ App ($APP) ═══"
if G=$(git -C "$APP" rev-parse --path-format=absolute --git-common-dir 2>/dev/null); then
  for h in commit-msg pre-commit pre-push; do
    grep -qs "$ROOT/hooks/git-hook.sh" "$G/hooks/$h" && ok "git-Hook $h aktuell" || warn "git-Hook $h fehlt/alt – nächster Sessionstart zieht nach (braucht APP_PROJECT_PREFIX in .env)"
  done
else warn "kein git-Repo – git-Hooks übersprungen"; fi
R=$(git -C "$APP" remote get-url origin 2>/dev/null | sed -E 's#.*github.com[:/]##; s#\.git$##')
if [ -n "$R" ] && command -v gh >/dev/null; then
  N=$(GH_REPO="$R" gh api "repos/$R/rules/branches/main" --jq '[.[] | select(.type=="required_status_checks") | .parameters.required_status_checks[] | select(.context=="abnahme" and .integration_id==15368)] | length' 2>/dev/null)
  [[ "$N" =~ ^[0-9]+$ ]] && [ "$N" -ge 1 ] && ok "Merge-Tor: Ruleset verlangt abnahme von GitHub Actions" || warn "Merge-Tor in $R nicht hart (docs/MERGE_TOR.md, Abschnitt Übergang und Repos ohne Tor)"
  # Session-Token: Recht auf Administration oder Deployments öffnet das Tor. Commit-Status ist erlaubt (im Übergangsweg
  # nötig, im Tor-Repo wirkungslos: das Ruleset verlangt GitHub Actions). Nur lesende Proben; Deployments-Schreibrecht
  # lässt sich nicht lesend prüfen und steht deshalb als Warnung da (im Token-Dialog prüfen).
  SC=$(GH_REPO="$R" gh api -i user 2>/dev/null | tr -d '\r' | sed -n 's/^[Xx]-[Oo][Aa]uth-[Ss]copes: *//p')
  case ",$(printf '%s' "$SC" | tr -d ' ')," in
    *,repo,*|*,workflow,*|*,admin:*|*,delete_repo,*) warn "Session-Token hat Scopes '$SC' (Admin-Login) – fein granulares Token je Besitzer nehmen (docs/MERGE_TOR.md, Einrichten B)" ;;
    *) code() { GH_REPO="$R" gh api -i "$@" 2>/dev/null | head -1 | awk '{print $2}'; }
       T2=$(code "repos/$R/actions/permissions")
       F=""; [[ "$T2" =~ ^[0-9]{3}$ ]] || F=" Probe ohne Antwort (${T2:-?})"; [ "$T2" = 200 ] && F="$F Administration"
       [ -z "$F" ] && ok "Session-Token ohne Admin-Recht (Probe HTTP $T2)" || warn "Session-Token:$F – entziehen bzw. prüfen (docs/MERGE_TOR.md, Einrichten B)"
       warn "Deployments, Workflows, Actions (schreiben) lesend nicht prüfbar – im Token-Dialog prüfen: nie erteilt (Einrichten B4)" ;;
  esac
  FP=$(GH_REPO="$R" gh api "repos/$R/actions/permissions/fork-pr-contributor-approval" --jq .approval_policy 2>/dev/null)
  FC=""; [ -n "$FP" ] || FC=$(GH_REPO="$R" gh api -i "repos/$R/actions/permissions/fork-pr-contributor-approval" 2>/dev/null | head -1 | awk '{print $2}')
  case "$FP|$FC" in all_external_contributors\|*) ok "Fork-PRs: Freigabe für alle externen Beitragenden" ;;
    \|403) echo "  ℹ️  Fork-Freigabe mit Session-Token nicht prüfbar (HTTP 403, kein Administration-Recht) – im Browser prüfen (Settings → Actions → General)" ;;
    \|404) echo "  ℹ️  Fork-Freigabe nicht prüfbar (HTTP 404: GitHub verbirgt die Einstellung ohne Administration-Recht, oder das Repo ist für diesen Token nicht sichtbar) – im Browser prüfen (Settings → Actions → General)" ;;
    \|*) warn "Fork-Freigabe nicht lesbar (${FC:-keine Antwort}) – im Browser prüfen (Settings → Actions → General)" ;;
    *) warn "Fork-PRs: approval_policy '$FP' – auf all_external_contributors stellen" ;; esac
  grep -qsE '^/?\.claude/state/?$|^\.claude/?$' "$APP/.gitignore" && ok ".claude/state in .gitignore" || warn ".claude/state fehlt in .gitignore (Eskalationszähler, Migrations-Sperre nicht committen)"
fi

echo "═══ ✅ $OK / ⚠️  $WARN / ❌ $ERR ═══"
[ "$ERR" = 0 ]
