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
#   v2.2: 4b. Merge-Tor (gh pr merge nur mit bestandener Abnahme;
#         v2.3.1: Ziel-Repo aus -R/URL/cd, zentraler Urteils-Ordner)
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

# --- 4b. Merge-Tor (v2.2; v2.3.1: Ziel-Repo unabhängig vom Arbeitsordner) ----
# `gh pr merge` nur, wenn für den aktuellen Head-Commit des PRs eine bestandene
# Abnahme (Skill /abnahme) vorliegt: <sha>.json mit "ergebnis": "BESTANDEN" in
#   a) ~/.claude/work-convention/abnahme/<owner>__<repo>/   (zentral, klein)
#   b) <git-common-dir>/abnahme/                            (Repo des Arbeitsordners)
# Liegen mehrere Urteile vor, müssen alle BESTANDEN sein. Verlangt eines eine
# Freigabe (Außenwirkung), muss <sha>.freigabe in einem der Ordner liegen.
# Ziel-Repo: -R/--repo, GH_REPO=, PR-URL; sonst Arbeitsordner = cwd der Hook-
# Eingabe bzw. Projekt, verschoben durch vorangestellte `cd <ordner> &&`.
# Nichts ermittelbar = harter Block. Neuer Push = neuer SHA = neue Abnahme.
# Abschalten pro Repo (Ausnahmefall): WORK_CONVENTION_MERGE_TOR=off in der .env.
if grep -qE '(^|[;&|[:space:]])gh[[:space:]]+pr[[:space:]]+merge([[:space:]]|$)' <<<"$CMD"; then
  TOR="${WORK_CONVENTION_MERGE_TOR:-}"
  if [ -z "$TOR" ] && [ -f "$PROJECT_DIR/.env" ]; then
    TOR=$(sed -n 's/^WORK_CONVENTION_MERGE_TOR=//p' "$PROJECT_DIR/.env" 2>/dev/null | head -1 | tr -d '"'"'")
  fi
  if [ "$TOR" != "off" ]; then
    # Basis: aktueller Arbeitsordner der Session (cwd der Hook-Eingabe).
    ORT=$(echo "$INPUT" | jq -r '.cwd // empty' 2>/dev/null)
    [ -n "$ORT" ] && [ -d "$ORT" ] || ORT="$PROJECT_DIR"
    EIN=$(printf '%s' "$CMD" | tr '\n' ';')
    GRUND=""
    # Genau EIN Merge je Befehl – sonst ist unklar, welcher PR geprüft wird.
    # Gezählt wird je Teilbefehl jedes gh … merge (auch "gh pr -R x merge").
    # Zwei Zählungen, weil die breite je Teilbefehl gierig nur einen Treffer findet.
    ANZAHL=$(grep -oE '(^|[^[:alnum:]_-])gh[[:space:]][^;&|]*merge([^[:alnum:]_-]|$)' <<<"$EIN" | wc -l | tr -d ' ')
    ANZAHL2=$(grep -oE 'gh[[:space:]]+pr[[:space:]]+merge([^[:alnum:]_-]|$)' <<<"$EIN" | wc -l | tr -d ' ')
    [ "${ANZAHL2:-0}" -gt "${ANZAHL:-0}" ] && ANZAHL="$ANZAHL2"
    [ "${ANZAHL:-0}" -gt 1 ] && GRUND="Mehr als ein 'gh pr merge' in einem Befehl – je PR einzeln mergen."
    VOR=$(printf '%s' "$EIN" | sed -E 's/gh[[:space:]]+pr[[:space:]]+merge.*//')
    REST_ROH=$(printf '%s' "$EIN" | sed -E 's/.*gh[[:space:]]+pr[[:space:]]+merge//')
    # Shell-Maskierung kann der Parser nicht nachbilden -> lieber blocken.
    case "$REST_ROH" in *\\*|*"\$'"*)
      [ -z "$GRUND" ] && GRUND="Maskierung (\\ oder \$'…') in den Merge-Argumenten – ohne Maskierung mergen." ;;
    esac
    # Gemischte Anführungszeichen (' und ") kann der Parser nicht wie die Shell
    # paaren – ein Betreff könnte sonst ein falsches -R/eine URL einschmuggeln.
    case "$REST_ROH" in *\'*\"*|*\"*\'*)
      [ -z "$GRUND" ] && GRUND="Gemischte Anführungszeichen in den Merge-Argumenten – nur \" oder nur ' verwenden." ;;
    esac
    # Argumente von gh pr merge: Zitate ohne Leerzeichen entpacken, Texte mit
    # Leerzeichen (Betreff, Body) neutralisieren, beim nächsten Befehl abschneiden.
    REST=$(printf '%s' "$REST_ROH" \
      | sed -E "s/\"([^\"[:space:]]*)\"/\1/g; s/'([^'[:space:]]*)'/\1/g; s/\"[^\"]*\"/Q/g; s/'[^']*'/Q/g" \
      | sed -E 's/(;|&|\|).*//')
    PR_NR=""; REPO=""
    set -f; set -- $REST; set +f
    while [ $# -gt 0 ]; do
      case "$1" in
        -R|--repo) REPO="${2:-}"; shift ;;
        --repo=*) REPO="${1#--repo=}" ;;
        -R?*) REPO="${1#-R}" ;;
        -A|--author-email|-b|--body|-F|--body-file|--match-head-commit|-t|--subject) shift ;;
        -*) ;;
        *) [ -z "$PR_NR" ] && PR_NR="${1#\#}" ;;
      esac
      shift
    done
    case "$PR_NR" in http://*|https://*) _URL_PR=1 ;; *) _URL_PR="" ;; esac
    # Vorspann vor dem Merge: ausgewertet wird nur die strenge Form
    #   cd <ordner> && … && [GH_REPO=<owner/repo> ]gh pr merge …
    # Nennt der Vorspann sonst cd/pushd/popd/GH_REPO (Subshell, echo, ;, if …),
    # ist nicht sicher, wo gh wirklich läuft -> nur mit -R oder PR-URL.
    CDS=""; GHR=""; STRENG=1
    case "$VOR" in *[\;\|\(\)\{\}\<\>\#\`\\]*|*'$('*) STRENG=0 ;; esac
    case "$(printf '%s' "$VOR" | sed 's/&&//g')" in *'&'*) STRENG=0 ;; esac
    _r="$VOR"
    while [ "$STRENG" = 1 ]; do
      case "$_r" in
        *"&&"*) _seg="${_r%%&&*}"; _r="${_r#*&&}"; _letzt="" ;;
        *) _seg="$_r"; _r=""; _letzt=1 ;;
      esac
      _seg=$(printf '%s' "$_seg" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
      if [ -n "$_letzt" ]; then
        case "$_seg" in
          "") ;;
          GH_REPO=*) GHR="${_seg#GH_REPO=}"
                     grep -qE '^[A-Za-z0-9._/-]+$' <<<"$GHR" || STRENG=0 ;;
          *) STRENG=0 ;;
        esac
        break
      fi
      case "$_seg" in
        cd[[:space:]]*) _arg=$(printf '%s' "${_seg#cd}" | sed -E 's/^[[:space:]]+//') ;;
        *) STRENG=0; break ;;
      esac
      if grep -qE "^(\"[^\"]*\"|'[^']*'|[^[:space:]\"']+)\$" <<<"$_arg"; then
        CDS="$CDS
