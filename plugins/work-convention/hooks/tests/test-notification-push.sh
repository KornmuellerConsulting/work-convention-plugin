#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1111,SC1078,SC2115  # Testtexte aus v2.10.x unverändert übernommen (Fakes, Zitate in Erwartungen)
# Tests von notification-push.sh und notify-ntfy.sh aus v2.10.5 (PR #36, PLUGIN-039/041), in v3 unverändert
# übernommen; angepasst ist nur der Aufruf aus hooks.json (v3: ohne starter.sh). Lauf: bash plugins/work-convention/hooks/tests/test-notification-push.sh
# =============================================================================
# test-runner.sh — Tests für alle Hooks
# v2.0: Suite gegen die konsolidierten Dispatcher (pre-bash-guards,
#       pre-edit-guards, post-tool-state) plus ensure-git-hooks.
#       PreToolUse-Blocks geben exit 2 zurück (Claude-Code-Convention) —
#       inklusive Eskalations-Hard-Block, der bis v1.3 fälschlich exit 1 gab.
# v2.1: dazu statusline.sh (Fixtures: voll / ohne rate_limits / null /
#       kaputt / leer / Injection), session-start-check-update.sh (Stub-claude
#       im PATH, eigenes HOME-Fixture — Throttle, off-Gates, Source-Checkout,
#       Lock) und session-start-compact-anchor.sh (source-Gate, Anker-Inhalt).
#
# Test-Patterns für Secret-Hooks werden zur Laufzeit aus Fragmenten
# zusammengebaut, damit pre-edit-guards dieses File selbst nicht blockt.
# =============================================================================
set -uo pipefail

VERBOSE=0
TARGET=""
while [ $# -gt 0 ]; do
  case "$1" in
    --verbose|-v) VERBOSE=1; shift ;;
    --help) echo "Usage: test-runner.sh [--verbose] [filter]"; exit 0 ;;
    *) TARGET="$1"; shift ;;
  esac
done

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# Abnahme b232e67: Der Runner darf im Repo, aus dem er läuft, nichts ändern (Dateien, Index, Branches).
_aufrufer() { git -C "$HOOK_DIR" status --porcelain --untracked-files=all 2>/dev/null; git -C "$HOOK_DIR" for-each-ref --format='%(refname) %(objectname)' refs/heads 2>/dev/null; }
_AUFRUFER_VOR="$(_aufrufer)"
PLUGIN_DIR="$(cd "$HOOK_DIR/.." && pwd)"
PASS=0; FAIL=0
# v2.9.1: alle mktemp-Ordner dieses Laufs unter einem Lauf-Ordner, der am Ende weg ist
# (vorher blieben je Lauf Dutzende tmp.*-Ordner liegen; auch Merker der Hooks landen hier).
_LAUF_TMP="$(mktemp -d "${TMPDIR:-/tmp}/wc-tests.XXXXXX")"
export TMPDIR="$_LAUF_TMP"
trap 'rm -rf "$_LAUF_TMP"' EXIT

# Secret-like patterns aus Fragmenten — keines matcht alleine einen Hook-Pattern.
ANTHROPIC_HEAD="s""k-"
ANTHROPIC_BODY="ant-api03-$(printf 'A%.0s' {1..40})"
ANTHROPIC_FAKE="${ANTHROPIC_HEAD}${ANTHROPIC_BODY}"

SLACK_HEAD="xo""xb-"
SLACK_NUM="1234567890"
SLACK_TAIL="-abcdefghijklmnopqrstuvwxyz1234"
SLACK_FAKE="${SLACK_HEAD}${SLACK_NUM}${SLACK_TAIL}"

GH_HEAD="gh""p_"
GH_TAIL="$(printf 'a%.0s' {1..36})"
GH_FAKE="${GH_HEAD}${GH_TAIL}"

skip() { [ -n "$TARGET" ] && [[ "$1" != *"$TARGET"* ]]; }

report() {
  local name="$1" expected="$2" actual="$3"
  if [ "$actual" = "$expected" ]; then
    echo "  ✅ $name"; PASS=$((PASS+1))
  else
    echo "  ❌ $name (expected $expected, got $actual)"; FAIL=$((FAIL+1))
  fi
}

# Hook mit stdin-JSON ausführen; Env-Overrides als VAR=val-Paare nach dem JSON.
run_test_stdin() {
  local name="$1" expected_exit="$2" hook="$3" json="$4"
  shift 4
  skip "$name" && return 0
  local actual
  if [ "$VERBOSE" -eq 1 ]; then
    echo "$json" | env "$@" bash "$hook"; actual=$?
  else
    echo "$json" | env "$@" bash "$hook" >/dev/null 2>&1; actual=$?
  fi
  report "$name" "$expected_exit" "$actual"
}

run_test_args() {
  local name="$1" expected_exit="$2"
  shift 2
  skip "$name" && return 0
  local actual
  if [ "$VERBOSE" -eq 1 ]; then "$@"; actual=$?
  else "$@" >/dev/null 2>&1; actual=$?; fi
  report "$name" "$expected_exit" "$actual"
}

emit_cmd_json()      { printf '{"tool_input":{"command":"%s"}}' "$1"; }
emit_filepath_json() { printf '{"tool_input":{"file_path":"%s"}}' "$1"; }
emit_newstr_json()   { jq -n --arg fp "${2:-/tmp/x.ts}" --arg ns "$1" '{tool_name:"Edit", tool_input:{file_path:$fp, new_string:$ns}}'; }
emit_content_json()  { jq -n --arg fp "${2:-/tmp/x.ts}" --arg c "$1" '{tool_name:"Write", tool_input:{file_path:$fp, content:$c}}'; }
emit_edit_json() {
  jq -n --arg fp "$1" --arg old "$2" --arg new "$3" \
    '{tool_name:"Edit", tool_input:{file_path:$fp, old_string:$old, new_string:$new}}'
}
emit_write_json() {
  jq -n --arg fp "$1" --arg content "$2" \
    '{tool_name:"Write", tool_input:{file_path:$fp, content:$content}}'
}

