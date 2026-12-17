#!/usr/bin/env bash
# post-tool-state.sh — PostToolUse + PostToolUseFailure (v3.0): Eskalationszähler.
# Ab 3 Fehlern in Folge kommt der Hinweis in Claudes Kontext; ab 4 blockt guards.sh weitere Bash-Befehle.
# Je Session (session_id): parallele Sessions im selben Projekt zählen getrennt. Das Solver-Flag <sid>.solver legt
# guards.sh beim Aktivierungsbefehl der Session an; nur ihr eigener Erfolg löscht es.
S="${CLAUDE_PROJECT_DIR:-$PWD}/.claude/state"; E="$S/eskalation"
[ -L "${CLAUDE_PROJECT_DIR:-$PWD}/.claude" ] || [ -L "$S" ] || [ -L "$E" ] && exit 0   # Zustand nie über einen Symlink schreiben
mkdir -p "$E" 2>/dev/null || exit 0
IN=$(cat 2>/dev/null)
SID=$(jq -r '.session_id // empty' <<<"$IN" 2>/dev/null); case "$SID" in ''|*[!A-Za-z0-9_-]*) SID=ohne-id ;; esac
C="$E/$SID.zaehler"
FEHLER=$(jq -r 'if .hook_event_name == "PostToolUseFailure" or .tool_response.is_error == true or .tool_response.interrupted == true
  or ((.tool_response.exit_code // 0) | tostring) != "0" then 1 else 0 end' <<<"$IN" 2>/dev/null)
# Ablehnung durch eine PreToolUse-Wache (guards.sh, Exit 2) ist kein Fehlschlag des Befehls: Zähler unverändert (v4 P3)
[ "$(jq -r 'if .hook_event_name == "PostToolUseFailure" and ((.error // "") | test("^(Hook )?PreToolUse")) then 1 else 0 end' <<<"$IN" 2>/dev/null)" = 1 ] && exit 0
if [ "$FEHLER" != 1 ]; then
  { [ -f "$C" ] || [ -L "$C" ]; } && rm -f "$C" "$E/$SID.3fail" "$E/$SID.solver"   # rm entfernt nur den Link, nie das Ziel
  exit 0
fi
[ -L "$C" ] || [ -L "$E/$SID.3fail" ] && exit 0   # Zustandsdateien nie über einen Symlink lesen oder schreiben
N=$(cat "$C" 2>/dev/null); case "$N" in ''|*[!0-9]*) N=0 ;; esac
N=$((N + 1)); echo "$N" > "$C"
if [ "$N" -ge 3 ] && [ ! -f "$E/$SID.3fail" ]; then
  date -u +%FT%TZ > "$E/$SID.3fail"
  jq -nc --arg e "$(jq -r '.hook_event_name // "PostToolUse"' <<<"$IN")" --arg n "$N" '{hookSpecificOutput: {hookEventName: $e,
    additionalContext: ("🚨 " + $n + " Fehler in Folge: Ursache diagnostizieren statt weiter probieren – Solver-Subagent aktivieren (ab dem 4. blockt Bash).")}}'
fi
exit 0
