#!/usr/bin/env bash
# Tests der work-convention-Hooks (v3.0): bash plugins/work-convention/hooks/tests/test-runner.sh
set -uo pipefail
H="$(cd "$(dirname "$0")/.." && pwd)"; ROOT="$(cd "$H/.." && pwd)"
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
F=0; T=0; TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
erwarte() { T=$((T + 1)); if [ "$2" = "$3" ]; then echo "✔ $1"; else echo "✘ $1 (erwartet $2, bekommen $3)"; F=$((F + 1)); fi; }
enthaelt() { T=$((T + 1)); if grep -qF -- "$2" <<<"$3"; then echo "✔ $1"; else echo "✘ $1 (fehlt: $2)"; F=$((F + 1)); fi; }
APP="$TMP/app"; mkdir -p "$APP"; git -C "$APP" init -q; git -C "$APP" commit -q --allow-empty -m "feat(APP-1): start"
lauf() { local skript="$1" modus=""; shift; case "${1:-}" in bash|edit) modus="$1"; shift ;; esac
  printf '%s' "$EIN" | env -i HOME="$TMP" PATH="$PATH" CLAUDE_PROJECT_DIR="$APP" CLAUDE_PLUGIN_ROOT="$ROOT" "$@" bash "$H/$skript" $modus >"$TMP/out" 2>"$TMP/err"; echo $?; }
bash_in() { EIN=$(jq -nc --arg c "$1" '{tool_name:"Bash",tool_input:{command:$c},cwd:"'"$APP"'"}'); }
edit_in() { EIN=$(jq -nc --arg f "$1" --arg n "$2" '{tool_name:"Edit",tool_input:{file_path:$f,old_string:"x",new_string:$n}}'); }
# Falsche Geheimnisse zur Laufzeit bauen (die Wache des Plugins soll diese Datei selbst nicht sperren)
GHP="gh""p_$(printf 'a%.0s' $(seq 36))"; AWS="AKI""A$(printf 'B%.0s' $(seq 16))"; KEY="-----BEGIN RSA PRIVATE"" KEY-----"

echo "— guards.sh bash"
bash_in "ls -la";                            erwarte "harmloser Befehl frei"          0 "$(lauf guards.sh bash)"
bash_in "curl -H 'Authorization: $GHP' x";   erwarte "GitHub-Token blockt"            2 "$(lauf guards.sh bash)"
grep -q "$GHP" "$TMP/err" && erwarte "Meldung zeigt Token nicht ganz" nein ja || erwarte "Meldung zeigt Token nicht ganz" ja ja
bash_in "export K=$AWS";                     erwarte "AWS-Schlüssel blockt"           2 "$(lauf guards.sh bash)"
bash_in "echo '$KEY' > k";                   erwarte "Private Key blockt"             2 "$(lauf guards.sh bash)"
bash_in "psql prod -c 'DROP TABLE users'";   erwarte "DROP TABLE mit prod blockt"     2 "$(lauf guards.sh bash)"
bash_in "psql -c 'DROP TABLE tmp'";          erwarte "DROP TABLE ohne prod frei"      0 "$(lauf guards.sh bash)"
bash_in "rm -rf /data/abcref123";            erwarte "rm -rf mit Prod-Kennung blockt" 2 "$(lauf guards.sh bash CLAUDE_PLUGIN_OPTION_PROD_KENNUNGEN=x1,abcref123)"
mkdir -p "$APP/.claude/state"; echo 4 > "$APP/.claude/state/escalation-counter.state"
bash_in "ls";                                erwarte "4 Fehler ohne Solver blockt"    2 "$(lauf guards.sh bash)"
touch "$APP/.claude/state/solver-activated.flag"; erwarte "mit Solver frei" 0 "$(lauf guards.sh bash)"
rm -f "$APP/.claude/state/"*
bash_in "supabase db push";                  erwarte "Migration nimmt Slot"           0 "$(lauf guards.sh bash CLAUDE_PLUGIN_OPTION_OPERATOR=justin)"
erwarte "Slot gehört justin" justin "$(cat "$APP/.claude/state/migration.lock")"
erwarte "Patrick blockt bei belegtem Slot" 2 "$(lauf guards.sh bash CLAUDE_PLUGIN_OPTION_OPERATOR=patrick)"
touch -t 202001010000 "$APP/.claude/state/migration.lock"; erwarte "abgelaufener Slot frei" 0 "$(lauf guards.sh bash CLAUDE_PLUGIN_OPTION_OPERATOR=patrick)"
rm -f "$APP/.claude/state/migration.lock"
mkdir -p "$TMP/nojq"; for b in bash cat sed grep head tr date env find mkdir rm; do ln -sf "$(command -v $b)" "$TMP/nojq/$b"; done
bash_in "ls"; erwarte "ohne jq blockt (fail-closed)" 2 "$(printf '%s' "$EIN" | env -i HOME="$TMP" PATH="$TMP/nojq" CLAUDE_PROJECT_DIR="$APP" "$TMP/nojq/bash" "$H/guards.sh" bash >/dev/null 2>&1; echo $?)"