V22="$(mktemp -d)"
echo "═══ notification-push (v2.10.5) ═══"
# ntfy ohne Topic -> exit 1 (kein Netz noetig); Notification-Hook blockt nie
run_test_args "v2.2 notify-ntfy: ohne Topic kein Versand (exit 1)" 1 env -u NTFY_TOPIC_JUSTIN -u NTFY_TOPIC_PATRICK bash "$PLUGIN_DIR/scripts/notify-ntfy.sh" 3 t b
run_test_stdin "v2.2 notification-push: abgeschaltet -> exit 0" 0 "$HOOK_DIR/notification-push.sh" '{"message":"x"}' CLAUDE_PLUGIN_OPTION_PUSH_WENN_WARTET=false CLAUDE_PROJECT_DIR="$V22"
run_test_stdin "v2.2 notification-push: ohne Topics -> exit 0 (blockt nie)" 0 "$HOOK_DIR/notification-push.sh" '{"hook_event_name":"Notification","message":"x","notification_type":"permission_prompt"}' -u NTFY_TOPIC_JUSTIN -u NTFY_TOPIC_PATRICK -u CLAUDE_PLUGIN_OPTION_NTFY_TOPIC_JUSTIN -u CLAUDE_PLUGIN_OPTION_NTFY_TOPIC_PATRICK CLAUDE_PROJECT_DIR="$V22" CLAUDE_PLUGIN_ROOT="$PLUGIN_DIR" WC_WARTEN_SEK=0
# v2.10.5 (PLUGIN-039): Push erst, wenn die Session nach der Wartezeit noch wartet.
# Trockenlauf: notify.sh ist ein Stub, der nur mitschreibt (kein Versand).
W39="$(mktemp -d)"; mkdir -p "$W39/root/scripts"
printf '#!/usr/bin/env bash\nprintf "%%s|%%s|%%s\\n" "$1" "$2" "$3" >> "$W39_LOG"\n' > "$W39/root/scripts/notify.sh"
_w39() { # <fall> <json> → Hook für Projekt $W39/<fall>, Transkript $W39/<fall>/t.jsonl
  printf '%s' "$2" | env -u CLAUDE_PLUGIN_OPTION_PUSH_NACH_MINUTEN CLAUDE_PROJECT_DIR="$W39/$1" CLAUDE_PLUGIN_ROOT="$W39/root" W39_LOG="$W39/$1/push.log" \
    WC_WARTEN_SEK="${_W39_SEK:-10}" WC_WARTEN_GNADE=0 bash "$HOOK_DIR/notification-push.sh" >/dev/null 2>&1
}
_w39n() { # Notification-Ereignis
  mkdir -p "$W39/$1"; [ -f "$W39/$1/t.jsonl" ] || { : > "$W39/$1/t.jsonl"; touch -t 202001010000 "$W39/$1/t.jsonl"; }
  _w39 "$1" "$(printf '{"hook_event_name":"Notification","session_id":"s-%s","cwd":"/x/wt-%s","transcript_path":"%s","notification_type":"%s","message":"Claude needs your permission"}' "$1" "$1" "$W39/$1/t.jsonl" "$2")"
}
_w39t() { # PreToolUse <fall> <tool> <id>; data-flow-record nennt die ID schon beim Start
  mkdir -p "$W39/$1"; printf '{"type":"data-flow-records","records":[{"tool_name":"%s","tool_use_id":"%s"}]}\n' "$2" "$3" >> "$W39/$1/t.jsonl"
  _w39 "$1" "$(printf '{"hook_event_name":"PreToolUse","session_id":"s-%s","cwd":"/x/wt-%s","transcript_path":"%s","tool_name":"%s","tool_use_id":"%s","tool_input":{}}' "$1" "$1" "$W39/$1/t.jsonl" "$2" "$3")"
}
_w39r() { printf '{"type":"user","message":{"content":[{"tool_use_id":"%s","type":"tool_result","content":"ok"}]}}\n' "$2" >> "$W39/$1/t.jsonl"; }
_w39n offen permission_prompt
_w39n doppelt permission_prompt
_w39n erteilt permission_prompt
_w39n auth auth_success
_w39n leerlauf idle_prompt                                   # PLUGIN-041: fertige Session ist keine Wartestelle
mkdir -p "$W39/sofort"; : > "$W39/sofort/t.jsonl"
printf '{"hook_event_name":"Notification","session_id":"s-sofort","cwd":"/x/wt-sofort","transcript_path":"%s","notification_type":"permission_prompt","message":"Claude needs your permission"}' "$W39/sofort/t.jsonl" \
  | env CLAUDE_PLUGIN_OPTION_PUSH_NACH_MINUTEN=0 CLAUDE_PROJECT_DIR="$W39/sofort" CLAUDE_PLUGIN_ROOT="$W39/root" W39_LOG="$W39/sofort/push.log" \
    bash "$HOOK_DIR/notification-push.sh" >/dev/null 2>&1
_w39t mcpoffen mcp__Claude_Browser__preview_start toolu_A1
_w39t mcperledigt mcp__Claude_Browser__preview_start toolu_B1
_w39t frage AskUserQuestion toolu_F1
_w39t bash Bash toolu_C1
_w39t build mcp__Claude_Code_iOS_Simulator__build toolu_D1
_w39t neu mcp__ccd_session_mgmt__list_sessions toolu_E1
# Subagent: Ergebnis steht nur in <transkript>/subagents/agent-<id>.jsonl (Abnahme #36, MUSS 1)
_w39s() { # PreToolUse im Subagenten: Haupt-transcript_path, agent_id gesetzt
  mkdir -p "$W39/$1"; : >> "$W39/$1/t.jsonl"
  _w39 "$1" "$(printf '{"hook_event_name":"PreToolUse","session_id":"s-%s","cwd":"/x/wt-%s","transcript_path":"%s","tool_name":"%s","tool_use_id":"%s","agent_id":"%s","tool_input":{}}' "$1" "$1" "$W39/$1/t.jsonl" "$2" "$3" "$4")"
}
_w39s subfertig mcp__claude_ai_Docs__read_resource toolu_S1 a1b2c3
mkdir -p "$W39/subfertig/t/subagents"; printf '{"type":"user","message":{"content":[{"tool_use_id":"toolu_S1","type":"tool_result","content":"ok"}]}}\n' > "$W39/subfertig/t/subagents/agent-a1b2c3.jsonl"
_w39s suboffen mcp__claude_ai_Docs__read_resource toolu_S2 a1b2c3
# 6 parallele Ereignisse einer Session (MUSS 2): eine Sperre, ein Prüfer, ein Push
mkdir -p "$W39/parallel"; : > "$W39/parallel/t.jsonl"
for _i in 1 2 3 4 5 6; do _w39t parallel mcp__Claude_Browser__preview_start "toolu_P$_i" & done; wait
# Zwei parallele Aufrufe: der erste hängt, der zweite wird fertig -> trotzdem Push
_w39t zwei mcp__Claude_Browser__preview_start toolu_Z1
_w39t zwei mcp__ccd_session_mgmt__list_sessions toolu_Z2
_w39r zwei toolu_Z2
# Verwaiste Sperre mit wiederverwendeter PID (lebt, ist aber kein Prüfer): startet trotzdem
mkdir -p "$W39/verwaist/.claude/state/warten-s-verwaist/lock"; echo $$ > "$W39/verwaist/.claude/state/warten-s-verwaist/lock/pid"; touch -t 202001010000 "$W39/verwaist/.claude/state/warten-s-verwaist/lock"
_w39t verwaist mcp__Claude_Browser__preview_start toolu_V1
# Ohne jq, fremdes Ereignis, leere/kaputte Eingabe: exit 0, kein Marker
mkdir -p "$W39/ohnejq" "$W39/fremd" "$W39/leer"
printf '{"hook_event_name":"PreToolUse","session_id":"s-ohnejq","tool_name":"mcp__x__y","tool_use_id":"toolu_J1"}' \
  | env PATH=/nonexistent CLAUDE_PROJECT_DIR="$W39/ohnejq" CLAUDE_PLUGIN_ROOT="$W39/root" /bin/bash "$HOOK_DIR/notification-push.sh" >/dev/null 2>&1; _w39_jq=$?
