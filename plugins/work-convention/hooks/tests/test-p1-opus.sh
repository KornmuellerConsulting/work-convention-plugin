#!/usr/bin/env bash
# Opus-Tests MIGRATE-028 (v4 P1 Routing), geschrieben von der HQ (Opus) VOR dem Bau.
# Die Bau-Session (Sonnet) implementiert dagegen und ändert diese Datei NICHT
# (Hash in .opus-tests/MIGRATE-028.sha256; `sha256sum -c .opus-tests/MIGRATE-028.sha256` muss grün sein).
# Lauf: bash plugins/work-convention/hooks/tests/test-p1-opus.sh  (Exit ≠ 0 bei einem Fehler)
#
# Schnittstelle, die diese Tests festlegen:
# A) Rollen-Wache in guards.sh (Modus bash UND edit)
#    - Rolle-Datei: <cwd>/.claude/state/rolle, cwd = .cwd aus der Hook-Eingabe (sonst CLAUDE_PROJECT_DIR).
#      Format key=value je Zeile: rolle=hq|bau|…, modell=opus|sonnet|haiku, klasse=normal|kritisch, ticket=<ID>.
#    - Ist-Modell: .message.model der letzten Zeile mit type=="assistant" in .transcript_path.
#      Passt, wenn die Modell-ID das Soll-Wort enthält (claude-sonnet-5-5 enthält sonnet).
#    - Schalter userConfig rollen_wache (Env CLAUDE_PLUGIN_OPTION_ROLLEN_WACHE) = aus|warn|block, Standard warn.
#      block: Abweichung → exit 2, Meldung nennt Soll- und Ist-Modell. warn: exit 0 mit Hinweis. aus: exit 0.
#    - Frei: keine Rolle-Datei; Ist-Modell unbekannt; Edit/Write der Rolle-Datei selbst (/hq setzt sie).
# B) Wache für kritische Pfade in guards.sh (gilt nur bei rolle=bau)
#    - Opus-Test-Manifest: <cwd>/.opus-tests/<ticket>.sha256 im Format von sha256sum (Pfade relativ zu cwd).
#    - Kritisch (ERE auf den Pfad relativ zu cwd), mindestens: \.sql$, (^|/)migrations?/, ^\.github/,
#      ^plugins/work-convention/hooks/, ^plugins/work-convention/agents/(abnahme|security-reviewer|solver|deployer)\.md$,
#      dazu userConfig kritische_pfade (Env CLAUDE_PLUGIN_OPTION_KRITISCHE_PFADE, kommagetrennte ERE).
#    - Edit/Write auf kritischen Pfad ohne Manifest des Tickets → 2; mit Manifest, dessen Hashes alle stimmen → 0;
#      Manifest vorhanden, aber eine gelistete Datei verändert → 2.
#    - Edit/Write auf eine im Manifest gelistete Datei oder auf .opus-tests/* → 2 (rolle=hq: frei).
#    - Bash, das eine gelistete Datei oder .opus-tests/ schreibend anfasst (> >> sed -i tee mv cp rm truncate), → 2;
#      nur lesen (cat, grep) → 0. Leitplanke, keine Garantie: den Rest fängt der Diff-Check (vor-tor, P5).
# C) Feste Regeln (statisch): nur gültige Events in hooks.json; Prüfer-Agenten unverändert Opus;
#    runner/scout auf Haiku/low ohne Edit/Write; kein *_FORCE bzw. CLAUDE_CODE_EFFORT_LEVEL im Plugin gesetzt.
set -uo pipefail
H="$(cd "$(dirname "$0")/.." && pwd)"; ROOT="$(cd "$H/.." && pwd)"
F=0; T=0; TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
erwarte() { T=$((T + 1)); if [ "$2" = "$3" ]; then echo "✔ $1"; else echo "✘ $1 (erwartet $2, bekommen $3)"; F=$((F + 1)); fi; }
enthaelt() { T=$((T + 1)); if grep -qiF -- "$2" <<<"$3"; then echo "✔ $1"; else echo "✘ $1 (fehlt: $2)"; F=$((F + 1)); fi; }
sha() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$@"; else shasum -a 256 "$@"; fi; }
W="$TMP/wt"; mkdir -p "$W/.claude/state" "$W/src" "$W/db" "$W/.github/workflows"
git -C "$W" init -q
TR="$TMP/transkript.jsonl"
modell() { printf '{"type":"user","message":{"content":"x"}}\n{"type":"assistant","message":{"model":"%s","content":[]}}\n' "$1" > "$TR"; }
rolle() { printf '%s\n' "$@" > "$W/.claude/state/rolle"; }
# lauf <modus> [ENV=…]… : guards.sh mit der aktuellen Eingabe $EIN
lauf() { local m="$1"; shift
  printf '%s' "$EIN" | env -i HOME="$TMP" PATH="$PATH" CLAUDE_PROJECT_DIR="$W" CLAUDE_PLUGIN_ROOT="$ROOT" "$@" \
    bash "$H/guards.sh" "$m" >"$TMP/out" 2>"$TMP/err"; echo $?; }