echo "— guards.sh edit"
edit_in "$APP/src/a.ts" "const k = '$GHP'";                 erwarte "Token in Datei blockt"        2 "$(lauf guards.sh edit)"
edit_in "$APP/src/a.ts" "const k = process.env.K";          erwarte "Env-Variable frei"            0 "$(lauf guards.sh edit)"
edit_in "$APP/.claude/hooks/x.sh" "echo";                   erwarte "Plugin-Datei in App blockt"   2 "$(lauf guards.sh edit)"
edit_in "$APP/.claude/settings.local.json" "{}";            erwarte "settings.local.json frei"     0 "$(lauf guards.sh edit)"
edit_in "$APP/.claude/settings.json" '"enabledPlugins": {}'; erwarte "enabledPlugins per Edit blockt" 2 "$(lauf guards.sh edit)"
EIN=$(jq -nc --arg f "$APP/.claude/settings.json" '{tool_name:"Write",tool_input:{file_path:$f,content:"{\"theme\":\"dark\"}"}}')
erwarte "settings.json ohne Plugin-Schlüssel frei" 0 "$(lauf guards.sh edit)"
echo "APP_NAME=shop" > "$APP/.env"
edit_in "/x/apps/blog/src/a.ts" "x";                        erwarte "Cross-App blockt"             2 "$(lauf guards.sh edit)"
edit_in "/x/apps/shop/src/a.ts" "x";                        erwarte "eigene App frei"              0 "$(lauf guards.sh edit)"
rm -f "$APP/.env"

echo "— merge-komfort.sh (nur Komfort, ohne Netz)"
G="gh pr mer""ge"
bash_in "$G 12 --squash --admin";             erwarte "--admin blockt"                 2 "$(lauf merge-komfort.sh)"
bash_in "$G --squash";                        erwarte "ohne PR-Nummer blockt"          2 "$(lauf merge-komfort.sh)"
bash_in "$G 12 --disable-auto";               erwarte "--disable-auto frei"            0 "$(lauf merge-komfort.sh)"
bash_in "git merge main";                     erwarte "git merge frei"                 0 "$(lauf merge-komfort.sh)"
mkdir -p "$TMP/fakegh"; printf '#!/usr/bin/env bash\necho "%s ${FAKE_STATE:-SUCCESS}"\n' "$(printf 'a%.0s' $(seq 40))" > "$TMP/fakegh/gh"; chmod +x "$TMP/fakegh/gh"
A40=$(printf 'a%.0s' $(seq 40)); B40=$(printf 'b%.0s' $(seq 40))
bash_in "$G 12 --squash";                     erwarte "ohne --match-head-commit blockt" 2 "$(lauf merge-komfort.sh PATH="$TMP/fakegh:$PATH")"
enthaelt "nennt den SHA" "$A40" "$(cat "$TMP/err")"
bash_in "$G 12 --squash --match-head-commit $B40"; erwarte "falscher SHA blockt"       2 "$(lauf merge-komfort.sh PATH="$TMP/fakegh:$PATH")"
bash_in "$G 12 --squash --match-head-commit $A40"; erwarte "grün + SHA frei"           0 "$(lauf merge-komfort.sh PATH="$TMP/fakegh:$PATH")"
erwarte "abnahme rot blockt" 2 "$(lauf merge-komfort.sh PATH="$TMP/fakegh:$PATH" FAKE_STATE=FAILURE)"
erwarte "abschaltbar (WORK_CONVENTION_MERGE_TOR=off)" 0 "$(lauf merge-komfort.sh PATH="$TMP/fakegh:$PATH" FAKE_STATE=FAILURE WORK_CONVENTION_MERGE_TOR=off)"

echo "— post-tool-state.sh"
EIN='{"hook_event_name":"PostToolUseFailure","tool_name":"Bash"}'
lauf post-tool-state.sh >/dev/null; lauf post-tool-state.sh >/dev/null
erwarte "zwei Fehler, still" "" "$(cat "$TMP/out")"
lauf post-tool-state.sh >/dev/null
enthaelt "dritter Fehler → Hinweis im Kontext" '"additionalContext"' "$(cat "$TMP/out")"
erwarte "Zähler 3" 3 "$(cat "$APP/.claude/state/escalation-counter.state")"
EIN='{"hook_event_name":"PostToolUse","tool_name":"Bash","tool_response":{"stdout":"ok"}}'; lauf post-tool-state.sh >/dev/null
erwarte "Erfolg setzt zurück" nein "$([ -f "$APP/.claude/state/escalation-counter.state" ] && echo ja || echo nein)"