$_arg"
      else
        STRENG=0
      fi
    done
    ERWAEHNT=""
    # Zitate entfernt, damit 'cd' oder c''d nicht an der Erkennung vorbeikommen;
    # $ und Backticks (x=cd; $x …) gelten ebenfalls als möglicher Ordnerwechsel.
    _vor_nackt=$(printf '%s' "$VOR" | tr -d "\"'")
    grep -qE '(^|[^[:alnum:]_])(cd|pushd|popd|chdir|source)([^[:alnum:]_-]|$)|(^|[;&|({[:space:]])\.[[:space:]]|GH_REPO|GIT_DIR|GIT_WORK_TREE|[$`]' <<<"$_vor_nackt" && ERWAEHNT=1
    CD_FEHLT=""
    if [ -n "$ERWAEHNT" ] && [ "$STRENG" = 0 ]; then
      if [ -z "$REPO" ] && [ -z "$_URL_PR" ] && [ -z "$GRUND" ]; then
        GRUND="Vorspann vor dem Merge (cd/pushd/GH_REPO) ist nicht eindeutig – mit -R <owner/repo> oder PR-URL mergen."
      fi
    elif [ -n "$ERWAEHNT" ]; then
      [ -z "$REPO" ] && REPO="$GHR"
      while IFS= read -r _ziel; do
        [ -z "$_ziel" ] && continue
        case "$_ziel" in
          \'*) _ziel="${_ziel#\'}"; _ziel="${_ziel%\'}" ;;              # wörtlich
          \"*) _ziel="${_ziel#\"}"; _ziel="${_ziel%\"}"                  # nur $HOME
               case "$_ziel" in '${HOME}'*) _ziel="${HOME:-}${_ziel#\$\{HOME\}}" ;; '$HOME'*) _ziel="${HOME:-}${_ziel#\$HOME}" ;; esac ;;
          *) # shellcheck disable=SC2088  # Muster sind absichtlich wörtliche Tilden
             case "$_ziel" in
               "~"|"~/"*) _ziel="${HOME:-}${_ziel#\~}" ;;
               '${HOME}'*) _ziel="${HOME:-}${_ziel#\$\{HOME\}}" ;;
               '$HOME'*) _ziel="${HOME:-}${_ziel#\$HOME}" ;;
             esac ;;
        esac
        case "$_ziel" in *'$'*|*'~'*) CD_FEHLT="$_ziel"; continue ;; esac
        case "$_ziel" in /*) ;; *) _ziel="$ORT/$_ziel" ;; esac
        # logisch wie die Shell (cd ohne -P), nicht physisch
        if [ -d "$_ziel" ]; then ORT=$(cd "$_ziel" 2>/dev/null && pwd); else CD_FEHLT="$_ziel"; fi
      done <<CDLISTE
$CDS
CDLISTE
    fi
    _T=""; command -v timeout >/dev/null 2>&1 && _T="timeout 20"
    INFO=""
    if [ -n "$GRUND" ]; then :
    elif [ -n "$CD_FEHLT" ] && [ -z "$REPO" ] && [ -z "$_URL_PR" ]; then
      GRUND="Ordner aus cd nicht gefunden ($CD_FEHLT) – Repo mit -R <owner/repo> angeben."
    else
      INFO=$(cd "$ORT" 2>/dev/null && $_T gh pr view ${PR_NR:+"$PR_NR"} ${REPO:+-R "$REPO"} --json headRefOid,url -q '.headRefOid + " " + .url' 2>/dev/null | head -1)
    fi
    SHA="${INFO%% *}"
    case "$SHA" in *[!0-9a-f]*) SHA="" ;; esac
    [ "${#SHA}" -eq 40 ] || SHA=""
    # Repo-Kennung <owner>__<repo> (klein): aus der PR-URL, sonst aus -R.
    SLUG=$(printf '%s' "${INFO#* }" | sed -nE 's#^https?://[^/]+/([^/]+)/([^/[:space:]]+)/pull/[0-9]+.*#\1__\2#p')
    if [ -z "$SLUG" ] && [ -n "$REPO" ]; then
      SLUG=$(printf '%s' "$REPO" | sed -E 's#^https?://##; s#/+$##' | awk -F/ 'NF>=2{print $(NF-1) "__" $NF}')
    fi
    SLUG=$(printf '%s' "$SLUG" | tr '[:upper:]' '[:lower:]' | LC_ALL=C tr -cd 'a-z0-9._-')
    case "$SLUG" in *..*|.*|*__*__*) SLUG="" ;; *__*) ;; *) SLUG="" ;; esac
    ORDNER=""
    [ -n "$SLUG" ] && [ -n "${HOME:-}" ] && ORDNER="$HOME/.claude/work-convention/abnahme/$SLUG"
    COMMON=$(git -C "$ORT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
    [ -n "$COMMON" ] && ORDNER="$ORDNER
$COMMON/abnahme"
    GEFUNDEN=0; NICHT=0; FREIGABE_NOETIG=0; FREIGABE=0
    if [ -n "$SHA" ]; then
      while IFS= read -r _d; do
        [ -z "$_d" ] && continue
        if [ -f "$_d/$SHA.json" ]; then
          GEFUNDEN=1
          jq -e '.ergebnis == "BESTANDEN"' "$_d/$SHA.json" >/dev/null 2>&1 || NICHT=1
          jq -e '.freigabe_noetig == true' "$_d/$SHA.json" >/dev/null 2>&1 && FREIGABE_NOETIG=1
        fi
        [ -f "$_d/$SHA.freigabe" ] && FREIGABE=1
      done <<DIRS
$ORDNER
DIRS
    fi
    if [ -n "$GRUND" ]; then :
    elif [ -z "$SHA" ]; then
      GRUND="Head-Commit des PRs nicht ermittelbar (gh pr view) – außerhalb des Repos mit -R <owner/repo> oder PR-URL mergen."
    elif [ "$GEFUNDEN" = 0 ]; then
      GRUND="Keine Abnahme für Commit ${SHA:0:10}${SLUG:+ ($SLUG)}."
    elif [ "$NICHT" = 1 ]; then
      GRUND="Abnahme für Commit ${SHA:0:10} ist NICHT bestanden."
    elif [ "$FREIGABE_NOETIG" = 1 ] && [ "$FREIGABE" = 0 ]; then
      GRUND="Außenwirkung: Abnahme bestanden, aber die Freigabe des Menschen fehlt."
    fi
    if [ -n "$GRUND" ]; then
      cat <<MSG >&2
🚫 BLOCKED: Merge-Tor. $GRUND

Erst /abnahme ${PR_NR:-<pr>} ausführen (prüft Akzeptanzkriterien, Tests, Beleg, Sicherheit).
Das Urteil gilt nur für genau den aktuellen Commit des PRs. Gesucht unter
~/.claude/work-convention/abnahme/<owner>__<repo>/ und <git-common-dir>/abnahme/.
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
