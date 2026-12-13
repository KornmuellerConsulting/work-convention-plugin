#!/usr/bin/env bash
# =============================================================================
# uebergang/merge-wache.sh — Merge-Wache aus v2.10.4 als Übergangsmodul (v3.0, MIGRATE-026)
#
# Gilt für Repos OHNE hartes Tor. Unverändert aus pre-bash-guards.sh (Abschnitt 4b) und
# merge-tor.awk übernommen, samt den Tests aus v2.10.4 (uebergang/tests/). Drei Ergänzungen:
#   1. Hat das ZIEL-Repo nachweislich ein Tor (abnahme.yml auf dem Default-Branch per gh api UND
#      Ruleset mit integration_id 15368), entfallen Urteilsdatei und Freigabe-Datei: GitHub entscheidet,
#      hier bleiben nur Form, --match-head-commit und grüner Check. Unklar oder Fehler = Übergang.
#   2. Status-Kontext "abnahme" per REST (wie v2.10.4); Check-Runs nur, wenn lesbar (PATs haben kein Checks-Recht).
#      Im Tor-Repo zählt der Check-Run; ist er nicht lesbar, entscheidet GitHub (Ruleset).
#   3. PRs aus Forks werden abgelehnt.
# Fällt weg, sobald alle Repos ein Tor haben. Aufruf: guards.sh (PreToolUse Bash, onFailure block).
# =============================================================================
set -uo pipefail

PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"

INPUT=$(cat 2>/dev/null || echo '{}')
if command -v jq >/dev/null 2>&1; then
  HAVE_JQ=1
  CMD=$(jq -r '.tool_input.command // empty' <<<"$INPUT" 2>/dev/null)
else
  HAVE_JQ=""
  CMD="$INPUT"
