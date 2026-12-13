#!/usr/bin/env bash
# guards.sh bash|edit — PreToolUse-Wachen (v3.0). Blocken mit exit 2, schweigen sonst.
# hooks.json setzt onFailure "block": Absturz oder Timeout lässt nichts durch.
set -uo pipefail
MODUS="${1:-bash}"; IN=$(cat 2>/dev/null)
P="${CLAUDE_PROJECT_DIR:-$PWD}"; S="$P/.claude/state"
SL=""; { [ -L "$P/.claude" ] || [ -L "$S" ] || [ -L "$S/eskalation" ]; } && SL=1   # Zustand über Symlink: nie schreiben
block() { printf '🚫 BLOCKED: %s\n' "$*" >&2; exit 2; }
envwert() { [ -f "$P/.env" ] && sed -n "s/^$1=//p" "$P/.env" 2>/dev/null | head -1 | tr -d "\"'"; }
command -v jq >/dev/null 2>&1 || block "jq fehlt – die work-convention-Wachen können nicht prüfen (brew install jq)."
j() { jq -r "$1 // empty" <<<"$IN" 2>/dev/null; }
GEHEIM='sk-[A-Za-z0-9_-]{20,}|xoxb-[0-9]{10,}-[A-Za-z0-9]{20,}|xox[aprs]-[0-9A-Za-z-]{20,}|xapp-[0-9]-[A-Za-z0-9-]{20,}|gh[pousr]_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{50,}|AIza[0-9A-Za-z_-]{35}|AKIA[0-9A-Z]{16}|[rs]k_(live|test)_[A-Za-z0-9]{24,}|pk_[0-9]{6,}_[A-Z0-9]{30,}|glpat-[A-Za-z0-9_-]{20}'
geheim() { local m; m=$(grep -oE -m1 -e "$1" <<<"$2") || return 0
  [ -n "$m" ] && block "Geheimnis im $3 (${m:0:6}…). Geheimnisse gehören in die .env und werden per \$VAR gelesen."; }

if [ "$MODUS" = edit ]; then
  F=$(j .tool_input.file_path); [ -n "$F" ] || exit 0
  case "$F" in
    *.claude/state/eskalation/*) block "Eskalationszustand nicht von Hand schreiben – /escalate 2 bzw. /escalate reset." ;;
    *.claude/settings.local.json|*.claude/state/*|*.claude/app.json|*.claude/hooks/diag-*) ;;
    *.claude/settings.json)   # Plugin-Verdrahtung nur über `claude plugin …`
      for k in enabledPlugins extraKnownMarketplaces; do
        if [ "$(j .tool_name)" = Write ]; then
          alt=$(jq -c ".$k // null" "$F" 2>/dev/null || echo null)
          neu=$(j .tool_input.content | jq -c ".$k // null" 2>/dev/null || echo null)
          [ "${alt:-null}" = "${neu:-null}" ] || block "Write ändert '$k' in $F – über claude plugin install/enable pflegen."
        else
          grep -q "\"$k\"" <<<"$(j .tool_input.old_string)$(j .tool_input.new_string)" && block "Edit berührt '$k' in $F – über claude plugin install/enable pflegen."
        fi
      done ;;
    *.claude/hooks/*|*.claude/agents/*|*.claude/skills/*|*.claude/commands/*|*.claude/scripts/*)
      block "Plugin-Datei $F nicht in der App ändern – im Plugin-Repo work-convention-plugin per PR." ;;
  esac
  APP=$(envwert APP_NAME)
  if [ -n "$APP" ] && [[ "$F" =~ /apps/([^/]+)/ ]] && [ "${BASH_REMATCH[1]}" != "$APP" ]; then
    block "Cross-App-Edit: du arbeitest in $APP, die Datei gehört zu ${BASH_REMATCH[1]}. Geteiltes nach packages/."
  fi
  geheim "$GEHEIM" "$(j '.tool_input.new_string // .tool_input.content')" "Datei-Inhalt"
  exit 0
fi

CMD=$(j .tool_input.command); [ -n "$CMD" ] || exit 0
# 1. Eskalation: ab 4 Fehlern in Folge erst den Solver-Subagent
SID=$(j .session_id); case "$SID" in ''|*[!A-Za-z0-9_-]*) SID=ohne-id ;; esac   # Zähler je Session, nicht je Projekt
N=$(cat "$S/eskalation/$SID.zaehler" 2>/dev/null); case "$N" in ''|*[!0-9]*) N=0 ;; esac
# Solver-Flag trägt die Session-ID: Nur der Aktivierungsbefehl DIESER Session (/escalate 2, solver.md) legt
# eskalation/<sid>.solver an; ein Flag ohne Session-Bezug zählt nicht. Erfolg der Session löscht es (post-tool-state.sh).
# Nur ein einzeiliger Befehl zählt; danach laufen alle übrigen Wachen normal weiter (kein exit).
# Einzige erlaubte Expansion: genau ${CLAUDE_PROJECT_DIR} bzw. $CLAUDE_PROJECT_DIR ohne folgendes Namenszeichen.
# Danach darf nichts mehr expandieren: kein Steuerzeichen, kein $ { } \ ` und keine Tilde/Pfadnamen-Expansion ~ * ? [
R_=$(printf '%s' "$CMD" | sed -E 's/\$\{CLAUDE_PROJECT_DIR\}/P/g; s/\$CLAUDE_PROJECT_DIR([^A-Za-z0-9_]|$)/P\1/g')
VERB='[]$`{}\~*?[]'
if [[ "$CMD" != *[[:cntrl:]]* ]] && ! [[ "$R_" =~ $VERB ]] && grep -qE '^[[:space:]]*touch[[:space:]]+[^;&|<>`()]*/\.claude/state/solver-activated\.flag"?[[:space:]]*$' <<<"$CMD"; then
  [ -z "$SL" ] && mkdir -p "$S/eskalation" && [ ! -L "$S/eskalation/$SID.solver" ] && echo "$SID" > "$S/eskalation/$SID.solver"