ausgabe() { cat "$TMP/out" "$TMP/err"; }
bash_in() { EIN=$(jq -nc --arg c "$1" --arg w "$W" --arg t "$TR" '{tool_name:"Bash",tool_input:{command:$c},cwd:$w,transcript_path:$t,session_id:"s-p1"}'); }
edit_in() { EIN=$(jq -nc --arg f "$1" --arg w "$W" --arg t "$TR" '{tool_name:"Edit",tool_input:{file_path:$f,old_string:"a",new_string:"b"},cwd:$w,transcript_path:$t,session_id:"s-p1"}'); }
write_in() { EIN=$(jq -nc --arg f "$1" --arg w "$W" --arg t "$TR" '{tool_name:"Write",tool_input:{file_path:$f,content:"b"},cwd:$w,transcript_path:$t,session_id:"s-p1"}'); }
B=CLAUDE_PLUGIN_OPTION_ROLLEN_WACHE=block

echo "— A) Rollen-Wache"
rm -f "$W/.claude/state/rolle"; modell claude-opus-5-5
bash_in "ls";                     erwarte "A1 ohne Rolle-Datei frei (block)"           0 "$(lauf bash $B)"
rolle rolle=bau modell=sonnet klasse=normal ticket=TST-1
modell claude-sonnet-5-5; bash_in "ls"; erwarte "A2 Bau auf Sonnet frei"              0 "$(lauf bash $B)"
modell claude-opus-5-5;   bash_in "ls"; erwarte "A3 Bau soll Sonnet, ist Opus: Bash blockt" 2 "$(lauf bash $B)"
enthaelt "A3 Meldung nennt Soll" "sonnet" "$(ausgabe)"; enthaelt "A3 Meldung nennt Ist" "opus" "$(ausgabe)"
edit_in "$W/src/a.ts";            erwarte "A4 Abweichung: Edit blockt"                 2 "$(lauf edit $B)"
write_in "$W/src/a.ts";           erwarte "A5 Abweichung: Write blockt"                2 "$(lauf edit $B)"
edit_in "$W/.claude/state/rolle"; erwarte "A6 Rolle-Datei selbst bleibt schreibbar"    0 "$(lauf edit $B)"
bash_in "ls";                     erwarte "A7 Standard (warn): Abweichung lässt durch" 0 "$(lauf bash)"
enthaelt "A7 warn gibt einen Hinweis" "rolle" "$(ausgabe)"
erwarte "A8 aus: frei" 0 "$(lauf bash CLAUDE_PLUGIN_OPTION_ROLLEN_WACHE=aus)"
rolle rolle=hq modell=opus klasse=normal
modell claude-sonnet-5-5; bash_in "ls"; erwarte "A9 HQ soll Opus, ist Sonnet: blockt"   2 "$(lauf bash $B)"
modell claude-opus-5-5;   bash_in "ls"; erwarte "A10 HQ auf Opus frei"                  0 "$(lauf bash $B)"
rolle rolle=runner modell=haiku; modell claude-haiku-5-5; bash_in "ls"; erwarte "A11 Haiku passt" 0 "$(lauf bash $B)"
rolle rolle=bau modell=sonnet; printf '{"type":"user","message":{"content":"x"}}\n' > "$TR"
bash_in "ls";                     erwarte "A12 Ist-Modell unbekannt: frei"             0 "$(lauf bash $B)"
EIN=$(jq -nc --arg w "$W" '{tool_name:"Bash",tool_input:{command:"ls"},cwd:$w,session_id:"s-p1"}')
erwarte "A13 ohne transcript_path: frei" 0 "$(lauf bash $B)"
# cwd aus der Eingabe zählt, nicht CLAUDE_PROJECT_DIR (App-Worktree-Sessions zeigen dort auf den Haupt-Checkout)
modell claude-opus-5-5; W2="$TMP/haupt"; mkdir -p "$W2"
EIN=$(jq -nc --arg w "$W" --arg t "$TR" '{tool_name:"Bash",tool_input:{command:"ls"},cwd:$w,transcript_path:$t,session_id:"s-p1"}')
erwarte "A14 Rolle aus .cwd, obwohl CLAUDE_PROJECT_DIR woanders" 2 \
  "$(printf '%s' "$EIN" | env -i HOME="$TMP" PATH="$PATH" CLAUDE_PROJECT_DIR="$W2" CLAUDE_PLUGIN_ROOT="$ROOT" $B bash "$H/guards.sh" bash >/dev/null 2>&1; echo $?)"

