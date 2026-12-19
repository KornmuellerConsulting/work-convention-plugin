#!/usr/bin/env bash
# warte.sh pr <nr> [--timeout <s>]  |  warte.sh run <id> [--timeout <s>]  –  auf CI warten, ohne Modell-Runden (v4 P3, MIGRATE-031).
# Exit 0 nur bei grünem Abschluss. Rot, Timeout (124), Fehler und unbekannter Modus (2) sind nie Erfolg.
# Wartet per „gh run watch -i 60 --exit-status“ bzw. „gh pr checks --watch -i 60“ (PLUGIN-047: nie im 3-s-Takt); bei „HTTP 403“ (Token ohne Recht „Checks“) Rückfall
# auf „gh run list“ / „gh run view“. Der Timeout gilt auch im Rückfall (Standard 1800 s).
# Rundenbremse (nur pr): Bei rotem Ergebnis zählt warte.sh die Läufe von abnahme.yml mit conclusion „failure“ auf dem
# Head-Branch des PRs (grüne dazwischen setzen nicht zurück). Ab 2 steht eine Meldung an die HQ in der Ausgabe.
set -uo pipefail

fehler() { printf 'warte.sh: %s\n' "$*" >&2; exit 2; }
MODUS="${1:-}"; ID="${2:-}"
case "$MODUS" in pr|run) ;; *) fehler "Aufruf: warte.sh pr <nr> | run <id> [--timeout <s>]" ;; esac
case "$ID" in ''|*[!0-9]*) fehler "$MODUS braucht eine numerische ID" ;; esac
shift 2
TIMEOUT=1800
while [ $# -gt 0 ]; do
  case "$1" in
    --timeout) TIMEOUT="${2:-}"; shift 2 2>/dev/null || shift $# ;;
    --timeout=*) TIMEOUT="${1#*=}"; shift ;;
    *) fehler "unbekanntes Argument: $1" ;;
  esac
done
case "$TIMEOUT" in ''|*[!0-9]*) fehler "--timeout braucht Sekunden (ganze Zahl)" ;; esac
command -v gh >/dev/null 2>&1 || fehler "gh fehlt"
command -v jq >/dev/null 2>&1 || fehler "jq fehlt"

FRIST=$(( $(date +%s) + TIMEOUT ))
T=$(mktemp -d "${TMPDIR:-/tmp}/warte.XXXXXX") || fehler "kein Temp-Verzeichnis"
trap 'rm -rf "$T"' EXIT
jetzt() { date +%s; }
abgelaufen() { [ "$(jetzt)" -ge "$FRIST" ]; }
# schlafen, aber nie über die Frist hinaus
schlafe() { local s="$1" rest=$((FRIST - $(jetzt))); [ "$rest" -ge "$s" ] || s=$rest; [ "$s" -le 0 ] || sleep "$s"; }
timeout_ende() { printf 'warte.sh: Timeout nach %s s (%s %s) – nicht grün, nicht rot.\n' "$TIMEOUT" "$MODUS" "$ID" >&2; exit 124; }

# mit_frist <befehl …>: im Hintergrund, stdout/stderr nach $T/out und $T/err; RC = Exit, 124 bei abgelaufener Frist
RC=0
mit_frist() {
  local pid; : > "$T/out"; : > "$T/err"
  "$@" >"$T/out" 2>"$T/err" </dev/null & pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    if abgelaufen; then kill "$pid" 2>/dev/null; sleep 0.2; kill -9 "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; RC=124; return 0; fi
    sleep 1
  done
  wait "$pid"; RC=$?; return 0
}
verboten() { grep -q 'HTTP 403' "$T/err" 2>/dev/null; }
zeige() { tail -n 6 "$T/out" 2>/dev/null; cat "$T/err" >&2 2>/dev/null; }

