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
#         v2.3.1: Ziel-Repo aus -R/URL/cd, zentraler Urteils-Ordner;
#         v2.5.0: Befehl wie die Shell gelesen (merge-tor.awk), GitHub-Status
#         "abnahme" als zweite Quelle, Umgehungen geschlossen)
#
# Ohne jq bleibt nichts offen: Guards prüfen dann den rohen Hook-Input, und
# das Merge-Tor blockt jeden gh-Merge.
#
# Blocks geben exit 2 zurück (Claude-Code-Convention: nur 2 blockt).
# v2.0 fixt damit einen Alt-Bug: der Eskalations-Block gab exit 1 zurück
# und hat deshalb nie wirklich geblockt, nur gewarnt.
# =============================================================================
set -uo pipefail

PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
STATE_DIR="$PROJECT_DIR/.claude/state"

INPUT=$(cat 2>/dev/null || echo '{}')
if command -v jq >/dev/null 2>&1; then
  HAVE_JQ=1
  CMD=$(jq -r '.tool_input.command // empty' <<<"$INPUT" 2>/dev/null)
else
  HAVE_JQ=""
  CMD="$INPUT"
fi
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
  if grep -qE -e "$pattern" <<<"$CMD"; then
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
if [ "$PROD_HIT" = 1 ] || grep -qiE '\b(prod|production|live)\b' <<<"$CMD"; then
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
    if grep -qiE "$pattern" <<<"$CMD"; then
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
if grep -qE 'supabase\s+(db|migration)|prisma\s+migrate|drizzle.*migrate' <<<"$CMD"; then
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
  # v2.5.1: Der Slot läuft 30 Min. nach dem letzten Migrationsbefehl ab –
  # geprüft am Datei-Alter statt per Hintergrund-`sleep 1800`. Der alte Weg
  # ließ bei jedem Aufruf einen Prozess zurück (auch in jedem Testlauf), und
  # ein früherer Timer löschte einen später erneuerten Lock zu früh.
  # `find -mmin` können BSD-, GNU- und Git-Bash-find gleichermaßen. Abgelaufen
  # nur, wenn find genau den Lock-Pfad liefert – eine Fehlermeldung auf stdout
  # (z. B. Windows-find.exe vor /usr/bin im PATH) gibt den Slot nicht frei.
  if [ -f "$LOCK_FILE" ] && [ "$(find "$LOCK_FILE" -mmin +30 -print 2>/dev/null)" = "$LOCK_FILE" ]; then
    rm -f "$LOCK_FILE" 2>/dev/null
  fi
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
  # Schreiben erneuert das Datei-Alter = die 30 Minuten beginnen neu.
  echo "$OPERATOR" > "$LOCK_FILE"
fi