_w39 fremd '{"hook_event_name":"PostToolUse","session_id":"s-fremd","tool_name":"mcp__x__y","tool_use_id":"toolu_F9"}'; _w39_fr=$?
_w39 leer 'kein json'; _w39_le=$?
printf '{"hook_event_name":"Notification","session_id":"s-aus","notification_type":"permission_prompt"}' | env CLAUDE_PROJECT_DIR="$W39/aus" CLAUDE_PLUGIN_ROOT="$W39/root" \
  W39_LOG="$W39/aus.log" WC_WARTEN_SEK=1 CLAUDE_PLUGIN_OPTION_PUSH_WENN_WARTET=false bash "$HOOK_DIR/notification-push.sh" >/dev/null 2>&1
run_test_args "v2.10.5 notification-push: kein Sofort-Push" 1 test -s "$W39/offen/push.log"
# Hook schreibt nie auf stderr, auch wenn der Prüfer vor dem PID-Schreiben schon fertig ist
mkdir -p "$W39/still"; printf '{"type":"user","message":{"content":[{"tool_use_id":"toolu_ST1","type":"tool_result"}]}}\n' > "$W39/still/t.jsonl"
_w39_err="$(printf '{"hook_event_name":"PreToolUse","session_id":"s-still","transcript_path":"%s","tool_name":"mcp__x__y","tool_use_id":"toolu_ST1"}' "$W39/still/t.jsonl" | env CLAUDE_PROJECT_DIR="$W39/still" CLAUDE_PLUGIN_ROOT="$W39/root" W39_LOG="$W39/still/push.log" WC_WARTEN_SEK=0 bash "$HOOK_DIR/notification-push.sh" 2>&1 >/dev/null)"
run_test_args "Runde 3: Hook schreibt nichts auf stderr (Prüfer schon fertig vor dem PID-Schreiben)" 0 test -z "$_w39_err"
run_test_args "PLUGIN-041 push_nach_minuten=0: Rückfrage sofort, 1 Push, kein Prüfer" 0 bash -c "test \"\$(wc -l < '$W39/sofort/push.log' | tr -d ' ')\" = 1 && grep -q '^warten|Claude wartet: wt-sofort (permission_prompt)|Claude needs your permission$' '$W39/sofort/push.log' && ! test -e '$W39/sofort/.claude/state/warten-s-sofort'"
_w39w() { env -u WC_WARTEN_SEK CLAUDE_PLUGIN_OPTION_PUSH_NACH_MINUTEN="$1" bash "$HOOK_DIR/notification-push.sh" --wartezeit 2>/dev/null; }
run_test_args "PLUGIN-041 push_nach_minuten leer -> Standard 5 min (300 s)" 0 test "$(_w39w '')" = "300 0"
run_test_args "PLUGIN-041 push_nach_minuten=1 -> 60 s" 0 test "$(_w39w 1)" = "60 0"
run_test_args "PLUGIN-041 push_nach_minuten=0 -> Rückfragen sofort, App-Freigaben nach 60 s" 0 test "$(_w39w 0)" = "60 1"
run_test_args "PLUGIN-041 push_nach_minuten ungültig -> Standard 5 min" 0 test "$(_w39w abc)" = "300 0"
run_test_args "PLUGIN-041 push_nach_minuten > 120 -> 120 min" 0 test "$(_w39w 500)" = "7200 0"
run_test_args "PLUGIN-041 push_nach_minuten 5.0 (Zahl aus der Einstellung) -> 300 s" 0 test "$(_w39w 5.0)" = "300 0"
run_test_args "PLUGIN-041 plugin.json: push_nach_minuten Zahl 0–120, Standard 5" 0 jq -e '.userConfig.push_nach_minuten | .type == "number" and .default == 5 and .min == 0 and .max == 120' "$HOOK_DIR/../.claude-plugin/plugin.json"
run_test_args "v2.10.5 notification-push: Rückfrage-Datei angelegt" 0 test -f "$W39/offen/.claude/state/warten-s-offen/notif"
run_test_args "v2.10.5 notification-push: Nicht-MCP-Werkzeug (Bash) -> kein Marker" 1 test -e "$W39/bash/.claude/state/warten-s-bash"
run_test_args "v2.10.5 notification-push: *__build -> kein Marker" 1 test -e "$W39/build/.claude/state/warten-s-build"
# zweites Ereignis derselben Session, solange der Prüfer läuft: ein Prüfer, ein Push
_w39n doppelt idle_prompt
# PLUGIN-046: Desktop-Werkzeug SendMessage ruft intern mcp__ccd_session_mgmt__send_message mit <id>_desktop auf;
# Ergebnis und PostToolUse-Anhang stehen unter <id>. Anonymisierter Ausschnitt aus einem echten Transkript (13.12.2026).
mkdir -p "$W39/desk"; cat > "$W39/desk/t.jsonl" <<'TRANSKRIPT'
{"type":"assistant","message":{"content":[{"type":"tool_use","id":"toolu_01TESTdesktopABCDEFGHIJ","name":"SendMessage","input":{"to":"x","message":"y"}}]}}
{"type":"attachment","attachment":{"type":"hook_success","hookName":"PreToolUse:SendMessage","toolUseID":"toolu_01TESTdesktopABCDEFGHIJ","hookEvent":"PreToolUse","content":"","stdout":"{}\n","stderr":"","exitCode":0}}
{"type":"data-flow-records"}
{"type":"user","message":{"content":[{"tool_use_id":"toolu_01TESTdesktopABCDEFGHIJ","type":"tool_result","content":"ok"}]},"toolUseResult":{"success":true}}
{"type":"attachment","attachment":{"type":"hook_success","hookName":"PostToolUse:SendMessage","toolUseID":"toolu_01TESTdesktopABCDEFGHIJ","hookEvent":"PostToolUse","content":"","stdout":"{}\n","stderr":"","exitCode":0}}
{"type":"attachment","attachment":{"type":"hook_success","hookName":"PreToolUse:mcp__ccd_session_mgmt__send_message","toolUseID":"toolu_01TESTdesktopABCDEFGHIJ_desktop","hookEvent":"PreToolUse","content":"","stdout":"{}\n","stderr":"","exitCode":0}}
TRANSKRIPT
_w39 desk "$(printf '{"hook_event_name":"PreToolUse","session_id":"s-desk","cwd":"/x/wt-desk","transcript_path":"%s","tool_name":"mcp__ccd_session_mgmt__send_message","tool_use_id":"toolu_01TESTdesktopABCDEFGHIJ_desktop","tool_input":{}}' "$W39/desk/t.jsonl")"
# (b) nur ein PostToolUse-Anhang mit der Basis-ID (kein tool_result) gilt auch als erledigt
mkdir -p "$W39/deskpost"; printf '{"type":"attachment","attachment":{"type":"hook_success","hookName":"PostToolUse:SendMessage","toolUseID":"toolu_01TESTpostABCDEFGHIJKL","hookEvent":"PostToolUse","exitCode":0}}\n' > "$W39/deskpost/t.jsonl"
_w39 deskpost "$(printf '{"hook_event_name":"PreToolUse","session_id":"s-deskpost","cwd":"/x/wt-deskpost","transcript_path":"%s","tool_name":"mcp__computer-use__request_access","tool_use_id":"toolu_01TESTpostABCDEFGHIJKL_desktop","tool_input":{}}' "$W39/deskpost/t.jsonl")"
# PostToolUseFailure-Anhang zählt ebenso (ohne Suffix)
mkdir -p "$W39/deskfail"; printf '{"type":"attachment","attachment":{"type":"hook_success","hookName":"PostToolUseFailure:mcp__x__y","toolUseID":"toolu_01TESTfailABCDEFGHIJKL","hookEvent":"PostToolUseFailure","exitCode":0}}\n' > "$W39/deskfail/t.jsonl"
_w39 deskfail "$(printf '{"hook_event_name":"PreToolUse","session_id":"s-deskfail","cwd":"/x/wt-deskfail","transcript_path":"%s","tool_name":"mcp__x__y","tool_use_id":"toolu_01TESTfailABCDEFGHIJKL","tool_input":{}}' "$W39/deskfail/t.jsonl")"
# (c) ein liegengebliebener Eintrag (2 Tage alt) wird still aufgeräumt, wenn ein neues Ereignis den Prüfer weckt
mkdir -p "$W39/alt/.claude/state/warten-s-alt/ids"; : > "$W39/alt/t.jsonl"
printf '%s\n\n%s\n%s\n' "$(( $(date +%s) - 172800 ))" "wt-alt" "mcp__x__y läuft ohne Ergebnis" > "$W39/alt/.claude/state/warten-s-alt/ids/toolu_ALTeintrag01"
_w39t alt mcp__x__y toolu_ALTneu01; _w39r alt toolu_ALTneu01
# (c) dasselbe für eine liegengebliebene Rückfrage ($D/notif, 2 Tage alt). Das Transkript ist älter als die Rückfrage,
# sonst räumt schon „Transkript weitergeschrieben“ auf; das neue Ereignis betrifft einen schon erledigten Aufruf.
mkdir -p "$W39/altnotif/.claude/state/warten-s-altnotif/ids"
printf '{"type":"user","message":{"content":[{"tool_use_id":"toolu_ALTN1","type":"tool_result","content":"ok"}]}}\n' > "$W39/altnotif/t.jsonl"
touch -t 202001010000 "$W39/altnotif/t.jsonl"
printf '%s\n%s\n%s\n' "$(( $(date +%s) - 172800 ))" "wt-altnotif (permission_prompt)" "Claude needs your permission" > "$W39/altnotif/.claude/state/warten-s-altnotif/notif"
_w39 altnotif "$(printf '{"hook_event_name":"PreToolUse","session_id":"s-altnotif","cwd":"/x/wt-altnotif","transcript_path":"%s","tool_name":"mcp__x__y","tool_use_id":"toolu_ALTN1","tool_input":{}}' "$W39/altnotif/t.jsonl")"
perl -e 'select(undef,undef,undef,1.2)'
_w39r mcperledigt toolu_B1                       # MCP-Ergebnis kam nach 1 s
echo '{"type":"tool_result"}' >> "$W39/erteilt/t.jsonl"   # Freigabe nach gut 1 s erteilt
_w39r neu toolu_E1; _w39t neu mcp__Claude_Browser__preview_start toolu_E2   # 1. Aufruf fertig, 2. hängt
perl -e 'select(undef,undef,undef,11)'
_w39z() { wc -l < "$W39/$1/push.log" 2>/dev/null | tr -d ' '; }
run_test_args "v2.10.5 notification-push: wartet noch nach Wartezeit -> genau ein Push" 0 test "$(_w39z offen)" = 1
run_test_args "v2.10.5 notification-push: Push-Text nennt Worktree, Typ und Wartezeit" 0 grep -q '^warten|Claude wartet seit 0 min: wt-offen (permission_prompt)|Claude needs your permission$' "$W39/offen/push.log"
run_test_args "v2.10.5 notification-push: zweites Ereignis -> trotzdem genau ein Push" 0 test "$(_w39z doppelt)" = 1
run_test_args "v2.10.5 notification-push: Freigabe vorher erteilt -> kein Push" 1 test -s "$W39/erteilt/push.log"
run_test_args "v2.10.5 notification-push: MCP-Aufruf ohne Ergebnis (App-Freigabe) -> genau ein Push" 0 test "$(_w39z mcpoffen)" = 1
run_test_args "v2.10.5 notification-push: Push-Text nennt das MCP-Werkzeug" 0 grep -q '^warten|Claude wartet seit [0-9]* min: wt-mcpoffen|Claude_Browser__preview_start läuft ohne Ergebnis' "$W39/mcpoffen/push.log"
run_test_args "v2.10.5 notification-push: MCP-Ergebnis vor der Wartezeit -> kein Push" 1 test -s "$W39/mcperledigt/push.log"
run_test_args "PLUGIN-046 SendMessage (<id>_desktop, Ergebnis unter <id>) -> kein Push" 1 test -s "$W39/desk/push.log"
run_test_args "PLUGIN-046 PostToolUse-Anhang mit Basis-ID -> erledigt, kein Push" 1 test -s "$W39/deskpost/push.log"
run_test_args "PLUGIN-046 PostToolUseFailure-Anhang -> erledigt, kein Push" 1 test -s "$W39/deskfail/push.log"
run_test_args "PLUGIN-046 Eintrag älter als Wartezeit + 60 min -> kein Push" 1 test -s "$W39/alt/push.log"
run_test_args "PLUGIN-046 alter Eintrag still aufgeräumt" 1 test -e "$W39/alt/.claude/state/warten-s-alt/ids/toolu_ALTeintrag01"
run_test_args "PLUGIN-046 Rückfrage älter als Wartezeit + 60 min -> kein Push" 1 test -s "$W39/altnotif/push.log"
run_test_args "PLUGIN-046 alte Rückfrage (notif) still aufgeräumt" 1 test -e "$W39/altnotif/.claude/state/warten-s-altnotif/notif"
run_test_args "v2.10.5 notification-push: AskUserQuestion ohne Antwort -> genau ein Push" 0 test "$(_w39z frage)" = 1
run_test_args "PLUGIN-041 idle_prompt (fertige Session) -> keine Rückfrage, kein Push" 0 bash -c "! test -e '$W39/leerlauf/.claude/state/warten-s-leerlauf/notif' && ! test -s '$W39/leerlauf/push.log'"
run_test_args "v2.10.5 notification-push: AskUserQuestion-Text „wartet auf deine Antwort“" 0 grep -q '^warten|Claude wartet seit [0-9]* min: wt-frage|AskUserQuestion wartet auf deine Antwort$' "$W39/frage/push.log"
run_test_args "v2.10.5 notification-push: Subagent-MCP mit Ergebnis im Subagent-Transkript -> kein Push" 1 test -s "$W39/subfertig/push.log"
run_test_args "v2.10.5 notification-push: Subagent-MCP ohne Ergebnis -> genau ein Push" 0 test "$(_w39z suboffen)" = 1
run_test_args "v2.10.5 notification-push: 6 parallele Ereignisse -> genau ein Push" 0 test "$(_w39z parallel)" = 1
run_test_args "v2.10.5 notification-push: zwei Aufrufe, der erste hängt -> genau ein Push" 0 test "$(_w39z zwei)" = 1
run_test_args "v2.10.5 notification-push: verwaiste Sperre (lebende fremde PID, Herzschlag alt) -> Prüfer startet, ein Push" 0 test "$(_w39z verwaist)" = 1
run_test_args "v2.10.5 notification-push: ohne jq -> exit 0, kein Marker" 0 bash -c "[ '$_w39_jq' = 0 ] && ! ls '$W39/ohnejq/.claude/state/' 2>/dev/null | grep -q warten"
run_test_args "v2.10.5 notification-push: fremdes Ereignis -> exit 0, kein Marker" 0 bash -c "[ '$_w39_fr' = 0 ] && ! ls '$W39/fremd/.claude/state/' 2>/dev/null | grep -q warten"
run_test_args "v2.10.5 notification-push: kaputte Eingabe -> exit 0, kein Marker" 0 bash -c "[ '$_w39_le' = 0 ] && ! ls '$W39/leer/.claude/state/' 2>/dev/null | grep -q warten"
run_test_args "v2.10.5 notification-push: 1. MCP fertig, 2. hängt -> genau ein Push für den zweiten" 0 bash -c "test \"\$(wc -l < '$W39/neu/push.log' | tr -d ' ')\" = 1 && grep -q 'preview_start' '$W39/neu/push.log'"
run_test_args "v2.10.5 notification-push: auth_success -> kein Push, kein Marker" 1 test -e "$W39/auth/.claude/state/warten-s-auth"
run_test_args "v2.10.5 notification-push: abgeschaltet -> kein Push" 1 test -e "$W39/aus.log"
run_test_args "v2.10.5 hooks.json: PreToolUse mcp__.*|AskUserQuestion -> notification-push.sh || true" 0 bash -c "jq -e '.hooks.PreToolUse[] | select(.matcher==\"mcp__.*|AskUserQuestion\") | .hooks[0].command | test(\"hooks/notification-push.sh. [|][|] true\$\")' '$HOOK_DIR/hooks.json' >/dev/null"
run_test_args "v2.10.5 notification-push: danach keine Sperre, keine Rückfrage, keine offene ID mehr (nur .gemeldet)" 1 bash -c "{ ls -d '$W39'/*/.claude/state/warten-*/lock '$W39'/*/.claude/state/warten-*/notif 2>/dev/null; find '$W39' -path '*/ids/*' ! -name '*.gemeldet' 2>/dev/null; } | grep -v -e '/putz/' -e '/endlos-klemmt/' -e '/symi/' | grep -q ."
# Phase 2: Nachstellungen aus Abnahme/Security #36 Runde 2 (eigene Wartezeit, damit der
# lange Aufbau die Zeitfenster von Phase 1 nicht verschiebt)
_W39_SEK=4
# Runde 2, MUSS 1: 30 Sessions mit je 6 parallelen Aufrufen, 5 bekommen ein Ergebnis, 1 hängt -> 30 Pushes
for _s in $(seq 1 30); do
  mkdir -p "$W39/viel$_s"; : > "$W39/viel$_s/t.jsonl"
  for _i in 1 2 3 4 5 6; do _w39t "viel$_s" mcp__Claude_Browser__preview_start "toolu_V${_s}x$_i" & done
