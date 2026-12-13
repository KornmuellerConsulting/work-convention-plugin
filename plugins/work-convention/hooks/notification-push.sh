#!/usr/bin/env bash
# =============================================================================
# notification-push.sh — Notification + PreToolUse (MCP) (v2.2, v2.10.5 verzögert)
#
# Wartet eine Session auf ihren Menschen, geht ein Push aufs Handy des
# Operators (ntfy über notify.sh) – seit v2.10.5 (PLUGIN-039) erst, wenn sie
# nach push_nach_minuten (Plugin-Einstellung 0–120, Standard 5; PLUGIN-041,
# KCHQ-104) noch wartet. Höchstens 1 Push je Wartephase und Session.
# 0 = Rückfragen sofort (wie v2.2), App-Freigaben nach 1 min (sonst käme vor
# jedem MCP-Aufruf ein Push). Gemeldet werden nur echte Wartestellen:
# permission_prompt, elicitation_dialog, elicitation_url_dialog,
# agent_needs_input, Typ leer – nicht idle_prompt (fertige Session).
# Titel: „Claude wartet seit N min: <worktree> (<typ>)“, N = echte Wartezeit.
#
# Zustand je Session in .claude/state/warten-<session>/ (jede Datei atomar per mv):
#   notif           Rückfrage (Notification, nur die Wartestellen oben).
#                   Erledigt, sobald das Transkript nach ihr (+ WC_WARTEN_GNADE,
#                   Standard 10 s) wieder geschrieben wurde.
#   ids/<id>        offener MCP-/AskUserQuestion-Aufruf (PreToolUse). Die App
#                   fragt bei manchen MCP-Werkzeugen selbst um Freigabe, ohne
#                   Notification-Ereignis (MACP-007, 11.12.2026: 173 min im
#                   Bypass). Erledigt, sobald ein tool_result zur ID im
#                   Transkript steht – bei Subagenten in
#                   <transkript>/subagents/agent-<agent_id>.jsonl. *__build ist ausgenommen.
#   ids/<id>.gemeldet  schon gemeldet; nach 24 h ohne Ergebnis aufgeräumt.
#   Alte leere Ordner (> 24 h) räumt der Prüfer auf, höchstens 1× je Stunde,
#   nur per rmdir/rm -f und nie über Symlinks.
#   lock/           Sperre des einen Prüfers: PID-Datei + Herzschlag (mtime,
#                   alle ≤ 30 s erneuert). Verwaist, wenn die PID nicht lebt
#                   oder der Herzschlag älter als 90 s ist.
# Ist eine Rückfrage oder eine ID ≥ Wartezeit offen, geht ein Push; danach
# gilt alles, was bis dahin offen war, als gemeldet (neue Wartephase erst mit
# einem neuen Ereignis). Bei Fehlern der Dateioperationen: kurz warten, nach
# 3 Versuchen exit 0.
# Schweigt ohne jq, bei anderen Ereignissen, push_wenn_wartet = false,
# auth_success und ohne ntfy-Topic (notify.sh). Blockt nie (exit 0; in
# hooks.json zusätzlich „|| true“), schreibt nichts in den Kontext, erteilt nie etwas.
# =============================================================================
set -uo pipefail

case "${CLAUDE_PLUGIN_OPTION_PUSH_WENN_WARTET:-true}" in
  false|0|nein|no) exit 0 ;;
esac
command -v jq >/dev/null 2>&1 || exit 0

