#!/usr/bin/env bash
# ruhe-wache.sh — UserPromptSubmit (MIGRATE-032, v4 P4): Kostenhinweis bei langer Pause und großem Kontext, plus Einmal-Marke
# für den HQ-Wechsel. Blockt nie und endet IMMER mit Exit 0, auch bei kaputter Eingabe oder kaputtem Transkript.
#  1. Hinweis (Einstellung ruhe_wache aus|warn, Standard warn; ein alter Wert „block“ gilt als warn): Nur bei einer Nachricht des
#     Menschen (origin.kind = human im Hook-Eingang, nie aus dem Text), Pause > 60 min UND Kontext > 150k: eine Zeile mit „/clear“ auf
#     stdout. Meldungen von Unter-Sessions, App-Ereignisse (side-sessions-event, task-notification, system-reminder): still.
#  2. Marke (nur in einer HQ = hq-*-Worktree mit HQ.md, unabhängig von der Herkunft): bei Kontext ≥ 240k oder bei Pause > 60 min und
#     Kontext > 150k legt der Hook .claude/state/hq-wechsel-marke an (Zeile 1 = Unix-Sekunden). Sie öffnet dem Skill hq-wechsel
#     (hq-wechsel-tor.sh) den Weg, auch wenn der Turn nicht vom Menschen kommt. Nie durch einen Symlink.
#  3. Ansage (PLUGIN-048): liegt in einer HQ eine gültige Marke (höchstens 2 h alt), bei einer Nachricht des Menschen und ruhe_wache
#     nicht aus eine Zeile „HQ-Wechsel fällig …“ auf stdout. Peer- und App-Turns bleiben still.
# Pause = Zeit seit dem Ende der letzten Antwort im Transkript, Kontext = deren usage (input + cache_read + cache_creation + output).
exec 2>/dev/null
command -v jq >/dev/null || exit 0
IN=$(cat 2>/dev/null)
P=$(jq -r '.cwd // empty' <<<"$IN" 2>/dev/null); [ -d "$P" ] || P="${CLAUDE_PROJECT_DIR:-$PWD}"
TOP=$(git -C "$P" rev-parse --show-toplevel 2>/dev/null) && P="$TOP"
T=$(jq -r '.transcript_path // empty' <<<"$IN" 2>/dev/null)
[ -n "$T" ] && [ -f "$T" ] || exit 0
HUMAN=$(jq -r 'if (.origin | type) == "object" and .origin.kind == "human" then "ja" else "nein" end' <<<"$IN" 2>/dev/null)

# Letzte Antwort der Hauptkette: „<Sekunden> <Kontext>“; kaputte Zeilen, fremde Typen und Müll in usage fallen still heraus.
LETZTE=$(tail -n 100 "$T" 2>/dev/null | jq -Rr 'fromjson? | select(type == "object" and .type == "assistant" and (.isSidechain | not))
  | (.message.usage // {}) as $u | select($u | type == "object")
  | [(try (.timestamp | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601) catch empty),
     (([$u.input_tokens, $u.cache_read_input_tokens, $u.cache_creation_input_tokens, $u.output_tokens] | map(numbers) | add) // 0)]
  | select(length == 2) | "\(.[0]) \(.[1])"' 2>/dev/null | tail -n 1)
ENDE=${LETZTE%% *}; KONTEXT=${LETZTE##* }
case "$ENDE$KONTEXT" in ''|*[!0-9]*) exit 0 ;; esac
JETZT=$(date +%s); [ "$ENDE" -le "$JETZT" ] || exit 0
PAUSE=$(( (JETZT - ENDE) / 60 ))
LANG_PAUSE=nein; { [ "$PAUSE" -gt 60 ] && [ "$KONTEXT" -gt 150000 ]; } && LANG_PAUSE=ja

# --- 2. Marke (nur HQ) ---
S="$P/.claude/state"; MK="$S/hq-wechsel-marke"
if { [ "$KONTEXT" -ge 240000 ] || [ "$LANG_PAUSE" = ja ]; } && [ -f "$P/HQ.md" ] && [ ! -L "$P/HQ.md" ]; then
  case "$(basename "$P")|$(git -C "$P" branch --show-current 2>/dev/null)" in hq-*|*"|hq-"*|*"/hq-"*)
    if [ ! -L "$P/.claude" ] && [ ! -L "$S" ] && [ ! -L "$MK" ] && mkdir -p "$S" 2>/dev/null; then
      printf '%s\n' "$JETZT" > "$MK.$$" 2>/dev/null && mv -f "$MK.$$" "$MK" 2>/dev/null; rm -f "$MK.$$" 2>/dev/null
    fi ;;
  esac
fi

[ "${CLAUDE_PLUGIN_OPTION_RUHE_WACHE:-warn}" = aus ] && exit 0
# --- 3. Ansage (PLUGIN-048): gültige Marke in einer HQ → eine Zeile, nur bei Nachricht des Menschen und nicht bei ruhe_wache=aus ---
if [ "$HUMAN" = ja ] && [ -f "$MK" ] && [ ! -L "$MK" ] && [ ! -L "$P/.claude" ] && [ ! -L "$S" ] && [ -f "$P/HQ.md" ] && [ ! -L "$P/HQ.md" ]; then
  case "$(basename "$P")|$(git -C "$P" branch --show-current 2>/dev/null)" in hq-*|*"|hq-"*|*"/hq-"*)
    MW=$(head -n 1 "$MK" 2>/dev/null | tr -d '[:space:]')
    case "$MW" in ''|*[!0-9]*) ;; *)
      [ "${#MW}" -le 12 ] && [ "$MW" -le "$JETZT" ] && [ $((JETZT - MW)) -le 7200 ] \
        && echo "🔁 HQ-Wechsel fällig: laufenden Schritt abschließen, HQ.md auf Stand bringen, dann Skill work-convention:hq-wechsel ausführen." ;;
    esac ;;
  esac
fi
# --- 1. Hinweis (nur Nachricht des Menschen) ---
if [ "$HUMAN" = ja ] && [ "$LANG_PAUSE" = ja ]; then
  echo "💤 Ruhe-Wache: $PAUSE min Pause, Kontext rund $((KONTEXT / 1000))k – der Cache ist kalt, jeder Turn schreibt ihn jetzt neu. Vorschlag: /clear (bei Themenwechsel) oder /compact; die HQ lädt HQ.md danach selbst neu. Ein Hinweis, kein Block."
fi
exit 0