done; wait
for _s in $(seq 1 30); do for _i in 1 2 3 4 5; do _w39r "viel$_s" "toolu_V${_s}x$_i"; done; done
# Runde 2, MUSS 2: Rückfrage offen, 1 s später Subagent-MCP mit sofortigem Ergebnis -> 1 Push (Rückfrage)
_w39n mix permission_prompt
_w39s mix mcp__claude_ai_Docs__read_resource toolu_M1 sub9
mkdir -p "$W39/mix/t/subagents"; printf '{"type":"user","message":{"content":[{"tool_use_id":"toolu_M1","type":"tool_result","content":"ok"}]}}\n' > "$W39/mix/t/subagents/agent-sub9.jsonl"
# Umgekehrt: MCP hängt, danach kommt eine Rückfrage -> die ID bleibt, 1 Push
_w39t umgekehrt mcp__Claude_Browser__preview_start toolu_U1
_w39n umgekehrt permission_prompt
# Punkt 3: Umlaut-Pfad (kein ps-Abgleich mehr), 10 Ereignisse -> 1 Prüfer, 1 Push
for _i in $(seq 1 10); do _w39t "Kornmüller-umlaut" mcp__Claude_Browser__preview_start "toolu_K$_i"; done
# Punkt 4: schreibgeschützter Zustands-Ordner -> exit 0, kein Hänger, kein Push
mkdir -p "$W39/nurlesen/.claude"; chmod a-w "$W39/nurlesen/.claude"
_w39t nurlesen mcp__Claude_Browser__preview_start toolu_R1; _w39_nl=$?
# Punkt 4b: Einträge lassen sich nicht abräumen (ids/ schreibgeschützt) -> höchstens 1 Push, Prüfer endet
_w39t festgefroren mcp__Claude_Browser__preview_start toolu_Q1
chmod a-w "$W39/festgefroren/.claude/state/warten-s-festgefroren/ids"
# Punkt 5 (Runde 5): Start des Prüfers scheitert (nohup kaputt) -> das nächste Ereignis heilt, 1 Push
W39P="$(mktemp -d)"; printf '#!/bin/sh\nexit 1\n' > "$W39P/nohup"; chmod +x "$W39P/nohup"
mkdir -p "$W39/startfehler"; : > "$W39/startfehler/t.jsonl"
_w39sf() { printf '{"hook_event_name":"PreToolUse","session_id":"s-startfehler","cwd":"/x/wt-startfehler","transcript_path":"%s","tool_name":"mcp__x__y","tool_use_id":"%s"}' "$W39/startfehler/t.jsonl" "$1" \
  | env PATH="$2" CLAUDE_PROJECT_DIR="$W39/startfehler" CLAUDE_PLUGIN_ROOT="$W39/root" W39_LOG="$W39/startfehler/push.log" \
    WC_WARTEN_SEK=4 WC_WARTEN_GNADE=0 bash "$HOOK_DIR/notification-push.sh" >/dev/null 2>&1; }
