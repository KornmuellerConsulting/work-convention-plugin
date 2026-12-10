#!/usr/bin/env bash
# =============================================================================
# pre-bash-guards.sh — PreToolUse:Bash (v2.0: konsolidierter Dispatcher)
#
# Ersetzt fünf Einzel-Hooks (ein Prozess-Spawn statt fünf pro Bash-Call):
#   1. Eskalations-Hard-Block (Fail #4 ohne Solver)
#   2. Secret-Patterns im Command-Body
#   3. Destruktive Befehle mit Prod-Bezug
#   4. Migrations-Slot-Lock zwischen Operatoren
#   5. HEAD-Drift-Warnung (warnt nur, blockt nie)
#   v2.2: 4b. Merge-Tor (gh pr merge nur mit bestandener Abnahme)
#
# Blocks geben exit 2 zurück (Claude-Code-Convention: nur 2 blockt).
# v2.0 fixt damit einen Alt-Bug: der Eskalations-Block gab exit 1 zurück
# und hat deshalb nie wirklich geblockt, nur gewarnt.
# =============================================================================
set -uo pipefail

PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
STATE_DIR="$PROJECT_DIR/.claude/state"

INPUT=$(cat 2>/dev/null || echo '{}')
CMD=$(echo "$INPUT" | jq -r '.tool_input.command // empty' 2>/dev/null)
[ -z "$CMD" ] && exit 0

# --- 1. Eskalations-Hard-Block ----------------------------------------------
COUNTER_FILE="$STATE_DIR/escalation-counter.state"
SOLVER_FLAG="$STATE_DIR/solver-activated.flag"
if [ -f "$COUNTER_FILE" ]; then
  COUNT=$(cat "$COUNTER_FILE" 2>/dev/null || echo 0)
  case "$COUNT" in (*[!0-9]*|"") COUNT=0 ;; esac
  if [ "$COUNT" -ge 4 ] && [ ! -f "$SOLVER_FLAG" ]; then
    cat <<MSG >&2
🚫 HARD-BLOCK: $COUNT aufeinanderfolgende Fails.

Solver-Subagent muss aktiviert werden bevor weitergearbeitet wird.
Aktivierung: "Aktiviere Solver-Subagent für [Problem-Beschreibung]"
Reset (nur wenn bewusst): /escalate reset
MSG
    exit 2
  fi
fi

# --- 2. Secret-Patterns ------------------------------------------------------
SECRET_PATTERNS=(
  'sk-[a-zA-Z0-9_-]{20,}'
  'xoxb-[0-9]{10,}-[a-zA-Z0-9]{20,}'
  'ghp_[a-zA-Z0-9]{36}'
  'AIza[0-9A-Za-z_-]{35}'
  'AKIA[0-9A-Z]{16}'
  'pk_(live|test)_[a-zA-Z0-9]{24,}'
  'rk_(live|test)_[a-zA-Z0-9]{24,}'
  'sk_(live|test)_[a-zA-Z0-9]{24,}'
  # v2.2: neuere Token-Formate
  'github_pat_[A-Za-z0-9_]{50,}'
  'gh[ousr]_[A-Za-z0-9]{36}'
  'xox[aprs]-[0-9A-Za-z-]{20,}'
  'xapp-[0-9]-[A-Za-z0-9-]{20,}'
  'pk_[0-9]{6,}_[A-Z0-9]{30,}'
  '-----BEGIN ([A-Z]+ )?PRIVATE KEY-----'
  'glpat-[A-Za-z0-9_-]{20}'
  'AC[a-f0-9]{32}'
)
for pattern in "${SECRET_PATTERNS[@]}"; do
  if echo "$CMD" | grep -qE -e "$pattern"; then
    cat <<MSG >&2
🚫 BLOCKED: Bash-Command enthält Secret-Pattern.

Pattern erkannt: $pattern
Command-Snippet: $(echo "$CMD" | head -c 200)...

Lösung: Secrets via Env-Var (\$VAR_NAME) aus .env — niemals inline.
MSG
    exit 2
  fi
done
# v2.2: gitleaks (hunderte Muster) als zweite Stufe, falls installiert.
# Nur bei Befehlen ab 20 Zeichen — kurze Befehle koennen kein Token tragen.
if [ "${#CMD}" -ge 20 ] && command -v gitleaks >/dev/null 2>&1; then
  if ! printf '%s' "$CMD" | gitleaks stdin --no-banner --redact --log-level error >/dev/null 2>&1; then
    cat <<MSG >&2