# --- 4b. Merge-Tor (v2.2; v2.3.1 Ziel-Repo; v2.5.0 Shell-Leser + GitHub-Status)
# `gh pr merge` nur, wenn für den aktuellen Head-Commit des PRs
#   1. ein Urteil <sha>.json mit "ergebnis": "BESTANDEN" vorliegt in
#        a) ~/.claude/work-convention/abnahme/<owner>__<repo>/   (zentral, klein)
#        b) <git-common-dir>/abnahme/                            (Repo des Arbeitsordners)
#      Mehrere Urteile: alle BESTANDEN. freigabe_noetig -> <sha>.freigabe nötig
#      (v2.10.3: bei unbehebbarem rotem Security-Befund oder „Merge = Scharfschalten“;
#      scharfschalten_ja blockt nicht).
#   2. auf GitHub der Commit-Status "abnahme" = success steht (setzt /abnahme).
# merge-tor.awk liest den Befehl wie die Shell (Zitate, Maskierung, $(…),
# Kommentare, Here-Docs). Geblockt wird alles Uneindeutige: mehrere Merges,
# Merge hinter eval/bash -c/env/xargs/sudo/Variable/Alias, in Klammern oder
# $(…), Variablen in den Merge-Argumenten, --admin, --auto ohne
# --match-head-commit, Merge über die REST-/GraphQL-API, fehlendes jq.
# Ziel-Repo: -R/--repo (auch vor "merge"), GH_REPO=, PR-URL; sonst
# Arbeitsordner = cwd der Hook-Eingabe bzw. Projekt, verschoben durch
# vorangestellte `cd <ordner> &&`. Nichts ermittelbar = harter Block.
# Neuer Push = neuer SHA = neue Abnahme.
# Abschalten pro Repo (Ausnahmefall): WORK_CONVENTION_MERGE_TOR=off in der .env.
# Vorfilter auf dem Text ohne Zitate/Maskierung (mer''ge, "mer"ge, mer\ge zählen);
# jedes gh läuft durch den Leser (gh pr $X …, gh pr mer${x}ge).
NACKT=$(printf '%s' "$CMD" | tr -d "\"'\\\\")
# PLUGIN-035: auch jeder git-Befehl (git grep -O startet ein Programm, auch ohne merge/gh)
if grep -qiE 'merge|(^|[^[:alnum:]_.-])gh([^[:alnum:]_.-]|$)|(^|[^[:alnum:]_.-])git([^[:alnum:]_.-]|$)' <<<"$NACKT"; then
  TOR="${WORK_CONVENTION_MERGE_TOR:-}"
  if [ -z "$TOR" ] && [ -f "$PROJECT_DIR/.env" ]; then
    TOR=$(sed -n 's/^WORK_CONVENTION_MERGE_TOR=//p' "$PROJECT_DIR/.env" 2>/dev/null | head -1 | tr -d '"'"'")
  fi
  if [ "$TOR" != "off" ]; then
    GRUND=""; PRUEFEN=""
    # NACKT = grobe Sicht ohne Zitate und Maskierung – für Regeln ohne Parser.
    GH_NAH=""; GH_ROH=""
    grep -qi 'merge' <<<"$NACKT" && grep -q 'gh' <<<"$NACKT" && GH_ROH=1
    if grep -qE '(^|[^[:alnum:]_.-])(-[[:alnum:]]*)?gh([^[:alnum:]_.-]|$)' <<<"$NACKT" \
       && grep -qE '(^|[^[:alnum:]_-])merge([^[:alnum:]_-]|$)' <<<"$NACKT"; then
      GH_NAH=1
    fi
    # PLUGIN-036: fail-closed, wenn der Leser ausfällt (über 64 KB, Absturz, Zeitgrenze, zu tief):
    # blocken, sobald ein gh-artiges Wort (auch angeklebt), das Merge-Wort oder git … -O/--op steht.
    FC=""
    if grep -qiE '(^|[^[:alnum:]_.-])(-[[:alnum:]]*)?gh([^[:alnum:]_.-]|$)|(^|[^[:alnum:]_-])merge([^[:alnum:]_-]|$)' <<<"$NACKT"; then FC=1
    elif grep -qE '(^|[^[:alnum:]_.-])git([^[:alnum:]_.-]|-)' <<<"$NACKT" && grep -qE '(^|[^[:alnum:]_.-])(-[[:alnum:]]*O|--op)' <<<"$NACKT"; then FC=1
    fi
    if grep -qE 'pulls/[^/[:space:]]+/merge([^[:alnum:]_-]|$)|pulls/[^/[:space:]]+/[^[:space:]]*[$`]|mergePullRequest|enablePullRequestAutoMerge|enqueuePullRequest' <<<"$NACKT"; then
      GRUND="Merge über die GitHub-API (…/pulls/<nr>/merge, mergePullRequest, enqueuePullRequest) ist gesperrt – nur gh pr merge mit Abnahme."
    elif grep -qE '(^|[^[:alnum:]_])function[[:space:]]+gh([^[:alnum:]_.-]|$)|(^|[^[:alnum:]_.-])gh[[:space:]]*\([[:space:]]*\)' <<<"$NACKT"; then
      GRUND="Shell-Funktion namens gh im selben Befehl – gh nicht umdefinieren."
    elif [ -z "$HAVE_JQ" ]; then
      # Roher JSON-Input: \n/\t zerstören Wortgrenzen -> ohne Grenzen prüfen.
      [ -n "$GH_ROH" ] && GRUND="jq fehlt – das Merge-Tor kann nicht prüfen und blockt (brew install jq bzw. apt-get install jq)."
    elif [ "${#CMD}" -gt 65536 ]; then
      # Sehr lange Befehle liest der Leser zu langsam (Hook-Timeout = offen) – fail-closed.
      [ -n "$FC" ] && GRUND="Befehl über 64 KB mit gh, merge oder git … -O – Merge-Tor blockt sicherheitshalber (PLUGIN-036). Als eigenen, kurzen Befehl ausführen."
    else
      PRUEFEN=1
    fi

    OK=""; GRENZE=0; UNTERM=0; MERGES=0; MENTION=0; POSITIV=0; GITEXEC=0; M_DEPTH=0; UNSAFE=0; GLOB=0; FDR=0; ASSIGN_OTHER=0
    GHREPO=""; GHREPO_F=""; PR_NR=""; PR_F=""; REPO=""; REPO_F=""; MATCH=""; MATCH_F=""
    AUTO=0; ADMIN=0; DISABLE_AUTO=0; ERW=0; STRENG=0; CDS=""
    if [ -n "$PRUEFEN" ]; then
      AWK_PROG="$(dirname "${BASH_SOURCE[0]}")/merge-tor.awk"
      # PLUGIN-036: harte Zeitgrenze um den Leser (macOS hat kein timeout). Läuft sie ab,
      # fehlt OK=1 und der Notfallweg blockt bei gh/merge (fail-closed).
      _SEK="${WORK_CONVENTION_LESER_SEKUNDEN:-5}"; case "$_SEK" in ''|*[!0-9]*) _SEK=5 ;; esac
      _ZEIT=""; command -v perl >/dev/null 2>&1 && _ZEIT="perl -e alarm($_SEK);exec(@ARGV) --"
      while IFS= read -r _z; do
        _w="${_z#*=}"
        case "$_z" in
          OK=*) OK="$_w" ;;              UNTERM=*) UNTERM="$_w" ;;
          GRENZE=*) GRENZE="$_w" ;;
          MERGES=*) MERGES="$_w" ;;      MENTION=*) MENTION="$_w" ;;
          POSITIV=*) POSITIV="$_w" ;;     GITEXEC=*) GITEXEC="$_w" ;;
          M_DEPTH=*) M_DEPTH="$_w" ;;    UNSAFE=*) UNSAFE="$_w" ;;
          GLOB=*) GLOB="$_w" ;;
          FDR=*) FDR="$_w" ;;            ASSIGN_OTHER=*) ASSIGN_OTHER="$_w" ;;
          GHREPO=*) GHREPO="$_w" ;;      GHREPO_F=*) GHREPO_F="$_w" ;;
          PR=*) PR_NR="$_w" ;;           PR_F=*) PR_F="$_w" ;;
          REPO=*) REPO="$_w" ;;          REPO_F=*) REPO_F="$_w" ;;
          MATCH=*) MATCH="$_w" ;;        MATCH_F=*) MATCH_F="$_w" ;;
          AUTO=*) AUTO="$_w" ;;          ADMIN=*) ADMIN="$_w" ;;
          DISABLE_AUTO=*) DISABLE_AUTO="$_w" ;;
          ERW=*) ERW="$_w" ;;            STRENG=*) STRENG="$_w" ;;
          CD=*) CDS="$CDS