_w39sf toolu_SF1 "$W39P:$PATH"
_w39sf toolu_SF2 "$PATH"
perl -e 'select(undef,undef,undef,6.5)'
_w39viel=0; for _s in $(seq 1 30); do [ "$(_w39z "viel$_s")" = 1 ] && _w39viel=$((_w39viel + 1)); done
run_test_args "v2.10.5 notification-push: 30 Sessions × 6 parallele Aufrufe, 1 hängt -> 30 von 30 Pushes" 0 test "$_w39viel" = 30
run_test_args "v2.10.5 notification-push: Rückfrage offen + Subagent-MCP mit Ergebnis -> genau 1 Push (Rückfrage)" 0 bash -c "test \"\$(wc -l < '$W39/mix/push.log' | tr -d ' ')\" = 1 && grep -q '(permission_prompt)' '$W39/mix/push.log'"
run_test_args "v2.10.5 notification-push: MCP hängt, danach Rückfrage -> genau 1 Push" 0 test "$(_w39z umgekehrt)" = 1
run_test_args "v2.10.5 notification-push: Umlaut-Pfad, 10 Ereignisse -> genau 1 Push" 0 test "$(_w39z Kornmüller-umlaut)" = 1
run_test_args "v2.10.5 notification-push: schreibgeschützter Ordner -> exit 0, kein Push" 0 bash -c "[ '$_w39_nl' = 0 ] && ! test -s '$W39/nurlesen/push.log'"
run_test_args "v2.10.5 notification-push: nicht abräumbar -> höchstens 1 Push, Prüfer beendet" 0 bash -c "[ \"\$(cat '$W39/festgefroren/push.log' 2>/dev/null | wc -l | tr -d ' ')\" -le 1 ] && ! pgrep -f -- '--pruefe[n] $W39/festgefroren/' >/dev/null"
run_test_args "Runde 5: Start des Prüfers scheitert (nohup kaputt), nächstes Ereignis heilt -> genau 1 Push" 0 test "$(_w39z startfehler)" = 1
chmod u+w "$W39/nurlesen/.claude" "$W39/festgefroren/.claude/state/warten-s-festgefroren/ids" 2>/dev/null; rm -rf "$W39P"
# Phase 3: Nachstellungen aus Runde 3 und 4 (eigene Wartezeit, damit Phase 1 und 2 ihre Fenster behalten)
# Runde 3, MUSS (a)+(c): verwaiste Sperre (tote PID) + 8 parallele Ereignisse -> genau 1 Push (5 Sessions)
sh -c 'exit 0' & _w39tot=$!; wait "$_w39tot" 2>/dev/null
for _s in 1 2 3 4 5; do
  mkdir -p "$W39/tot$_s/.claude/state/warten-s-tot$_s/lock"; echo "$_w39tot" > "$W39/tot$_s/.claude/state/warten-s-tot$_s/lock/pid"
  : > "$W39/tot$_s/t.jsonl"
  for _i in 1 2 3 4 5 6 7 8; do _w39t "tot$_s" mcp__Claude_Browser__preview_start "toolu_T${_s}x$_i" & done
