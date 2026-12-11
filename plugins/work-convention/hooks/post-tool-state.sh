#!/usr/bin/env bash
# post-tool-state.sh — PostToolUse + PostToolUseFailure (v3.0): Eskalationszähler.
# Ab 3 Fehlern in Folge kommt der Hinweis in Claudes Kontext; ab 4 blockt guards.sh weitere Bash-Befehle.
S="${CLAUDE_PROJECT_DIR:-$PWD}/.claude/state"; mkdir -p "$S" 2>/dev/null || exit 0
IN=$(cat 2>/dev/null)
FEHLER=$(jq -r 'if .hook_event_name == "PostToolUseFailure" or .tool_response.is_error == true or .tool_response.interrupted == true
  or ((.tool_response.exit_code // 0) | tostring) != "0" then 1 else 0 end' <<<"$IN" 2>/dev/null)
if [ "$FEHLER" != 1 ]; then
  [ -f "$S/escalation-counter.state" ] && rm -f "$S/escalation-counter.state" "$S/escalation-3fail.flag" "$S/solver-activated.flag"
  exit 0
fi
N=$(cat "$S/escalation-counter.state" 2>/dev/null); case "$N" in ''|*[!0-9]*) N=0 ;; esac
N=$((N + 1)); echo "$N" > "$S/escalation-counter.state"
if [ "$N" -ge 3 ] && [ ! -f "$S/escalation-3fail.flag" ]; then
  date -u +%FT%TZ > "$S/escalation-3fail.flag"
  jq -nc --arg e "$(jq -r '.hook_event_name // "PostToolUse"' <<<"$IN")" --arg n "$N" '{hookSpecificOutput: {hookEventName: $e,
    additionalContext: ("🚨 " + $n + " Fehler in Folge: Ursache diagnostizieren statt weiter probieren – Solver-Subagent aktivieren (ab dem 4. blockt Bash).")}}'
fi
exit 0