fi
[ "$N" -ge 4 ] && { [ ! -f "$S/eskalation/$SID.solver" ] || [ -L "$S/eskalation/$SID.solver" ] || [ -n "$SL" ]; } \
  && block "$N Fehler in Folge – erst den Solver aktivieren: /escalate 2 (Reset nur bewusst: /escalate reset)."
# 2. Geheimnisse im Befehl (dazu Schlüsseldateien, Twilio-SID, Stripe pk_; gitleaks als zweite Stufe)
geheim "$GEHEIM|pk_(live|test)_[A-Za-z0-9]{24,}|-----BEGIN ([A-Z]+ )?PRIVATE KEY-----|AC[a-f0-9]{32}" "$CMD" "Bash-Befehl"
# gitleaks (~0,1 s) nur bei Kandidaten: Lauf ab 16 Zeichen mit Ziffer und Buchstabe oder ein Schlüsselwort
KAND=""; awk '/[0-9]/ && /[A-Za-z]/ {f=1} END {exit !f}' <<<"$(grep -oE '[A-Za-z0-9+/=_.-]{16,}' <<<"$CMD")" && KAND=1
grep -qiE 'key|token|secret|passw|pwd|auth|bearer|credential|private' <<<"$CMD" && KAND=1
if [ -n "$KAND" ] && command -v gitleaks >/dev/null 2>&1 \
   && ! printf '%s' "$CMD" | gitleaks stdin --no-banner --redact --log-level error >/dev/null 2>&1; then
  block "gitleaks erkennt ein Geheimnis im Bash-Befehl – per \$VAR aus der .env lesen."
fi
# 3. Destruktiv mit Prod-Bezug (Wort prod/production/live oder eine Kennung aus prod_kennungen/WORK_CONVENTION_PROD_IDS)
PROD=0; grep -qiE '\b(prod|production|live)\b' <<<"$CMD" && PROD=1
for id in $(printf '%s,%s' "${CLAUDE_PLUGIN_OPTION_PROD_KENNUNGEN:-}" "$(envwert WORK_CONVENTION_PROD_IDS)" | tr ',' ' '); do
  case "$CMD" in *"$id"*) PROD=1 ;; esac
done
[ "$PROD" = 1 ] && grep -qiE 'DROP[[:space:]]+(TABLE|DATABASE)|TRUNCATE[[:space:]]+TABLE|DELETE[[:space:]]+FROM|rm[[:space:]]+-rf|sudo[[:space:]]+rm|mkfs\.|dd[[:space:]]+if=|shutdown|reboot' <<<"$CMD" \
  && block "Destruktiver Befehl mit Prod-Bezug. Backup prüfen, in DECISIONS.md festhalten, außerhalb von Claude Code ausführen."
# 4. Migrations-Slot zwischen den Operatoren (läuft 30 Min. nach dem letzten Migrationsbefehl ab)
if grep -qE 'supabase\s+(db|migration)|prisma\s+migrate|drizzle.*migrate' <<<"$CMD"; then
  OP=$(envwert CURRENT_OPERATOR); OP="${OP:-${CLAUDE_PLUGIN_OPTION_OPERATOR:-unknown}}"; L="$S/migration.lock"
  [ -n "$SL" ] && block ".claude, .claude/state oder .claude/state/eskalation ist ein Symlink – Migrations-Slot nicht nutzbar, Ordner prüfen."
  [ -L "$L" ] && block "migration.lock ist ein Symlink – entfernen: rm $L"
  [ "$(find "$L" -mmin +30 -print 2>/dev/null)" = "$L" ] && rm -f "$L"
  H=$(head -c 40 "$L" 2>/dev/null | LC_ALL=C tr -cd '[:alnum:]_.-'); [ -n "$H" ] && [ "$H" != "$OP" ] && block "Migrations-Slot belegt von $H. Nur wenn er sicher nicht migriert: rm $L"
  mkdir -p "$S" && T_=$(mktemp "$S/.migration.XXXXXX") && echo "$OP" > "$T_" && mv -f "$T_" "$L"
fi
# 5. Merge-Wache aus v2.10.4 als Übergangsmodul (hooks/uebergang/, fällt weg, sobald alle Repos ein Tor haben).
#    Gleicher Vorfilter wie v2.10.4: Text ohne Zitate/Maskierung, jedes „merge“ und jedes gh.
NACKT=$(printf '%s' "$CMD" | tr -d "\"'\\\\")
grep -qiE 'merge|(^|[^[:alnum:]_.-])gh([^[:alnum:]_.-]|$)' <<<"$NACKT" && { printf '%s' "$IN" | bash "$(dirname "${BASH_SOURCE[0]}")/uebergang/merge-wache.sh"; exit $?; }
exit 0