fi
[ -z "$CMD" ] && exit 0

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
if grep -qiE 'merge|(^|[^[:alnum:]_.-])gh([^[:alnum:]_.-]|$)' <<<"$NACKT"; then
  TOR="${WORK_CONVENTION_MERGE_TOR:-}"
  if [ -z "$TOR" ] && [ -f "$PROJECT_DIR/.env" ]; then
    TOR=$(sed -n 's/^WORK_CONVENTION_MERGE_TOR=//p' "$PROJECT_DIR/.env" 2>/dev/null | head -1 | tr -d '"'"'")
  fi
  if [ "$TOR" != "off" ]; then
    GRUND=""; PRUEFEN=""
    # NACKT = grobe Sicht ohne Zitate und Maskierung – für Regeln ohne Parser.
    GH_NAH=""; GH_ROH=""
    grep -qi 'merge' <<<"$NACKT" && grep -q 'gh' <<<"$NACKT" && GH_ROH=1
    if grep -qE '(^|[^[:alnum:]_.-])gh([^[:alnum:]_.-]|$)' <<<"$NACKT" \
       && grep -qE '(^|[^[:alnum:]_-])merge([^[:alnum:]_-]|$)' <<<"$NACKT"; then
      GH_NAH=1
    fi
    if grep -qE 'pulls/[^/[:space:]]+/merge([^[:alnum:]_-]|$)|pulls/[^/[:space:]]+/[^[:space:]]*[$`]|mergePullRequest|enablePullRequestAutoMerge|enqueuePullRequest' <<<"$NACKT"; then
      GRUND="Merge über die GitHub-API (…/pulls/<nr>/merge, mergePullRequest, enqueuePullRequest) ist gesperrt – nur gh pr merge mit Abnahme."
    elif grep -qE '(^|[^[:alnum:]_])function[[:space:]]+gh([^[:alnum:]_.-]|$)|(^|[^[:alnum:]_.-])gh[[:space:]]*\([[:space:]]*\)' <<<"$NACKT"; then
      GRUND="Shell-Funktion namens gh im selben Befehl – gh nicht umdefinieren."
    elif [ -z "$HAVE_JQ" ]; then
      # Roher JSON-Input: \n/\t zerstören Wortgrenzen -> ohne Grenzen prüfen.
      [ -n "$GH_ROH" ] && GRUND="jq fehlt – das Merge-Tor kann nicht prüfen und blockt (brew install jq bzw. apt-get install jq)."
    elif [ "${#CMD}" -gt 65536 ]; then
      # Sehr lange Befehle liest der Leser zu langsam (Hook-Timeout = offen).
      [ -n "$GH_NAH" ] && GRUND="Befehl über 64 KB mit gh und merge – Merge als eigenen, kurzen Befehl ausführen."
    else
      PRUEFEN=1
    fi

    OK=""; UNTERM=0; MERGES=0; MENTION=0; POSITIV=0; M_DEPTH=0; UNSAFE=0; GLOB=0; FDR=0; ASSIGN_OTHER=0
    GHREPO=""; GHREPO_F=""; PR_NR=""; PR_F=""; REPO=""; REPO_F=""; MATCH=""; MATCH_F=""
    AUTO=0; ADMIN=0; DISABLE_AUTO=0; ERW=0; STRENG=0; CDS=""
    if [ -n "$PRUEFEN" ]; then
      AWK_PROG="$(dirname "${BASH_SOURCE[0]}")/merge-tor.awk"
      while IFS= read -r _z; do
        _w="${_z#*=}"
        case "$_z" in
          OK=*) OK="$_w" ;;              UNTERM=*) UNTERM="$_w" ;;
          MERGES=*) MERGES="$_w" ;;      MENTION=*) MENTION="$_w" ;;
          POSITIV=*) POSITIV="$_w" ;;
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
      done < <(printf '%s' "$CMD" | LC_ALL=C awk -f "$AWK_PROG" 2>/dev/null)
      PLATZHALTER=""
      [ "$GLOB" = 1 ] && PLATZHALTER=1
      case "$PR_F$REPO_F$MATCH_F$GHREPO_F" in *'~'*) PLATZHALTER=1 ;; esac
      if [ "$OK" != 1 ]; then
        PRUEFEN=""
        [ -n "$GH_NAH" ] && GRUND="Befehl nicht lesbar (merge-tor.awk fehlt oder scheitert) – Merge-Tor blockt sicherheitshalber."
      elif [ "$UNTERM" = 1 ] && [ -n "$GH_NAH" ]; then
        GRUND="Anführungszeichen, Klammer oder Here-Doc nicht geschlossen – Merge-Befehl nicht eindeutig."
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
      # Head-Commit, PR-URL, Basis und Fork per gh pr view – ohne statusCheckRollup: fein granulare PATs haben kein
      # Recht „Checks“ (403), das Feld würde den ganzen Aufruf scheitern lassen (PLUGIN-045).
      INFO=$(cd "$ORT" 2>/dev/null && $_T gh pr view ${PR_NR:+"$PR_NR"} ${REPO:+-R "$REPO"} \
        --json headRefOid,url,isCrossRepository,baseRefName \
        -q '.headRefOid + " " + .url + " BASE=" + (.baseRefName // "") + (if .isCrossRepository == false then "" else " FORK" end)' \
        2>/dev/null | head -1)
      SHA="${INFO%% *}"
      case "$SHA" in *[!0-9a-f]*) SHA="" ;; esac
      [ "${#SHA}" -eq 40 ] || SHA=""
      _rest="${INFO#* }"; URL="${_rest%% *}"
      _ws=(); case "$_rest" in *" "*) read -r -a _ws <<<"${_rest#* }" ;; esac
      BASE=""; FORK=""
      for _w in ${_ws[@]+"${_ws[@]}"}; do   # leeres Array unter set -u (Bash 3.2)
        case "$_w" in BASE=*) BASE="${_w#BASE=}" ;; FORK) FORK=1 ;; esac
      done
      _zr=$(printf '%s' "$URL" | sed -nE 's#^https://github\.com/([A-Za-z0-9._-]+)/([A-Za-z0-9._-]+)/pull/[0-9]+$#\1/\2#p')
      # Status-Kontext "abnahme" per REST (Recht „Commit statuses: read“) – wie v2.10.4 der Maßstab im Übergang.
      # Check-Runs "abnahme": UNLESBAR nur bei einem echten HTTP 403 ohne Rate-Limit (PAT ohne Checks-Recht).
      # Timeout, 5xx, Rate-Limit, Netzfehler oder unklare Ausgabe lassen CR leer – dann blockt die Wache wie bisher.
      STATUS=""; CR=""
      if [ -n "$SHA" ] && [ -n "$_zr" ]; then
        if _st=$(cd "$ORT" 2>/dev/null && $_T gh api "repos/$_zr/commits/$SHA/status" \
             --jq '[.statuses[]? | select(.context == "abnahme") | .state | ascii_upcase] | if length == 0 then "FEHLT" else .[0] end' 2>/dev/null | head -1); then
          STATUS="${_st##* }"; [[ "$STATUS" =~ ^[A-Z_]+$ ]] || STATUS=""
        fi
        _crerr=$(mktemp "${TMPDIR:-/tmp}/wc-cr.XXXXXX" 2>/dev/null) || _crerr=""
        if _cr=$(cd "$ORT" 2>/dev/null && $_T gh api "repos/$_zr/commits/$SHA/check-runs?check_name=abnahme" \
             --jq '[.check_runs[]? | select(.name == "abnahme") | ((.conclusion // "") | ascii_upcase)] | if length == 0 then "FEHLT" elif all(. == "SUCCESS") then "SUCCESS" else (map(select(. != "SUCCESS")) | .[0] | if . == "" then "OFFEN" else . end) end' 2>"${_crerr:-/dev/null}" | head -1); then
          CR="${_cr##* }"; [[ "$CR" =~ ^[A-Z_]+$ ]] || CR=""
        elif [ -n "$_crerr" ] && grep -q 'HTTP 403' "$_crerr" 2>/dev/null && ! grep -qi 'rate limit' "$_crerr" 2>/dev/null; then
          CR=UNLESBAR                   # gh api meldet „… (HTTP 403)“ auf stderr: kein Checks-Recht
        fi
        [ -n "$_crerr" ] && rm -f "$_crerr"
      fi
      # Repo-Kennung <owner>__<repo> (klein): aus der PR-URL, sonst aus -R.
      SLUG=$(printf '%s' "$URL" | sed -nE 's#^https?://[^/]+/([^/]+)/([^/[:space:]]+)/pull/[0-9]+.*#\1__\2#p')
      if [ -z "$SLUG" ] && [ -n "$REPO" ]; then
        SLUG=$(printf '%s' "$REPO" | sed -E 's#^https?://##; s#/+$##' | awk -F/ 'NF>=2{print $(NF-1) "__" $NF}')
      fi
      SLUG=$(printf '%s' "$SLUG" | tr '[:upper:]' '[:lower:]' | LC_ALL=C tr -cd 'a-z0-9._-')
      case "$SLUG" in *..*|.*|*__*__*) SLUG="" ;; *__*) ;; *) SLUG="" ;; esac
      # Ergänzung 1: Hat das Ziel-Repo nachweislich ein Tor? Nur wenn der Arbeitsordner
      # genau dieses Repo ist (origin = Ziel) und GitHub beides bestätigt:
      # abnahme.yml auf dem Default-Branch UND Ruleset-Pflichtcheck "abnahme" von
      # integration_id 15368. Eine lokale Datei zählt nicht. Jeder Fehler = Übergang.
      ZIEL_TOR=0
      if [ -n "$SHA" ] && [ -n "$SLUG" ]; then
        _origin=$(git -C "$ORT" remote get-url origin 2>/dev/null | sed -E 's#\.git/*$##; s#/+$##' \
          | awk -F'[/:]' 'NF>=2{print $(NF-1) "__" $NF}' | tr '[:upper:]' '[:lower:]')
        if [ -n "$_origin" ] && [ "$_origin" = "$SLUG" ]; then
          _db=""; [ -n "$_zr" ] && _db=$($_T gh api "repos/$_zr" --jq .default_branch 2>/dev/null | head -1)
          # K1: nur, wenn der PR in den Default-Branch geht; Regeln genau für diese Basis
          if [ -n "$_db" ] && [ "$BASE" = "$_db" ] && grep -qE '^[A-Za-z0-9._/-]+$' <<<"$_db"; then
            _wf=$($_T gh api "repos/$_zr/contents/.github/workflows/abnahme.yml?ref=$_db" --jq .path 2>/dev/null | head -1)
            _rs=$($_T gh api "repos/$_zr/rules/branches/$BASE" \
              --jq '[.[] | select(.type == "required_status_checks") | .parameters.required_status_checks[]? | select(.context == "abnahme" and .integration_id == 15368)] | length' 2>/dev/null | head -1)
            if [ "$_wf" = ".github/workflows/abnahme.yml" ] && grep -qE '^[1-9][0-9]*$' <<<"$_rs"; then
              ZIEL_TOR=1
            fi
          fi
        fi
      fi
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
      elif [ -n "$FORK" ]; then
        GRUND="PR kommt aus einem Fork (oder gh sagt es nicht eindeutig) – Fork-PRs nie per Session mergen."
      elif [ -n "$MATCH" ] && [ "$MATCH" != "$SHA" ]; then
        GRUND="--match-head-commit ($MATCH) ist nicht der aktuelle Head-Commit ${SHA:0:10}."
      elif [ "$ZIEL_TOR" = 1 ]; then
        :                               # Tor-Repo: Urteil und Freigabe entscheidet GitHub (abnahme.yml + Ruleset)
      elif [ "$GEFUNDEN" = 0 ]; then
        GRUND="Keine Abnahme für Commit ${SHA:0:10}${SLUG:+ ($SLUG)}."
      elif [ "$NICHT" = 1 ]; then
        GRUND="Abnahme für Commit ${SHA:0:10} ist NICHT bestanden."
      elif [ "$FREIGABE_NOETIG" = 1 ] && [ "$FREIGABE" = 0 ]; then
        GRUND="Abnahme bestanden, aber sie verlangt das Ja des Menschen (unbehebbarer Security-Befund oder Merge = Scharfschalten, <sha>.freigabe)."
      elif [ "$STATUS" != "SUCCESS" ]; then
        GRUND="GitHub-Status 'abnahme' für Commit ${SHA:0:10} ist ${STATUS:-FEHLT} (nötig: success) – /abnahme setzt ihn nach BESTANDEN."
      elif [ "$CR" != SUCCESS ] && [ "$CR" != FEHLT ] && [ "$CR" != UNLESBAR ]; then
        GRUND="Check 'abnahme' (Check-Run) für Commit ${SHA:0:10} ist ${CR:-nicht abrufbar (Timeout/Serverfehler)} – nicht mergen."
      elif [ -z "$MATCH" ]; then
        # Pflicht bei jedem Merge: GitHub lehnt dann jeden anderen Stand ab
        # (Push kurz vorher, Branch-Wechsel, anderes Repo/Host, --auto).
        GRUND="--match-head-commit fehlt – an den Merge anhängen: --match-head-commit $SHA"
      fi
      if [ -z "$GRUND" ] && [ "$ZIEL_TOR" = 1 ]; then
        # K1: im Tor zählt nur der Check-Run (einen Status kann eine Session setzen). Ist er mit dem Session-Token nicht
        # lesbar (PAT ohne Checks-Recht), entscheidet GitHub: Das Ruleset verlangt ihn ohnehin von GitHub Actions.
        if [ "$CR" != "SUCCESS" ] && [ "$CR" != UNLESBAR ]; then
          GRUND="Check 'abnahme' (Check-Run) für Commit ${SHA:0:10} ist ${CR:-nicht abrufbar (Timeout/Serverfehler)} (nötig: success) – das Tor auf GitHub ist noch nicht durch."
        elif [ -z "$MATCH" ]; then
          GRUND="--match-head-commit fehlt – an den Merge anhängen: --match-head-commit $SHA"
        fi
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

exit 0