done; wait
# Runde 3, MUSS (a)+(b): Prüfer angehalten (Ruhezustand), Herzschlag veraltet, neues Ereignis -> genau 1 Push
_w39t herz mcp__Claude_Browser__preview_start toolu_H1
perl -e 'select(undef,undef,undef,0.5)'
_w39pa="$(head -1 "$W39/herz/.claude/state/warten-s-herz/lock/pid" 2>/dev/null)"
kill -STOP "$_w39pa" 2>/dev/null; touch -t 202001010000 "$W39/herz/.claude/state/warten-s-herz/lock"
_w39t herz mcp__Claude_Browser__preview_start toolu_H2
kill -CONT "$_w39pa" 2>/dev/null
# Runde 3, Punkt 2: nichts darf ohne Pause kreisen – fremde Datei, ungültige Zeit, erledigt aber nicht löschbar
for _f in fremd zeit klemmt; do mkdir -p "$W39/endlos-$_f/.claude/state/warten-s-endlos-$_f/ids"; : > "$W39/endlos-$_f/t.jsonl"; done
: > "$W39/endlos-fremd/.claude/state/warten-s-endlos-fremd/ids/fremd.txt"
printf 'abc\n\n\n\n' > "$W39/endlos-zeit/.claude/state/warten-s-endlos-zeit/ids/toolu_ZEIT"
_w39t endlos-fremd mcp__x__y toolu_EF1; _w39r endlos-fremd toolu_EF1
_w39t endlos-zeit mcp__x__y toolu_EZ1; _w39r endlos-zeit toolu_EZ1
_w39t endlos-klemmt mcp__x__y toolu_EK1; _w39r endlos-klemmt toolu_EK1
chmod a-w "$W39/endlos-klemmt/.claude/state/warten-s-endlos-klemmt/ids"
# Punkt 4: ID mit 250 Zeichen -> kein Eintrag
_w39lang="toolu_$(printf 'a%.0s' $(seq 1 244))"
_w39t lang mcp__x__y "$_w39lang"
# Punkt 7: alter leerer Zustands-Ordner einer anderen Session wird entfernt, einer mit Rückfrage bleibt
mkdir -p "$W39/putz/.claude/state/warten-s-alt/ids" "$W39/putz/.claude/state/warten-s-altnotif/ids"
: > "$W39/putz/.claude/state/warten-s-altnotif/notif"
touch -t 202001010000 "$W39/putz/.claude/state/warten-s-alt" "$W39/putz/.claude/state/warten-s-altnotif"
_w39t putz mcp__x__y toolu_P1; _w39r putz toolu_P1
# Runde 4, Punkt 1: 500 alte Ordner -> Ereignis bleibt schnell (Aufräumen im Prüfer, nicht im Hook)
mkdir -p "$W39/viele/.claude/state"; : > "$W39/viele/t.jsonl"
for _i in $(seq 1 500); do mkdir -p "$W39/viele/.claude/state/warten-alt$_i/ids"; done
touch -t 202001010000 "$W39"/viele/.claude/state/warten-alt*
_w39ms() { perl -MTime::HiRes=time -e '$t = time; system(@ARGV); printf "%d\n", (time - $t) * 1000' "$@"; }
_w39j1="$(printf '{"hook_event_name":"PreToolUse","session_id":"s-viele","transcript_path":"%s","tool_name":"mcp__x__y","tool_use_id":"toolu_VM1"}' "$W39/viele/t.jsonl")"
_w39ms1="$(printf '%s' "$_w39j1" | _w39ms env CLAUDE_PROJECT_DIR="$W39/viele" CLAUDE_PLUGIN_ROOT="$W39/root" W39_LOG="$W39/viele/push.log" WC_WARTEN_SEK=4 bash "$HOOK_DIR/notification-push.sh")"
_w39j2="$(printf '{"hook_event_name":"PreToolUse","session_id":"s-viele","transcript_path":"%s","tool_name":"mcp__x__y","tool_use_id":"toolu_VM2"}' "$W39/viele/t.jsonl")"
_w39ms2="$(printf '%s' "$_w39j2" | _w39ms env CLAUDE_PROJECT_DIR="$W39/viele" CLAUDE_PLUGIN_ROOT="$W39/root" W39_LOG="$W39/viele/push.log" WC_WARTEN_SEK=4 bash "$HOOK_DIR/notification-push.sh")"
_w39r viele toolu_VM1; _w39r viele toolu_VM2
# Runde 4, Punkt 2: nie über Symlinks löschen oder schreiben
_W39Z="$(mktemp -d)"; mkdir -p "$_W39Z/d" "$_W39Z/i" "$_W39Z/alt/ids"
: > "$_W39Z/d/behalten"; : > "$_W39Z/i/fremd.txt"; printf '1\n\n\n\n' > "$_W39Z/i/toolu_ALT"; : > "$_W39Z/alt/transkript"
mkdir -p "$W39/symd/.claude/state" "$W39/symi/.claude/state/warten-s-symi" "$W39/symalt/.claude/state"
ln -s "$_W39Z/d" "$W39/symd/.claude/state/warten-s-symd"
ln -s "$_W39Z/i" "$W39/symi/.claude/state/warten-s-symi/ids"
ln -s "$_W39Z/alt" "$W39/symalt/.claude/state/warten-s-fremdalt"; touch -h -t 202001010000 "$W39/symalt/.claude/state/warten-s-fremdalt"
_w39t symd mcp__x__y toolu_SD1; _w39_sd=$?
_w39t symi mcp__x__y toolu_SI1; _w39_si=$?
_w39t symalt mcp__x__y toolu_SA1; _w39r symalt toolu_SA1   # Prüfer startet, räumt auf, muss den Symlink auslassen
# Runde 4, Punkt 3: verbreitertes Fenster vor dem Freigeben, 3× Neuholen der Sperre -> trotzdem 1 Push
_W39F="$(mktemp -d)"
awk '/^      _frei$/ && !x { print "      touch \"$D/.fenster\"; sleep 1; rm -f \"$D/.fenster\""; x = 1 } { print }' "$HOOK_DIR/notification-push.sh" > "$_W39F/np.sh"
_w39f() { printf '{"hook_event_name":"PreToolUse","session_id":"s-fenster","transcript_path":"%s","tool_name":"mcp__x__y","tool_use_id":"%s"}' "$W39/fenster/t.jsonl" "$1" \
  | env CLAUDE_PROJECT_DIR="$W39/fenster" CLAUDE_PLUGIN_ROOT="$W39/root" W39_LOG="$W39/fenster/push.log" WC_WARTEN_SEK=2 WC_WARTEN_GNADE=0 bash "$_W39F/np.sh" >/dev/null 2>&1; }