echo "— B) Wache für kritische Pfade (rolle=bau)"
modell claude-sonnet-5-5; rolle rolle=bau modell=sonnet klasse=kritisch ticket=TST-2
mkdir -p "$W/db/migrations" "$W/plugins/work-convention/agents" "$W/plugins/work-convention/hooks"
echo "SELECT 1;" > "$W/db/001.sql"; echo "x" > "$W/src/app.ts"; echo "x" > "$W/db/migrations/002_add.ts"
echo "x" > "$W/plugins/work-convention/hooks/guards.sh"; echo "x" > "$W/plugins/work-convention/agents/abnahme.md"
echo "x" > "$W/.github/workflows/ci.yml"
edit_in "$W/src/app.ts";                                  erwarte "B1 unkritischer Pfad ohne Manifest frei"     0 "$(lauf edit)"
for p in db/001.sql db/migrations/002_add.ts .github/workflows/ci.yml plugins/work-convention/hooks/guards.sh plugins/work-convention/agents/abnahme.md; do
  edit_in "$W/$p";                                        erwarte "B2 kritisch ohne Opus-Tests blockt: $p"      2 "$(lauf edit)"
done
enthaelt "B2 Meldung nennt den Weg (Opus-Tests der HQ)" "opus" "$(ausgabe)"
write_in "$W/db/003.sql";                                 erwarte "B3 Write auf neue .sql ohne Manifest blockt" 2 "$(lauf edit)"
edit_in "$W/src/konto.ts";                                erwarte "B4 eigenes Muster via kritische_pfade blockt" 2 "$(lauf edit CLAUDE_PLUGIN_OPTION_KRITISCHE_PFADE='(^|/)konto\.ts$,^lib/geld/')"
# HQ liefert Opus-Tests + Manifest
mkdir -p "$W/.opus-tests" "$W/tests/opus"; echo 'test "Kontostand nie negativ"' > "$W/tests/opus/konto.test.ts"
( cd "$W" && sha tests/opus/konto.test.ts > .opus-tests/TST-2.sha256 )
edit_in "$W/db/001.sql";                                  erwarte "B5 kritisch mit gültigem Manifest frei"      0 "$(lauf edit)"
edit_in "$W/tests/opus/konto.test.ts";                    erwarte "B6 Opus-Test per Edit ändern blockt"         2 "$(lauf edit)"
write_in "$W/tests/opus/konto.test.ts";                   erwarte "B7 Opus-Test per Write ersetzen blockt"      2 "$(lauf edit)"
edit_in "$W/.opus-tests/TST-2.sha256";                    erwarte "B8 Manifest ändern blockt"                   2 "$(lauf edit)"
write_in "$W/.opus-tests/TST-9.sha256";                   erwarte "B9 neues Manifest anlegen blockt"            2 "$(lauf edit)"
bash_in "sed -i '' 's/nie/doch/' tests/opus/konto.test.ts"; erwarte "B10 sed -i auf Opus-Test blockt"           2 "$(lauf bash)"
bash_in "echo x >> tests/opus/konto.test.ts";             erwarte "B11 Umleitung auf Opus-Test blockt"          2 "$(lauf bash)"
bash_in "rm .opus-tests/TST-2.sha256";                    erwarte "B12 rm auf Manifest blockt"                  2 "$(lauf bash)"
bash_in "cat tests/opus/konto.test.ts && grep -n nie tests/opus/konto.test.ts"; erwarte "B13 Opus-Test lesen frei" 0 "$(lauf bash)"
echo 'test "geschwächt"' > "$W/tests/opus/konto.test.ts"   # Manipulation an der Wache vorbei
edit_in "$W/db/001.sql";                                  erwarte "B14 Manifest stimmt nicht mehr: kritisch blockt" 2 "$(lauf edit)"
echo 'test "Kontostand nie negativ"' > "$W/tests/opus/konto.test.ts"
rolle rolle=hq modell=opus ticket=TST-2; modell claude-opus-5-5
edit_in "$W/tests/opus/konto.test.ts";                    erwarte "B15 HQ darf Opus-Tests ändern"               0 "$(lauf edit)"
write_in "$W/.opus-tests/TST-2.sha256";                   erwarte "B16 HQ darf Manifest schreiben"              0 "$(lauf edit)"
rm -f "$W/.claude/state/rolle"
edit_in "$W/db/001.sql";                                  erwarte "B17 ohne Rolle-Datei keine Pfad-Wache"       0 "$(lauf edit)"