🚫 BLOCKED: gitleaks erkennt ein Geheimnis im Bash-Command.

Lösung: Secrets via Env-Var (\$VAR_NAME) aus .env — niemals inline.
MSG
    exit 2
  fi
fi

# --- 3. Destruktiv + Prod ----------------------------------------------------
# v2.2: Prod-Bezug auch über echte Kennungen (z. B. Supabase-Projekt-Ref,
# Prod-Host). Quelle: Plugin-Einstellung prod_kennungen (userConfig,
# CLAUDE_PLUGIN_OPTION_PROD_KENNUNGEN) und/oder WORK_CONVENTION_PROD_IDS in
# der App-.env; kommagetrennt.
PROD_IDS="${CLAUDE_PLUGIN_OPTION_PROD_KENNUNGEN:-}"
if [ -f "$PROJECT_DIR/.env" ]; then
  ENV_IDS=$(grep -E '^WORK_CONVENTION_PROD_IDS=' "$PROJECT_DIR/.env" 2>/dev/null | tail -1 | cut -d= -f2- | tr -d '"'"'"'')
  PROD_IDS="${PROD_IDS:+$PROD_IDS,}${ENV_IDS}"
fi
PROD_HIT=0
# Ohne Arrays (bash 3.2 + set -u bricht bei leerem Array ab).
_rest="$PROD_IDS"
while [ -n "$_rest" ]; do
  _id="${_rest%%,*}"
  case "$_rest" in *,*) _rest="${_rest#*,}" ;; *) _rest="" ;; esac
  _id="$(printf '%s' "$_id" | tr -d '[:space:]')"
  if [ -n "$_id" ]; then
    case "$CMD" in *"$_id"*) PROD_HIT=1 ;; esac
  fi
done
if [ "$PROD_HIT" = 1 ] || echo "$CMD" | grep -qiE '\b(prod|production|live)\b'; then
  DESTRUCTIVE_PATTERNS=(
    'DROP[[:space:]]+TABLE'
    'DROP[[:space:]]+DATABASE'
    'TRUNCATE[[:space:]]+TABLE'
    'DELETE[[:space:]]+FROM'
    'rm[[:space:]]+-rf'
    'sudo[[:space:]]+rm'
    'mkfs\.'
    'dd[[:space:]]+if='
    'shutdown'
    'reboot'
  )
  for pattern in "${DESTRUCTIVE_PATTERNS[@]}"; do
    if echo "$CMD" | grep -qiE "$pattern"; then
      cat <<MSG >&2
🚫 BLOCKED: Destruktiver Befehl mit Prod-Bezug.

Pattern: $pattern
Command: $(echo "$CMD" | head -c 200)

Hard-Block. Wenn du wirklich willst:
  1. Backup verifizieren
  2. Confirmation in DECISIONS.md dokumentieren
  3. Manuell außerhalb von Claude Code ausführen
MSG
      exit 2
    fi
  done
fi

# --- 4. Migrations-Slot ------------------------------------------------------
if echo "$CMD" | grep -qE 'supabase\s+(db|migration)|prisma\s+migrate|drizzle.*migrate'; then
  # CURRENT_OPERATOR gezielt extrahieren statt sourcen — ein bash -n-Gate
  # sperrte den Operator bei teilinvalider .env von seinem EIGENEN Lock aus
  # (Fallback "unknown") und vergiftete den Slot für den anderen.
  OPERATOR=""
  if [ -f "$PROJECT_DIR/.env" ]; then
    OPERATOR=$(sed -n 's/^CURRENT_OPERATOR=//p' "$PROJECT_DIR/.env" 2>/dev/null | head -1 | tr -d '"'"'")
  fi
  # v2.2: Fallback auf die Plugin-Einstellung "Wer bist du?" (userConfig)
  OPERATOR="${OPERATOR:-${CLAUDE_PLUGIN_OPTION_OPERATOR:-unknown}}"
  LOCK_FILE="$STATE_DIR/migration.lock"
  if [ -f "$LOCK_FILE" ]; then
    HOLDER=$(cat "$LOCK_FILE" 2>/dev/null)
    if [ "$HOLDER" != "$OPERATOR" ]; then
      cat <<MSG >&2
🚫 BLOCKED: Migration-Slot belegt von "$HOLDER".