SELBST="${BASH_SOURCE[0]}"
SCRIPTS="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "$SELBST")/.." && pwd)}/scripts"
# Wartezeit: push_nach_minuten (ganze Zahl 0–120, sonst 5). WC_WARTEN_SEK nur für Tests.
MINUTEN="${CLAUDE_PLUGIN_OPTION_PUSH_NACH_MINUTEN:-5}"
MINUTEN="${MINUTEN%.0}"
case "$MINUTEN" in ''|*[!0-9]*) MINUTEN=5 ;; esac
MINUTEN=$((10#$MINUTEN)); [ "$MINUTEN" -gt 120 ] && MINUTEN=120
SOFORT=0; [ "$MINUTEN" -eq 0 ] && SOFORT=1
WARTEN_SEK=$((MINUTEN * 60)); [ "$WARTEN_SEK" -lt 60 ] && WARTEN_SEK=60
case "${WC_WARTEN_SEK:-}" in ''|*[!0-9]*) ;; *) WARTEN_SEK="$WC_WARTEN_SEK" ;; esac
GNADE="${WC_WARTEN_GNADE:-10}"
case "$GNADE" in ''|*[!0-9]*) GNADE=10 ;; esac
if [ "${1:-}" = "--wartezeit" ]; then echo "$WARTEN_SEK $SOFORT"; exit 0; fi   # für Tests
HERZ=30; VERWAIST=90

# GNU zuerst: unter Linux ist `stat -f` die Dateisystem-Abfrage und liefert Unsinn.
_mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0; }
_zeile() { sed -n "${2}p" "$1" 2>/dev/null; }
_schreib() { # <ziel> <zeilen…>: atomar (Tmp-Datei mit Punkt davor, dann mv)
  local ziel="$1" tmp; shift
  tmp="$(dirname "$ziel")/.$(basename "$ziel").$$"
  { printf '%s\n' "$@" > "$tmp"; } 2>/dev/null && mv -f "$tmp" "$ziel" 2>/dev/null && return 0
  rm -f "$tmp" 2>/dev/null; return 1
}