mkdir -p "$W39/fenster"; printf '{"type":"user","message":{"content":[{"tool_use_id":"toolu_F0","type":"tool_result"}]}}\n' > "$W39/fenster/t.jsonl"
_w39f toolu_F0
for _k in 1 2 3; do
  for _ in $(seq 1 60); do [ -e "$W39/fenster/.claude/state/warten-s-fenster/.fenster" ] && break; perl -e 'select(undef,undef,undef,0.1)'; done
  _w39f "toolu_F$_k"; [ "$_k" -lt 3 ] && _w39r fenster "toolu_F$_k"
  # erst das nächste Fenster abwarten: jedes Ereignis soll ein eigenes Neuholen auslösen
  for _ in $(seq 1 60); do [ -e "$W39/fenster/.claude/state/warten-s-fenster/.fenster" ] || break; perl -e 'select(undef,undef,undef,0.1)'; done
done
# Runde 4, Punkt 4: Zeitwert mit führender 0 (08) bricht den Prüfer nicht ab, wird aufgeräumt
mkdir -p "$W39/nullacht/.claude/state/warten-s-nullacht/ids"; : > "$W39/nullacht/t.jsonl"
printf '08\n\n\n\n' > "$W39/nullacht/.claude/state/warten-s-nullacht/ids/toolu_N08"
_w39t nullacht mcp__x__y toolu_N1
# Runde 4, Punkt 4: frische Übernahme-Sperre eines abgebrochenen Hooks (tote PID) blockt nicht
mkdir -p "$W39/ueb/.claude/state/warten-s-ueb/lock" "$W39/ueb/.claude/state/warten-s-ueb/lock.uebernahme"; : > "$W39/ueb/t.jsonl"
echo "$_w39tot" > "$W39/ueb/.claude/state/warten-s-ueb/lock/pid"; echo "$_w39tot" > "$W39/ueb/.claude/state/warten-s-ueb/lock.uebernahme/pid"
_w39t ueb mcp__x__y toolu_U1
# Runde 5, MUSS: Übernahme-Sperre mit lebender fremder PID (alt) bzw. PID 0 blockt nicht dauerhaft
for _f in uebalt uebnull; do mkdir -p "$W39/$_f/.claude/state/warten-s-$_f/lock" "$W39/$_f/.claude/state/warten-s-$_f/lock.uebernahme"; : > "$W39/$_f/t.jsonl"; echo "$_w39tot" > "$W39/$_f/.claude/state/warten-s-$_f/lock/pid"; done
echo $$ > "$W39/uebalt/.claude/state/warten-s-uebalt/lock.uebernahme/pid"; touch -t 202001010000 "$W39/uebalt/.claude/state/warten-s-uebalt/lock.uebernahme"
echo 0 > "$W39/uebnull/.claude/state/warten-s-uebnull/lock.uebernahme/pid"
_w39t uebalt mcp__x__y toolu_UA1; _w39t uebnull mcp__x__y toolu_UN1
# Runde 5, Punkt 2: 300 Ereignisse, die je einen Prüfer starten -> stderr bleibt leer
mkdir -p "$W39/stderr"; printf '{"type":"user","message":{"content":[{"tool_use_id":"toolu_E","type":"tool_result"}]}}\n' > "$W39/stderr/t.jsonl"
_w39_err300=""
for _i in $(seq 1 300); do
  _e="$(printf '{"hook_event_name":"PreToolUse","session_id":"s-e%s","transcript_path":"%s","tool_name":"mcp__x__y","tool_use_id":"toolu_E"}' "$_i" "$W39/stderr/t.jsonl" \
    | env CLAUDE_PROJECT_DIR="$W39/stderr" CLAUDE_PLUGIN_ROOT="$W39/root" W39_LOG="$W39/stderr/push.log" WC_WARTEN_SEK=4 bash "$HOOK_DIR/notification-push.sh" 2>&1 >/dev/null)"
  _w39_err300="$_w39_err300$_e"
done
# Runde 5, Punkt 4: Zeilenumbruch im Ordnernamen -> nichts außerhalb von state/ wird gelöscht
mkdir -p "$W39/nl/.claude/state" "$W39/nl/arbeit/b"; : > "$W39/nl/t.jsonl"
mkdir -p "$W39/nl/.claude/state/warten-x
b"; touch -t 202001010000 "$W39/nl/.claude/state/warten-x
b"
( cd "$W39/nl/arbeit" && _w39t nl mcp__x__y toolu_NL1 ); _w39r nl toolu_NL1
perl -e 'select(undef,undef,undef,6.5)'
_w39tot_ok=0; for _s in 1 2 3 4 5; do [ "$(_w39z "tot$_s")" = 1 ] && _w39tot_ok=$((_w39tot_ok + 1)); done
run_test_args "Runde 3: verwaiste Sperre (tote PID) + 8 parallele Ereignisse -> genau 1 Push (5 von 5 Sessions)" 0 test "$_w39tot_ok" = 5
run_test_args "Runde 3: Prüfer angehalten, Herzschlag veraltet, neues Ereignis -> genau 1 Push" 0 test "$(_w39z herz)" = 1
run_test_args "Runde 3: angehaltener Prüfer endet nach dem Fortsetzen (Sperre gehört ihm nicht mehr)" 1 kill -0 "$_w39pa"
for _f in fremd zeit klemmt; do
  run_test_args "Runde 3: kein Kreisen ($_f) -> kein Push, kein Prüfer mehr" 0 bash -c "! test -s '$W39/endlos-$_f/push.log' && ! pgrep -f -- '--pruefe[n] $W39/endlos-$_f/' >/dev/null"