# ---- Rückfall: nur gh run list / gh run view ----
rueckfall_run() {   # Exit 0 grün, 1 rot, 124 Frist
  local s
  printf 'warte.sh: Rückfall auf gh run view (kein Zugriff auf Checks)\n' >&2
  while :; do
    s=$(gh run view "$ID" --json status,conclusion -q '.status + "/" + (.conclusion // "")' 2>"$T/err") || { cat "$T/err" >&2; return 1; }
    case "$s" in
      completed/success) printf 'Lauf %s: grün\n' "$ID"; return 0 ;;
      completed/*) printf 'Lauf %s: %s\n' "$ID" "${s#completed/}"; return 1 ;;
    esac
    abgelaufen && return 124
    schlafe 60   # PLUGIN-047: höchstens 60 Abfragen pro Stunde je Wartender
  done
}
rueckfall_pr() {    # Läufe des Head-Commits, je Workflow der neueste
  local j n offen rot
  printf 'warte.sh: Rückfall auf gh run list (kein Zugriff auf Checks)\n' >&2
  while :; do
    j=$(gh run list --branch "$BRANCH" --json databaseId,workflowName,status,conclusion,headSha -L 100 2>"$T/err") || { cat "$T/err" >&2; return 1; }
    j=$(jq -c --arg s "$OID" '[.[] | select(.headSha == $s)] | group_by(.workflowName) | map(.[0])' <<<"$j" 2>/dev/null) || j='[]'
    n=$(jq 'length' <<<"$j"); offen=$(jq '[.[] | select(.status != "completed")] | length' <<<"$j")
    rot=$(jq '[.[] | select(.status == "completed" and (.conclusion != "success" and .conclusion != "skipped" and .conclusion != "neutral"))] | length' <<<"$j")
    [ "$rot" = 0 ] || { printf 'PR %s: %s von %s Workflows rot\n' "$ID" "$rot" "$n"; return 1; }
    [ "$n" = 0 ] || [ "$offen" != 0 ] || { printf 'PR %s: %s Workflows grün\n' "$ID" "$n"; return 0; }
    abgelaufen && return 124
    schlafe 60   # PLUGIN-047: höchstens 60 Abfragen pro Stunde je Wartender
  done
}

ergebnis() {   # ergebnis <rc> <fallback-funktion>: setzt RC auf das Endergebnis
  local rc="$1" fb="$2"
  if [ "$rc" = 124 ]; then RC=124; return; fi
  if [ "$rc" != 0 ] && verboten; then "$fb"; RC=$?; return; fi
  RC=$rc
}

BRANCH=""; OID=""
if [ "$MODUS" = run ]; then
  mit_frist gh run watch "$ID" -i 60 --exit-status
  ergebnis "$RC" rueckfall_run
  [ "$RC" = 124 ] && timeout_ende
  [ "$RC" = 0 ] && { printf 'Lauf %s: grün\n' "$ID"; exit 0; }
  zeige; printf 'warte.sh: Lauf %s nicht grün (Exit %s)\n' "$ID" "$RC" >&2
  exit "$([ "$RC" -gt 0 ] && echo "$RC" || echo 1)"
fi

# ---- pr ----
INFO=$(gh pr view "$ID" --json headRefName,headRefOid -q '.headRefName + " " + .headRefOid' 2>"$T/err") || { cat "$T/err" >&2; fehler "PR $ID nicht lesbar"; }
BRANCH="${INFO%% *}"; OID="${INFO##* }"
[ -n "$BRANCH" ] || fehler "PR $ID ohne Head-Branch"
RC=1
while :; do
  mit_frist gh pr checks "$ID" --watch -i 60
  if [ "$RC" != 0 ] && [ "$RC" != 124 ] && grep -qi 'no checks reported' "$T/err" 2>/dev/null && ! abgelaufen; then schlafe 60; continue; fi
  break
done
ergebnis "$RC" rueckfall_pr
[ "$RC" = 124 ] && timeout_ende
if [ "$RC" = 0 ]; then printf 'PR %s: alle Checks grün\n' "$ID"; exit 0; fi
zeige
printf 'warte.sh: PR %s nicht grün (Exit %s)\n' "$ID" "$RC" >&2

# Rundenbremse: rote abnahme-Läufe auf dem Head-Branch zählen (nur Läufe, grüne dazwischen ändern nichts)
ROT=$(gh run list --workflow abnahme.yml --branch "$BRANCH" --json conclusion -L 100 -q '[.[] | select(.conclusion == "failure")] | length' 2>/dev/null) || ROT=0
case "$ROT" in ''|*[!0-9]*) ROT=0 ;; esac
if [ "$ROT" -ge 2 ]; then
  printf 'Rundenbremse: %s rote Abnahme-Läufe auf %s (PR %s) – an die HQ melden, keine weitere Sonnet-Runde; die HQ startet eine eigene Opus-Bau-Session.\n' "$ROT" "$BRANCH" "$ID"
fi
exit "$([ "$RC" -gt 0 ] && echo "$RC" || echo 1)"