Wenn der andere Operator wirklich nicht migriert: rm $LOCK_FILE
Sonst: warten bis Slot frei.
MSG
      exit 2
    fi
  fi
  mkdir -p "$STATE_DIR"
  echo "$OPERATOR" > "$LOCK_FILE"
  # TTL-Subshell mit geschlossenen FDs — ein geerbtes stdout würde CI-Steps
  # und Hook-Aufrufer bis zum Ablauf der 30 Minuten am Leben halten.
  ( sleep 1800 && rm -f "$LOCK_FILE" 2>/dev/null ) >/dev/null 2>&1 &
fi

# --- 4b. Merge-Tor (v2.2) ----------------------------------------------------
# `gh pr merge` nur, wenn für den aktuellen Head-Commit des PRs eine bestandene
# Abnahme (Skill /abnahme) vorliegt: <git-common-dir>/abnahme/<sha>.json mit
# "ergebnis": "BESTANDEN". Verlangt die Abnahme eine Freigabe (Außenwirkung),
# muss zusätzlich <sha>.freigabe existieren. Neuer Push = neuer SHA = neue Abnahme.
# Abschalten pro Repo (Ausnahmefall): WORK_CONVENTION_MERGE_TOR=off in der .env.
if echo "$CMD" | grep -qE '(^|[;&|[:space:]])gh[[:space:]]+pr[[:space:]]+merge([[:space:]]|$)'; then
  TOR="${WORK_CONVENTION_MERGE_TOR:-}"
  if [ -z "$TOR" ] && [ -f "$PROJECT_DIR/.env" ]; then
    TOR=$(sed -n 's/^WORK_CONVENTION_MERGE_TOR=//p' "$PROJECT_DIR/.env" 2>/dev/null | head -1 | tr -d '"'"'")
  fi
  if [ "$TOR" != "off" ]; then
    # PR-Nummer: erstes rein numerisches Argument nach "merge" (sonst aktueller Branch).
    PR_NR=$(echo "$CMD" | sed -E 's/.*gh[[:space:]]+pr[[:space:]]+merge//' | tr ' ' '\n' | grep -E '^#?[0-9]+$' | head -1 | tr -d '#')
    _T=""; command -v timeout >/dev/null 2>&1 && _T="timeout 20"
    SHA=$(cd "$PROJECT_DIR" 2>/dev/null && $_T gh pr view ${PR_NR:+"$PR_NR"} --json headRefOid -q .headRefOid 2>/dev/null)
    COMMON=$(git -C "$PROJECT_DIR" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
    URTEIL="$COMMON/abnahme/$SHA.json"
    GRUND=""
    if [ -z "$SHA" ]; then
      GRUND="Head-Commit des PRs nicht ermittelbar (gh pr view)."
    elif [ ! -f "$URTEIL" ]; then
      GRUND="Keine Abnahme für Commit ${SHA:0:10}."
    elif ! jq -e '.ergebnis == "BESTANDEN"' "$URTEIL" >/dev/null 2>&1; then
      GRUND="Abnahme für Commit ${SHA:0:10} ist NICHT bestanden."
    elif jq -e '.freigabe_noetig == true' "$URTEIL" >/dev/null 2>&1 && [ ! -f "$COMMON/abnahme/$SHA.freigabe" ]; then
      GRUND="Außenwirkung: Abnahme bestanden, aber die Freigabe des Menschen fehlt."
    fi
    if [ -n "$GRUND" ]; then
      cat <<MSG >&2
🚫 BLOCKED: Merge-Tor. $GRUND

Erst /abnahme ${PR_NR:-<pr>} ausführen (prüft Akzeptanzkriterien, Tests, Beleg, Sicherheit).
Das Urteil gilt nur für genau den aktuellen Commit des PRs.
MSG
      exit 2
    fi
  fi
fi

# --- 5. HEAD-Drift (warnt nur) ----------------------------------------------
HEAD_STATE="$STATE_DIR/last-head.txt"
if [ -f "$HEAD_STATE" ]; then
  LAST=$(cat "$HEAD_STATE" 2>/dev/null)
  NOW=$(git -C "$PROJECT_DIR" rev-parse HEAD 2>/dev/null || echo "")
  if [ -n "$LAST" ] && [ -n "$NOW" ] && [ "$LAST" != "$NOW" ]; then
    cat <<MSG >&2
⚠️  HEAD-Drift erkannt.
  Letzter Stand: $LAST
  Jetzt:         $NOW
Wahrscheinlich extern ge-rebase'd/-checkout'd/-pullt. Verify: git log --oneline -5
MSG
  fi
fi

exit 0