done
run_test_args "Runde 3: fremde Datei in ids/ aufgeräumt" 1 test -e "$W39/endlos-fremd/.claude/state/warten-s-endlos-fremd/ids/fremd.txt"
run_test_args "Runde 3: ID mit 250 Zeichen -> kein Eintrag" 1 bash -c "ls '$W39/lang/.claude/state/warten-s-lang/ids/' 2>/dev/null | grep -q ."
run_test_args "Runde 3: alter leerer Zustands-Ordner entfernt" 1 test -e "$W39/putz/.claude/state/warten-s-alt"
run_test_args "Runde 3: alter Ordner mit Rückfrage bleibt" 0 test -e "$W39/putz/.claude/state/warten-s-altnotif/notif"
chmod u+w "$W39/endlos-klemmt/.claude/state/warten-s-endlos-klemmt/ids" 2>/dev/null
run_test_args "Runde 4: 500 alte Ordner, erstes Ereignis (startet Prüfer) < 300 ms (gemessen: $_w39ms1 ms)" 0 test "$_w39ms1" -lt 300
run_test_args "Runde 4: 500 alte Ordner, weiteres Ereignis (Prüfer läuft) < 300 ms (gemessen: $_w39ms2 ms)" 0 test "$_w39ms2" -lt 300
run_test_args "Runde 4: der Prüfer hat die 500 alten leeren Ordner aufgeräumt" 0 test "$(ls -d "$W39"/viele/.claude/state/warten-alt* 2>/dev/null | wc -l | tr -d ' ')" = 0
run_test_args "Runde 4: Zustands-Ordner ist Symlink -> exit 0, Ziel unberührt" 0 bash -c "[ '$_w39_sd' = 0 ] && test -e '$_W39Z/d/behalten' && [ \"\$(ls -A '$_W39Z/d' | wc -l | tr -d ' ')\" = 1 ]"
run_test_args "Runde 4: ids/ ist Symlink -> exit 0, Ziel unberührt" 0 bash -c "[ '$_w39_si' = 0 ] && test -e '$_W39Z/i/fremd.txt' && test -e '$_W39Z/i/toolu_ALT' && [ \"\$(ls -A '$_W39Z/i' | wc -l | tr -d ' ')\" = 2 ]"
run_test_args "Runde 4: Aufräumen lässt alten Symlink-Ordner und sein Ziel stehen" 0 bash -c "test -L '$W39/symalt/.claude/state/warten-s-fremdalt' && test -d '$_W39Z/alt/ids' && test -e '$_W39Z/alt/transkript'"
run_test_args "Runde 4: verbreitertes Fenster, 3× Neuholen der Sperre -> genau 1 Push" 0 test "$(_w39z fenster)" = 1
run_test_args "Runde 4: Zeitwert 08 -> aufgeräumt, kein Push, Prüfer beendet" 0 bash -c "! test -e '$W39/nullacht/.claude/state/warten-s-nullacht/ids/toolu_N08' && [ \"\$(cat '$W39/nullacht/push.log' 2>/dev/null | wc -l | tr -d ' ')\" -le 1 ] && ! pgrep -f -- '--pruefe[n] $W39/nullacht/' >/dev/null"
run_test_args "Runde 4: tote Übernahme-Sperre blockt nicht -> 1 Push" 0 test "$(_w39z ueb)" = 1
run_test_args "Runde 5: Übernahme-Sperre mit lebender fremder PID, älter als 10 s -> 1 Push" 0 test "$(_w39z uebalt)" = 1
run_test_args "Runde 5: Übernahme-Sperre mit PID 0 -> 1 Push" 0 test "$(_w39z uebnull)" = 1
run_test_args "Runde 5: 300 Prüfer-Starts -> stderr leer" 0 test -z "$_w39_err300"
run_test_args "Runde 5: Zeilenumbruch im Ordnernamen -> Ordner b im Arbeitsordner bleibt" 0 test -d "$W39/nl/arbeit/b"
rm -rf "$_W39Z" "$_W39F"
# Ein reiner Melde-Hook darf nie blocken: abgeschnittene Datei -> bash exit 2, „|| true“ fängt das ab (Abnahme #36, Punkt 3)
W39K="$(mktemp -d)"; mkdir -p "$W39K/hooks"; head -c 3000 "$HOOK_DIR/notification-push.sh" > "$W39K/hooks/notification-push.sh"
_W39CMD="$(jq -r '.hooks.PreToolUse[] | select(.matcher=="mcp__.*|AskUserQuestion") | .hooks[0].command' "$HOOK_DIR/hooks.json")"
run_test_args "v2.10.5 notification-push: abgeschnittene Datei ohne „|| true“ wäre exit 2 (Gegenprobe)" 2 bash -c "echo '{}' | CLAUDE_PLUGIN_ROOT='$W39K' bash '$W39K/hooks/notification-push.sh'"
run_test_args "v2.10.5 hooks.json: abgeschnittene Datei -> Befehl aus hooks.json endet mit exit 0 (blockt nie)" 0 bash -c "echo '{}' | CLAUDE_PLUGIN_ROOT='$W39K' bash -c '$_W39CMD'"
rm -rf "$W39K"
# notify-ntfy.sh: Text über stdin, ein führendes @ liest keine Datei (Abnahme #36, Punkt 7)
W39C="$(mktemp -d)"; printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" > "$W39C_ARGS"; cat > "$W39C_STDIN"; printf 200\n' > "$W39C/curl"; chmod +x "$W39C/curl"
env -u NTFY_TOKEN -u CLAUDE_PLUGIN_OPTION_NTFY_TOKEN PATH="$W39C:$PATH" W39C_ARGS="$W39C/args" W39C_STDIN="$W39C/stdin" NTFY_TOPIC_JUSTIN=test-topic bash "$PLUGIN_DIR/scripts/notify-ntfy.sh" 4 titel '@/etc/hosts' justin >/dev/null 2>&1; _w39c=$?
run_test_args "v2.10.5 notify-ntfy: Text mit führendem @ geht wörtlich über stdin (@-), keine Datei" 0 bash -c "[ '$_w39c' = 0 ] && grep -q -- '--data-binary @- ' '$W39C/args' && [ \"\$(cat '$W39C/stdin')\" = '@/etc/hosts' ]"
rm -rf "$W39C"
rm -rf "$W39"
rm -rf "$V22"

# Abnahme b232e67: Aufrufer-Repo unverändert (in CI = git status --porcelain leer)
if [ "$(_aufrufer)" = "$_AUFRUFER_VOR" ]; then
  echo "  ✅ Runner hat im Aufrufer-Repo nichts verändert (Status, Index, Branches)"; PASS=$((PASS+1))
else
  echo "  ❌ Runner hat im Aufrufer-Repo etwas verändert:"; diff <(printf '%s\n' "$_AUFRUFER_VOR") <(_aufrufer) | sed 's/^/     /'; FAIL=$((FAIL+1))
fi
if [ -n "${CI:-}" ]; then
  if [ -z "$(git -C "$HOOK_DIR" status --porcelain --untracked-files=all 2>/dev/null)" ]; then
    echo "  ✅ CI: git status --porcelain im Aufrufer-Repo leer"; PASS=$((PASS+1))
  else
    echo "  ❌ CI: git status --porcelain im Aufrufer-Repo nicht leer"; git -C "$HOOK_DIR" status --porcelain --untracked-files=all | sed 's/^/     /'; FAIL=$((FAIL+1))
  fi
fi

echo ""
echo "Total: $((PASS+FAIL))"
echo "Pass:  $PASS"
echo "Fail:  $FAIL"

[ "$FAIL" -eq 0 ] && exit 0 || exit 1