# --- Prüfer (abgekoppelt, hält lock/) ---------------------------------------------
_id_ok() { case "$1" in ""|*[!A-Za-z0-9_-]*) return 1 ;; esac; [ "${#1}" -le 200 ]; }
_pid_ok() { case "$1" in ""|*[!0-9]*|0*) return 1 ;; esac; [ "${#1}" -le 10 ]; }
_zeit_ok() { case "$1" in ""|*[!0-9]*|0?*) return 1 ;; esac; [ "${#1}" -le 10 ]; }
if [ "${1:-}" = "--pruefen" ]; then
  D="$2"; LOCK="$D/lock"; FEHLER=0; FERTIG=" "; NOTIF_TOT=""
  { [ -L "$D" ] || [ -L "$D/ids" ] || [ -L "$LOCK" ]; } && exit 0      # nie über Symlinks arbeiten
  { printf '%s\n' "$$" > "$LOCK/pid"; } 2>/dev/null || exit 0
  _meins() { [ "$(head -1 "$LOCK/pid" 2>/dev/null)" = "$$" ]; }
  _frei() { _meins && { rm -f "$LOCK/pid"; rmdir "$LOCK"; } 2>/dev/null; }
  _fehler() { FEHLER=$((FEHLER + 1)); [ "$FEHLER" -ge 3 ] && exit 0; sleep 1; }
  # Eine Einstufung für Hauptschleife und Neustart-Prüfung: aktiv ist eine
  # Rückfrage mit gültiger Zeit, die nicht schon als erledigt galt, und eine
  # ID-Datei mit gültigem Namen und gültiger Zeit, ohne Ergebnis, nicht gemeldet.
  _aktiv() {
    local f="$1" n t
    [ -f "$f" ] || return 1
    t="$(_zeile "$f" 1)"; _zeit_ok "$t" || return 1
    if [ "$f" = "$D/notif" ]; then [ "$t" != "$NOTIF_TOT" ]; return; fi
    n="$(basename "$f")"
    case "$n" in *.gemeldet) return 1 ;; esac
    _id_ok "$n" || return 1
    case "$FERTIG" in *" $n "*) return 1 ;; esac
    return 0
  }
  _neues_da() {
    _aktiv "$D/notif" && return 0
    local f; for f in "$D"/ids/*; do _aktiv "$f" && return 0; done
    return 1
  }
  # Alte Zustands-Ordner (> 24 h, ohne Einträge) aufräumen: hier im abgekoppelten
  # Prüfer statt im Hook, höchstens 1× je Stunde, ein find, nur rmdir/rm -f.
  _aufraeumen() {
    local st stamp alt
    st="$(dirname "$D")"; stamp="$st/.warten-aufgeraeumt"
    [ -L "$st" ] || [ -L "$stamp" ] && return 0
    [ -f "$stamp" ] && [ $(( $(date +%s) - $(_mtime "$stamp") )) -lt 3600 ] && return 0
    touch "$stamp" 2>/dev/null || return 0
    find "$D/ids" -maxdepth 1 -type f -name '*.gemeldet' -mmin +1440 -exec rm -f {} + 2>/dev/null
    # NUL-getrennt: auch ein Zeilenumbruch im Namen ergibt keinen fremden (relativen) Pfad.
    find "$st" -maxdepth 1 -type d -name 'warten-*' -mmin +1440 -print0 2>/dev/null | while IFS= read -r -d '' alt; do
      case "$alt" in "$st"/warten-*) ;; *) continue ;; esac
      [ "$alt" = "$D" ] || [ -L "$alt" ] || [ -L "$alt/ids" ] && continue
      [ -e "$alt/notif" ] || [ -e "$alt/lock" ] && continue
      find "$alt/ids" -maxdepth 1 -type f -name '*.gemeldet' -mmin +1440 -exec rm -f {} + 2>/dev/null
      { [ ! -e "$alt/ids" ] || rmdir "$alt/ids"; } 2>/dev/null || continue
      rm -f "$alt/transkript" 2>/dev/null; rmdir "$alt" 2>/dev/null
    done
  }
  trap _frei EXIT
  _aufraeumen
  while :; do
    # Gehört die Sperre noch uns? (Nach Ruhezustand > 90 s kann ein anderer übernommen haben.)
    _meins || { trap - EXIT; exit 0; }
    if [ -d "$LOCK" ]; then touch "$LOCK" 2>/dev/null || { _fehler; continue; }   # Herzschlag
    else trap - EXIT; exit 0; fi
    TR="$(head -1 "$D/transkript" 2>/dev/null)"
    JETZT=$(date +%s)
    # Fremdes aufräumen; alle gültigen IDs (offen und gemeldet) mit Ergebnis suchen: ein awk-Lauf.
    IDS=""; AGS=""
    for f in "$D"/ids/*; do
      [ -e "$f" ] || continue
      n="$(basename "$f")"; n="${n%.gemeldet}"
      if [ ! -f "$f" ] || ! _id_ok "$n"; then rm -f "$f" 2>/dev/null; continue; fi   # nie rm -rf (Symlinks)
      IDS="$IDS $n"
      ag="$(_zeile "$f" 2)"; _id_ok "$ag" && AGS="$AGS $ag"
    done
    FERTIG=" "
    if [ -n "$IDS" ] && [ -f "$TR" ]; then
      set -- "$TR"
      for ag in $(printf '%s\n' $AGS | sort -u); do
        [ -f "${TR%.jsonl}/subagents/agent-$ag.jsonl" ] && set -- "$@" "${TR%.jsonl}/subagents/agent-$ag.jsonl"
      done
      # Erledigt (PLUGIN-046): tool_result zur ID – auch zur ID ohne Suffix „_<klein>“ (Desktop-Werkzeuge wie
      # SendMessage rufen das MCP-Werkzeug mit <id>_desktop, das Ergebnis steht unter <id>) – oder ein
      # PostToolUse-/PostToolUseFailure-Anhang mit "toolUseID" zur ID bzw. Basis-ID.
      FERTIG=" $(awk -v ids="$IDS" 'BEGIN { n = split(ids, a, " "); for (i = 1; i <= n; i++) { b[i] = a[i]; sub(/_[a-z]+$/, "", b[i]) } }
        function treffer(feld, i) { return index($0, "\"" feld "\":\"" a[i] "\"") || (b[i] != a[i] && index($0, "\"" feld "\":\"" b[i] "\"")) }
        index($0, "\"type\":\"tool_result\"") { for (i = 1; i <= n; i++) if (!(a[i] in f) && treffer("tool_use_id", i)) { f[a[i]] = 1; print a[i] } }
        index($0, "\"hookEvent\":\"PostToolUse") { for (i = 1; i <= n; i++) if (!(a[i] in f) && treffer("toolUseID", i)) { f[a[i]] = 1; print a[i] } }' "$@" 2>/dev/null | tr '\n' ' ')"
    fi
    # Rückfrage erledigt, wenn das Transkript nach ihr weitergeschrieben wurde.
    if [ -f "$D/notif" ]; then
      T0="$(_zeile "$D/notif" 1)"
      if ! _zeit_ok "$T0"; then rm -f "$D/notif" 2>/dev/null
      elif [ -f "$TR" ] && [ "$(_mtime "$TR")" -gt $(( T0 + GNADE )) ]; then
        NOTIF_TOT="$T0"; rm -f "$D/notif" 2>/dev/null
      fi
    fi
    # Erledigte IDs und ungültige Zeiten aufräumen (scheitert rm, stuft _aktiv sie trotzdem als inaktiv ein).
    for f in "$D"/ids/*; do
      [ -f "$f" ] || continue
      n="$(basename "$f")"
      case "$FERTIG" in *" ${n%.gemeldet} "*) rm -f "$f" 2>/dev/null; continue ;; esac
      case "$n" in *.gemeldet) continue ;; esac
      T0="$(_zeile "$f" 1)"
      if ! _zeit_ok "$T0" || [ $(( JETZT - T0 )) -gt $(( WARTEN_SEK + 3600 )) ]; then rm -f "$f" 2>/dev/null; fi   # zu alt: still
    done
    if [ -f "$D/notif" ]; then T0="$(_zeile "$D/notif" 1)"
      _zeit_ok "$T0" && [ $(( JETZT - T0 )) -gt $(( WARTEN_SEK + 3600 )) ] && rm -f "$D/notif" 2>/dev/null
    fi
    # Aktive Einträge sammeln, frühesten Zeitpunkt merken.
    FRUEH=""; TITEL=""; MSG=""; AKTIV=()
    for f in "$D/notif" "$D"/ids/*; do
      _aktiv "$f" || continue
      AKTIV+=("$f"); T0="$(_zeile "$f" 1)"
      if [ -z "$FRUEH" ] || [ "$T0" -lt "$FRUEH" ]; then
        FRUEH="$T0"
        if [ "$f" = "$D/notif" ]; then TITEL="$(_zeile "$f" 2)"; MSG="$(_zeile "$f" 3)"
        else TITEL="$(_zeile "$f" 3)"; MSG="$(_zeile "$f" 4)"; fi
      fi
    done
    if [ "${#AKTIV[@]}" -eq 0 ]; then
      _frei
      # Kam beim Freigeben noch ein Ereignis, das uns für lebend hielt? Dann weiter –
      # aber gezählt, damit nichts ohne Pause kreist.
      if _neues_da && mkdir "$LOCK" 2>/dev/null; then
        { printf '%s\n' "$$" > "$LOCK/pid"; } 2>/dev/null || exit 0
        continue
      fi
      trap - EXIT; exit 0
    fi
    REST=$(( FRUEH + WARTEN_SEK - JETZT ))
    if [ "$REST" -gt 0 ]; then
      [ "$REST" -gt "$HERZ" ] && REST=$HERZ
      sleep "$REST"; continue
    fi
    # Fällig. Erst übernehmen (mv ist atomar: von zwei Prüfern bekommt jeden
    # Eintrag nur einer), dann pushen – und nur, wenn wir etwas bekommen haben.
    GEHOLT=0; KLEMMT=0
    for f in "${AKTIV[@]}"; do
      if [ "$f" = "$D/notif" ]; then
        if mv "$f" "$D/.notif.claim.$$" 2>/dev/null; then GEHOLT=1; rm -f "$D/.notif.claim.$$"; fi
      else
        mv "$f" "$f.gemeldet" 2>/dev/null && GEHOLT=1
      fi
      [ -e "$f" ] && [ "$f" != "$D/notif" ] && KLEMMT=1   # ID ließ sich nicht übernehmen
    done
    if [ "$GEHOLT" -eq 1 ]; then
      MIN=$(( (JETZT - FRUEH) / 60 ))
      bash "$SCRIPTS/notify.sh" warten "Claude wartet seit $MIN min: $TITEL" "$MSG" --no-rate-limit >/dev/null 2>&1 || true
    fi
    if [ "$KLEMMT" -eq 1 ] || [ "$GEHOLT" -eq 0 ]; then _fehler; else FEHLER=0; fi
  done
fi

# --- Ereignis -----------------------------------------------------------------
INPUT=$(cat 2>/dev/null || echo '{}')
# Ein jq-Lauf; Steuerzeichen raus (keine Zeilen- oder Header-Verschiebung).
FELDER="$(printf '%s' "$INPUT" | jq -r '[.hook_event_name, .session_id, .transcript_path, .cwd, .tool_name,
  .tool_use_id, .agent_id, .notification_type, .message]
  | map(if . == null then "" else tostring end | gsub("[\u0000-\u001f\u007f]"; "")) | .[]' 2>/dev/null)" || exit 0
{ IFS= read -r EVENT; IFS= read -r SID; IFS= read -r TR; IFS= read -r CWD; IFS= read -r TOOL
  IFS= read -r ID; IFS= read -r AGENT; IFS= read -r TYP; IFS= read -r MSG; } <<<"$FELDER"

case "$EVENT" in PreToolUse|Notification) ;; *) exit 0 ;; esac
PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
# Worktree-Name (cwd, z. B. farb-007-…) sagt mehr als der Haupt-Checkout.
PROJEKT=$(basename "${CWD:-$PROJECT_DIR}")
TITEL="$PROJEKT"
case "$SID" in ""|*[!A-Za-z0-9_-]*) SID="ohne-id" ;; esac
D="$PROJECT_DIR/.claude/state/warten-$SID"
{ [ -L "$PROJECT_DIR/.claude/state" ] || [ -L "$D" ] || [ -L "$D/ids" ] || [ -L "$D/lock" ]; } && exit 0   # nie über Symlinks schreiben
JETZT=$(date +%s)

if [ "$EVENT" = "PreToolUse" ]; then
  case "$TOOL" in mcp__*|AskUserQuestion) ;; *) exit 0 ;; esac
  case "$TOOL" in *__build) exit 0 ;; esac
  _id_ok "$ID" || exit 0                        # nur [A-Za-z0-9_-], höchstens 200 Zeichen
  _id_ok "$AGENT" || AGENT=""
  if [ "$TOOL" = "AskUserQuestion" ]; then MSG="AskUserQuestion wartet auf deine Antwort"
  else MSG="${TOOL#mcp__} läuft ohne Ergebnis – Freigabe in der App nötig?"; fi
  mkdir -p "$D/ids" 2>/dev/null || exit 0
  _schreib "$D/ids/$ID" "$JETZT" "$AGENT" "$TITEL" "$MSG" || exit 0
else
  # Nur echte Wartestellen (PLUGIN-041): nicht idle_prompt, auth_success usw.
  case "$TYP" in ""|permission_prompt|elicitation_dialog|elicitation_url_dialog|agent_needs_input) ;; *) exit 0 ;; esac
  [ -n "$TYP" ] && TITEL="$TITEL ($TYP)"
  [ -n "$MSG" ] || MSG="Claude wartet auf dich"
  if [ "$SOFORT" -eq 1 ]; then   # push_nach_minuten = 0: Rückfrage sofort (wie v2.2, mit 5-min-Dedup in notify.sh)
    bash "$SCRIPTS/notify.sh" warten "Claude wartet: $TITEL" "$MSG" >/dev/null 2>&1 || true
    exit 0
  fi
  mkdir -p "$D/ids" 2>/dev/null || exit 0
  _schreib "$D/notif" "$JETZT" "$TITEL" "$MSG" || exit 0
fi
_schreib "$D/transkript" "$TR" || exit 0
# Prüfer nur mit der Sperre starten. Lebt ihr Halter (PID läuft, Herzschlag
# jünger als 90 s; ohne PID: im Aufbau, 5 s), übernimmt er die neuen Einträge.
LOCK="$D/lock"; UEB="$D/lock.uebernahme"
_lebt() { # Halter der Sperre lebt? (PID läuft und Herzschlag < 90 s; ohne PID: 5 s im Aufbau)
  local pid alt
  pid="$(head -1 "$LOCK/pid" 2>/dev/null)"; alt=$(( $(date +%s) - $(_mtime "$LOCK") ))
  if [ -z "$pid" ]; then [ "$alt" -lt 5 ]; return; fi        # ohne PID: im Aufbau
  _pid_ok "$pid" && kill -0 "$pid" 2>/dev/null && [ "$alt" -lt "$VERWAIST" ]   # PID 0/ungültig = tot
}
if ! mkdir "$LOCK" 2>/dev/null; then
  _lebt && exit 0
  # Verwaist: übernehmen darf nur, wer die Übernahme-Sperre bekommt (mkdir, atomar).
  # Eine liegengebliebene Übernahme-Sperre (> 10 s) wird zuerst beiseite geräumt.
  if ! mkdir "$UEB" 2>/dev/null; then
    UPID="$(head -1 "$UEB/pid" 2>/dev/null)"; UALT=$(( JETZT - $(_mtime "$UEB") ))
    if [ -z "$UPID" ]; then
      [ "$UALT" -gt 2 ] || exit 0                                          # ohne PID: im Aufbau
    else
      # Ein anderer übernimmt gerade – aber höchstens 10 s lang (SIGKILL + PID-Wiederverwendung).
      _pid_ok "$UPID" && kill -0 "$UPID" 2>/dev/null && [ "$UALT" -le 10 ] && exit 0
    fi
    mv "$UEB" "$UEB.alt.$$" 2>/dev/null && rm -rf "$UEB.alt.$$" 2>/dev/null
    mkdir "$UEB" 2>/dev/null || exit 0
  fi
  { printf '%s\n' "$$" > "$UEB/pid"; } 2>/dev/null
  trap '{ rm -f "$UEB/pid"; rmdir "$UEB"; } 2>/dev/null' EXIT
  # Unter der Übernahme-Sperre neu prüfen: Hat ein anderer schon übernommen?
  if ! mkdir "$LOCK" 2>/dev/null; then
    _lebt && exit 0
    mv "$LOCK" "$LOCK.alt.$$" 2>/dev/null && rm -rf "$LOCK.alt.$$" 2>/dev/null
    mkdir "$LOCK" 2>/dev/null || exit 0
  fi
fi

# Abkoppeln: eigene Prozessgruppe (set -m), damit das Ende oder Abbrechen des
# Hooks den Prüfer nicht mitnimmt. Ohne perl und ohne Warten (Runde 4: das
# Ereignis soll im Takt jedes MCP-Aufrufs schnell bleiben). PID sofort in die Sperre.
exec 2>/dev/null   # set -m meldet selten „child setpgid … Operation not permitted“ – der Hook schweigt
set -m
nohup bash "$SELBST" --pruefen "$D" </dev/null >/dev/null 2>&1 &
P=$!
set +m
# Klammer: bash meldet den Fehler von „> datei“ sonst, bevor 2>/dev/null greift.
[ -f "$LOCK/pid" ] || { printf '%s\n' "$P" > "$LOCK/pid"; } 2>/dev/null
exit 0