echo "— session-start.sh"
EIN='{"source":"startup","cwd":"'"$APP"'"}'
lauf session-start.sh CLAUDE_PLUGIN_OPTION_OPERATOR=justin >/dev/null; O=$(cat "$TMP/out")
enthaelt "Regeln mit Namen" "Mensch: Justin · Partner: Patrick" "$O"
erwarte "Regeln unter 1000 Zeichen" ja "$([ ${#O} -lt 1000 ] && echo ja || echo "nein (${#O})")"
lauf session-start.sh CLAUDE_PLUGIN_OPTION_REGELN_LADEN=false >/dev/null; erwarte "Regeln abschaltbar" "" "$(cat "$TMP/out")"
echo "# HQ Test" > "$APP/HQ.md"; lauf session-start.sh CLAUDE_PLUGIN_OPTION_REGELN_LADEN=false >/dev/null
erwarte "HQ.md außerhalb hq-* still" "" "$(cat "$TMP/out")"
git -C "$APP" switch -q -c hq-test; lauf session-start.sh CLAUDE_PLUGIN_OPTION_REGELN_LADEN=false >/dev/null
enthaelt "HQ-Anker im hq-Branch" "# HQ Test" "$(cat "$TMP/out")"
EIN='{"source":"compact","cwd":"'"$APP"'"}'; lauf session-start.sh CLAUDE_PLUGIN_OPTION_REGELN_LADEN=false >/dev/null
enthaelt "HQ-Anker nach Compaction" "HQ-Anker (compact)" "$(cat "$TMP/out")"
enthaelt "Anker nach Compaction: Ticket" "Ticket APP-1" "$(cat "$TMP/out")"
rm -f "$APP/HQ.md"; git -C "$APP" switch -q -

echo "— git-hook.sh"
printf 'feat(APP-2): neu\n' > "$TMP/msg"; erwarte "Commit-Format ok" 0 "$(bash "$H/git-hook.sh" commit-msg "$TMP/msg" 2>/dev/null; echo $?)"
printf 'neues zeug\n' > "$TMP/msg";       erwarte "Commit ohne Ticket blockt" 1 "$(bash "$H/git-hook.sh" commit-msg "$TMP/msg" 2>/dev/null; echo $?)"
bash "$H/git-hook.sh" sichern "$APP"; erwarte "ohne APP_PROJECT_PREFIX nichts installiert" nein "$([ -f "$APP/.git/hooks/commit-msg" ] && echo ja || echo nein)"
echo "APP_PROJECT_PREFIX=APP" > "$APP/.env"; bash "$H/git-hook.sh" sichern "$APP"
enthaelt "Wrapper installiert" "git-hook.sh\" commit-msg" "$(cat "$APP/.git/hooks/commit-msg" 2>/dev/null)"
(cd "$APP" && git add .env && git commit -q -m "kein ticket" 2>/dev/null); erwarte "git commit ohne Ticket abgewiesen" 1 "$(git -C "$APP" log --oneline | wc -l | tr -d ' ')"
printf '#!/bin/sh\necho fremd\n' > "$APP/.git/hooks/pre-push"; bash "$H/git-hook.sh" sichern "$APP" 2>/dev/null
enthaelt "fremder Hook bleibt" "echo fremd" "$(cat "$APP/.git/hooks/pre-push")"

echo "— Skills"
HQS=$(cat "$ROOT/skills/hq/SKILL.md")
enthaelt "hq: Titel bei neuem Ticket im selben Zug (PLUGIN-043)" "im selben Zug \`set_session_title\` auf „<TICKET>: <Kurzbeschreibung>“" "$HQS"
enthaelt "hq: Titel aller Unter-Sessions bei Prefix-Wechsel" "Wechselt das Ticket-Prefix, zieht sie die Titel aller Unter-Sessions nach" "$HQS"
erwarte "hq: höchstens 42 Zeilen" ja "$([ "$(wc -l <<<"$HQS")" -le 42 ] && echo ja || echo nein)"

echo "— hooks.json"
J="$H/hooks.json"
erwarte "JSON gültig" 0 "$(jq . "$J" >/dev/null 2>&1; echo $?)"
erwarte "onFailure nur an den Wachen" '["guards.sh"]' "$(jq -c '[.. | objects | select(.onFailure?) | .command | capture("hooks/(?<s>[^\"]+)\"").s] | unique' "$J")"
erwarte "jedes Skript existiert" "" "$(jq -r '.. | .command? // empty' "$J" | grep -oE 'hooks/[a-z-]+\.sh' | while read -r s; do [ -f "$ROOT/$s" ] || echo "$s"; done)"

echo "Hook-Tests: $((T - F))/$T grün"; [ "$F" = 0 ]