echo "— C) Feste Regeln"
GUELTIG=" SessionStart SessionEnd UserPromptSubmit UserPromptExpansion PreToolUse PostToolUse PostToolUseFailure PostToolBatch Notification Stop StopFailure SubagentStart SubagentStop PreCompact PostCompact PermissionRequest PermissionDenied Setup TeammateIdle TaskCreated TaskCompleted Elicitation ElicitationResult ConfigChange WorktreeCreate WorktreeRemove InstructionsLoaded CwdChanged FileChanged "
UNG=""; for e in $(jq -r '.hooks | keys[]' "$ROOT/hooks/hooks.json"); do case "$GUELTIG" in *" $e "*) ;; *) UNG="$UNG $e" ;; esac; done
erwarte "C1 hooks.json nur gültige Events (kein PostModelSwitch o. ä.)" "" "$UNG"
fm() { sed -n '/^---$/,/^---$/p' "$ROOT/agents/$1.md" | grep -E "^$2:" | head -1 | sed -E "s/^$2:[[:space:]]*//; s/[[:space:]]+$//"; }
for a in abnahme:opus:high security-reviewer:opus:xhigh solver:opus:xhigh deployer:opus:high; do
  IFS=: read -r n m e <<<"$a"
  erwarte "C2 Prüfer $n bleibt $m/$e" "$m/$e" "$(fm "$n" model)/$(fm "$n" effort)"
done
for n in runner scout; do
  erwarte "C3 Agent $n existiert auf haiku/low" "haiku/low" "$( [ -f "$ROOT/agents/$n.md" ] && echo "$(fm "$n" model)/$(fm "$n" effort)" || echo fehlt)"
  erwarte "C4 Agent $n ohne Edit/Write" "nein" "$( [ -f "$ROOT/agents/$n.md" ] && { grep -qE '(^|[^A-Za-z])(Edit|Write|NotebookEdit)([^A-Za-z]|$)' <<<"$(fm "$n" tools)" && echo ja || echo nein; } || echo fehlt)"
done
SETZT=$(grep -rlE '(CLAUDE_CODE_SUBAGENT_MODEL_FORCE|CLAUDE_CODE_EFFORT_LEVEL)"?[[:space:]]*[:=]' "$ROOT" --include='*.sh' --include='*.json' --include='*.py' 2>/dev/null | grep -v '/tests/' || true)
erwarte "C5 Plugin setzt weder SUBAGENT_MODEL_FORCE noch EFFORT_LEVEL" "" "$SETZT"

echo; echo "Opus-Tests P1: $((T - F))/$T grün"; [ "$F" = 0 ]