$_w" ;;
        esac
      done < <(printf '%s' "$CMD" | LC_ALL=C $_ZEIT awk -f "$AWK_PROG" 2>/dev/null)
      PLATZHALTER=""
      [ "$GLOB" = 1 ] && PLATZHALTER=1
      case "$PR_F$REPO_F$MATCH_F$GHREPO_F" in *'~'*) PLATZHALTER=1 ;; esac
      if [ "$OK" != 1 ]; then
        PRUEFEN=""
        [ -n "$FC" ] && GRUND="Befehl nicht lesbar (merge-tor.awk fehlt, scheitert oder braucht über ${_SEK:-5} s) – Merge-Tor blockt sicherheitshalber (PLUGIN-036)."
      elif [ "$GRENZE" = 1 ] && [ -n "$FC" ]; then
        GRUND="Befehl zu tief verschachtelt (über 16 Ebenen \$( … )) – der Leser bricht ab, Merge-Tor blockt sicherheitshalber (PLUGIN-036)."
      elif [ "$UNTERM" = 1 ] && [ -n "$GH_NAH" ]; then
        GRUND="Anführungszeichen, Klammer oder Here-Doc nicht geschlossen – Merge-Befehl nicht eindeutig."
      elif [ "$GITEXEC" = 1 ]; then
        GRUND="git grep mit Pager-Option (-O…, --open-files-in-pager…) startet ein beliebiges Programm – blockt immer (PLUGIN-035). Ohne -O suchen."
      elif [ "$GITEXEC" = 2 ]; then
        GRUND="git mit einer Option, die ein Programm startet (-c core.pager/diff.external/alias…, rebase -x, difftool, bisect run, clone -u …), zusammen mit gh – blockt (PLUGIN-035)."
      elif [ "$GITEXEC" = 3 ]; then
        GRUND="Mehr als 20 git-Wörter in einem Befehl – die Merge-Wache prüft das nicht mehr einzeln und blockt (PLUGIN-035). Aufteilen."
      elif [ "$MENTION" = 1 ] && [ "$POSITIV" = 1 ] && [ "${MERGES:-0}" -eq 0 ]; then
        PRUEFEN=""                      # PLUGIN-033: Erwähnung in einem Befehl der Positivliste
      elif [ "$MENTION" = 1 ]; then
        GRUND="Merge in unklarer Form (eval, bash -c, env, xargs, sudo, Variable, Alias, Kommentar oder Text) – direkt als 'gh pr merge <nr> …' aufrufen. Text, der den Befehl nur erwähnt, in eine Datei schreiben (-F/--body-file)."
      elif [ "${MERGES:-0}" -gt 1 ]; then
        GRUND="Mehr als ein 'gh pr merge' in einem Befehl – je PR einzeln mergen."
      elif [ "${MERGES:-0}" -eq 0 ]; then
        PRUEFEN=""                      # kein PR-Merge (z. B. git merge)
      elif [ "$M_DEPTH" != 0 ]; then
        GRUND="Merge in Klammern, Subshell oder \$(…) – direkt aufrufen."
      elif [ "$ASSIGN_OTHER" = 1 ]; then
        GRUND="Vor gh ist nur GH_REPO=<owner/repo> erlaubt (kein GIT_DIR=, GH_HOST= …)."
      elif [ "$UNSAFE" = 1 ]; then
        GRUND="Variablen, \$(…) oder Backticks im Merge-Befehl – Werte direkt schreiben (Text per --body-file)."
      elif [ "$FDR" = 1 ]; then
        GRUND="Mehrstellige Zahl direkt vor einer Umleitung (z. B. 42>datei) – Leerzeichen setzen."
      elif [ -n "$PLATZHALTER" ]; then
        GRUND="Platzhalter oder Klammer-Expansion (* ? [ { ~) im Merge-Befehl – ausschreiben."
      elif [ "$ADMIN" = 1 ]; then
        GRUND="--admin umgeht die Regeln des Repos – nie verwenden."
      elif [ "$DISABLE_AUTO" = 1 ] && [ "$AUTO" != 1 ]; then
        PRUEFEN=""                      # schaltet nur Auto-Merge ab
      elif [ -z "$PR_NR" ]; then
        GRUND="PR-Nummer oder -URL angeben – ohne sie mergt gh den PR des gerade ausgecheckten Branches."
      elif [ -n "$GHREPO" ] && ! grep -qE '^[A-Za-z0-9._/-]+$' <<<"$GHREPO"; then
        GRUND="GH_REPO=… nicht eindeutig – -R <owner/repo> verwenden."
      fi
    fi

    ORT="$PROJECT_DIR"; _URL_PR=""; CD_FEHLT=""
    if [ -n "$PRUEFEN" ] && [ -z "$GRUND" ]; then
      [ -z "$REPO" ] && REPO="$GHREPO"
      PR_NR="${PR_NR#\#}"
      case "$PR_NR" in http://*|https://*) _URL_PR=1 ;; esac
      # Basis: aktueller Arbeitsordner der Session (cwd der Hook-Eingabe).
      _cwd=$(jq -r '.cwd // empty' <<<"$INPUT" 2>/dev/null)
      [ -n "$_cwd" ] && [ -d "$_cwd" ] && ORT="$_cwd"
      if [ "$ERW" = 1 ] && [ "$STRENG" != 1 ]; then
        # Vorspann ändert evtl. Ordner/Repo, ist aber keine reine cd-Kette.
        if [ -z "$REPO" ] && [ -z "$_URL_PR" ]; then
          GRUND="Vorspann vor dem Merge (cd/pushd/GH_REPO …) ist nicht eindeutig – mit -R <owner/repo> oder PR-URL mergen."
        fi
      elif [ "$ERW" = 1 ]; then
        _tab=$'\t'
        while IFS= read -r _cd; do
          [ -z "$_cd" ] && continue
          _f="${_cd%%"$_tab"*}"; _ziel="${_cd#*"$_tab"}"
          case "$_f" in *g*) CD_FEHLT="$_ziel"; continue ;; esac
          # shellcheck disable=SC2016,SC2088  # Muster sind absichtlich wörtlich ($HOME, ~)
          case "$_f" in
            *'$'*) case "$_ziel" in
                     '${HOME}'|'${HOME}/'*) _ziel="${HOME:-}${_ziel#\$\{HOME\}}" ;;
                     '$HOME'|'$HOME/'*) _ziel="${HOME:-}${_ziel#\$HOME}" ;;
                   esac ;;
            *'~'*) case "$_ziel" in '~'|'~/'*) _ziel="${HOME:-}${_ziel#\~}" ;; esac ;;
          esac
          case "$_ziel" in *'$'*|'~'*) CD_FEHLT="$_ziel"; continue ;; esac
          case "$_ziel" in /*) ;; *) _ziel="$ORT/$_ziel" ;; esac
          # logisch wie die Shell (cd ohne -P), nicht physisch
          if [ -d "$_ziel" ]; then ORT=$(cd "$_ziel" 2>/dev/null && pwd); else CD_FEHLT="$_ziel"; fi
        done <<CDLISTE
$CDS
CDLISTE
        if [ -n "$CD_FEHLT" ] && [ -z "$REPO" ] && [ -z "$_URL_PR" ]; then
          GRUND="Ordner aus cd nicht gefunden ($CD_FEHLT) – Repo mit -R <owner/repo> angeben."
        fi
      fi
    fi

    if [ -n "$PRUEFEN" ] && [ -z "$GRUND" ]; then
      _T=""; command -v timeout >/dev/null 2>&1 && _T="timeout 20"
      # Head-Commit, PR-URL und GitHub-Status "abnahme" in einem Aufruf.
      INFO=$(cd "$ORT" 2>/dev/null && $_T gh pr view ${PR_NR:+"$PR_NR"} ${REPO:+-R "$REPO"} \
        --json headRefOid,url,statusCheckRollup \
        -q '.headRefOid + " " + .url + " " + ((((.statusCheckRollup // []) | map(select(.context? == "abnahme")) | .[0].state)) // "FEHLT")' \
        2>/dev/null | head -1)
      SHA="${INFO%% *}"
      case "$SHA" in *[!0-9a-f]*) SHA="" ;; esac
      [ "${#SHA}" -eq 40 ] || SHA=""
      _rest="${INFO#* }"; URL="${_rest%% *}"; STATUS=""
      case "$_rest" in *" "*) STATUS="${_rest#* }" ;; esac
      # Repo-Kennung <owner>__<repo> (klein): aus der PR-URL, sonst aus -R.
      SLUG=$(printf '%s' "$URL" | sed -nE 's#^https?://[^/]+/([^/]+)/([^/[:space:]]+)/pull/[0-9]+.*#\1__\2#p')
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
      if [ -z "$SHA" ]; then
        GRUND="Head-Commit des PRs nicht ermittelbar (gh pr view) – außerhalb des Repos mit -R <owner/repo> oder PR-URL mergen."
      elif [ -n "$MATCH" ] && [ "$MATCH" != "$SHA" ]; then
        GRUND="--match-head-commit ($MATCH) ist nicht der aktuelle Head-Commit ${SHA:0:10}."
      elif [ "$GEFUNDEN" = 0 ]; then
        GRUND="Keine Abnahme für Commit ${SHA:0:10}${SLUG:+ ($SLUG)}."
      elif [ "$NICHT" = 1 ]; then
        GRUND="Abnahme für Commit ${SHA:0:10} ist NICHT bestanden."
      elif [ "$FREIGABE_NOETIG" = 1 ] && [ "$FREIGABE" = 0 ]; then
        GRUND="Abnahme bestanden, aber sie verlangt das Ja des Menschen (unbehebbarer Security-Befund oder Merge = Scharfschalten, <sha>.freigabe)."
      elif [ "$STATUS" != "SUCCESS" ]; then
        GRUND="GitHub-Status 'abnahme' für Commit ${SHA:0:10} ist ${STATUS:-FEHLT} (nötig: success) – /abnahme setzt ihn nach BESTANDEN."
      elif [ -z "$MATCH" ]; then
        # Pflicht bei jedem Merge: GitHub lehnt dann jeden anderen Stand ab
        # (Push kurz vorher, Branch-Wechsel, anderes Repo/Host, --auto).
        GRUND="--match-head-commit fehlt – an den Merge anhängen: --match-head-commit $SHA"
      fi
    fi

    if [ -n "$GRUND" ]; then
      cat <<MSG >&2
🚫 BLOCKED: Merge-Tor. $GRUND

Erst /abnahme ${PR_NR:-<pr>} ausführen (prüft Akzeptanzkriterien, Tests, Beleg, Sicherheit;
setzt Urteil und GitHub-Status 'abnahme'). Das Urteil gilt nur für genau den aktuellen
Commit des PRs. Gesucht unter ~/.claude/work-convention/abnahme/<owner>__<repo>/ und
<git-common-dir>/abnahme/. Details: docs/MERGE_TOR.md des work-convention-Plugins.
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
