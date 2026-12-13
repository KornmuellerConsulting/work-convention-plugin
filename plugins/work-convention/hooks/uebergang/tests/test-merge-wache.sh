#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1111,SC1078,SC2115  # Testtexte aus v2.10.x unverändert übernommen (Fakes, Zitate in Erwartungen)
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

GUARDS="$HOOK_DIR/merge-wache.sh"   # v3: Übergangsmodul statt pre-bash-guards.sh

echo "═══ v2.2 Merge-Tor ═══"
TOR="$(mktemp -d)"
git -C "$TOR" init -q 2>/dev/null
FREMD="$(mktemp -d)"; mkdir -p "$FREMD/sub"   # außerhalb jedes git-Repos
mkdir -p "$TOR/bin" "$TOR/.git/abnahme" "$TOR/home"
TOR_SHA="abc123def4567890abc123def4567890abc12345"
# gh-Stub (v2.3.1): protokolliert Ordner + Argumente; außerhalb eines git-Repos
# ohne -R/--repo/URL scheitert er wie das echte gh. STUB_SHA überschreibt den Commit.
# v2.5.0: PR 7 hat einen eigenen Commit (ohne Urteil); dritte Spalte = GitHub-
# Status "abnahme" (STUB_STATUS, Standard SUCCESS).
SHA7="7777777777777777777777777777777777777777"
cat > "$TOR/bin/gh" <<STUB
#!/usr/bin/env bash
echo "\$(pwd -P)|\$*" >> "$TOR/gh.log"
case " \$* " in *" -R "*|*"--repo"*|*"github.com/"*|" api "*) ;; *) git rev-parse --git-dir >/dev/null 2>&1 || exit 1 ;; esac   # gh api braucht kein git-Repo
_sha="$TOR_SHA"; [ "\${3:-}" = 7 ] && _sha="$SHA7"
echo "\${STUB_SHA:-\$_sha} https://github.com/Acme/Widget/pull/42 \${STUB_STATUS:-SUCCESS}"
STUB
chmod +x "$TOR/bin/gh"
TOR_PATH="$TOR/bin:$PATH"
TOR_ENV=(CLAUDE_PROJECT_DIR="$TOR" PATH="$TOR_PATH" HOME="$TOR/home")
FREMD_ENV=(CLAUDE_PROJECT_DIR="$FREMD" PATH="$TOR_PATH" HOME="$TOR/home")
ZENTRAL="$TOR/home/.claude/work-convention/abnahme/acme__widget"
MERGE="gh pr ""merge"   # zerlegt, damit die eigene Wache diese Datei nicht blockt
# v2.5.0: --match-head-commit ist Pflicht – erlaubte Merges nennen den Commit
MERGE_OK="$MERGE --match-head-commit $TOR_SHA"
cmd_json() { jq -n --arg c "$1" '{tool_input:{command:$c}}'; }
run_test_stdin "v2.2 merge-tor: ohne Abnahme blockt" 2 "$GUARDS" "$(cmd_json "$MERGE 42 --squash")" "${TOR_ENV[@]}"
echo '{"ergebnis":"NICHT_BESTANDEN","freigabe_noetig":false}' > "$TOR/.git/abnahme/$TOR_SHA.json"
run_test_stdin "v2.2 merge-tor: nicht bestanden blockt" 2 "$GUARDS" "$(cmd_json "$MERGE 42 --squash")" "${TOR_ENV[@]}"
run_test_stdin "v2.10.2 (PLUGIN-025) merge-tor: Sammel-PR --merge, nicht bestanden blockt" 2 "$GUARDS" "$(cmd_json "$MERGE_OK 42 --merge --delete-branch")" "${TOR_ENV[@]}"
echo '{"ergebnis":"BESTANDEN","freigabe_noetig":false}' > "$TOR/.git/abnahme/$TOR_SHA.json"
run_test_stdin "v2.2 merge-tor: bestanden erlaubt" 0 "$GUARDS" "$(cmd_json "$MERGE_OK 42 --squash")" "${TOR_ENV[@]}"
run_test_stdin "v2.10.2 (PLUGIN-025) merge-tor: Sammel-PR --merge --delete-branch mit bestandener Abnahme erlaubt" 0 "$GUARDS" "$(cmd_json "$MERGE_OK 42 --merge --delete-branch")" "${TOR_ENV[@]}"
echo '{"ergebnis":"BESTANDEN","freigabe_noetig":true}' > "$TOR/.git/abnahme/$TOR_SHA.json"
run_test_stdin "v2.2 merge-tor: aussenwirkung ohne freigabe blockt" 2 "$GUARDS" "$(cmd_json "$MERGE 42")" "${TOR_ENV[@]}"
echo "justin 2026-12-10" > "$TOR/.git/abnahme/$TOR_SHA.freigabe"
run_test_stdin "v2.2 merge-tor: aussenwirkung mit freigabe erlaubt" 0 "$GUARDS" "$(cmd_json "$MERGE_OK 42")" "${TOR_ENV[@]}"
rm -f "$TOR/.git/abnahme/"*
run_test_stdin "v2.2 merge-tor: andere gh-befehle unberuehrt" 0 "$GUARDS" "$(cmd_json 'gh pr view 42')" "${TOR_ENV[@]}"
run_test_stdin "v2.2 merge-tor: per .env abschaltbar" 0 "$GUARDS" "$(cmd_json "$MERGE_OK 42")" "${TOR_ENV[@]}" WORK_CONVENTION_MERGE_TOR=off

# v2.3.1: Session läuft NICHT im Ziel-Repo (Fund beim Merge von PR #8).
mkdir -p "$ZENTRAL"
echo '{"ergebnis":"BESTANDEN","freigabe_noetig":false}' > "$ZENTRAL/$TOR_SHA.json"
run_test_stdin "v2.3.1 merge-tor: fremder Ordner ohne -R blockt weiter" 2 "$GUARDS" "$(cmd_json "$MERGE 42 --squash")" "${FREMD_ENV[@]}"
: > "$TOR/gh.log"
run_test_stdin "v2.3.1 merge-tor: -R + zentrales Urteil erlaubt" 0 "$GUARDS" "$(cmd_json "$MERGE_OK 42 -R Acme/Widget --squash")" "${FREMD_ENV[@]}"
run_test_args "v2.3.1 merge-tor: -R an gh pr view durchgereicht" 0 grep -q 'pr view 42 -R Acme/Widget' "$TOR/gh.log"
run_test_stdin "v2.3.1 merge-tor: --repo=… erlaubt" 0 "$GUARDS" "$(cmd_json "$MERGE_OK --squash --repo=Acme/Widget 42")" "${FREMD_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: GH_REPO=… erlaubt" 0 "$GUARDS" "$(cmd_json "GH_REPO=Acme/Widget $MERGE_OK 42")" "${FREMD_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: PR-URL erlaubt" 0 "$GUARDS" "$(cmd_json "$MERGE_OK https://github.com/Acme/Widget/pull/42 --squash")" "${FREMD_ENV[@]}"
: > "$TOR/gh.log"
run_test_stdin "v2.3.1 merge-tor: Zahl im Betreff ist nicht die PR" 0 "$GUARDS" "$(cmd_json "$MERGE_OK --subject \"Fix 99\" -R Acme/Widget 42")" "${FREMD_ENV[@]}"
run_test_args "v2.3.1 merge-tor: Betreff-Zahl nicht an gh" 0 grep -q 'pr view 42 -R' "$TOR/gh.log"
run_test_stdin "v2.3.1 merge-tor: -R ohne Urteil blockt" 2 "$GUARDS" "$(cmd_json "$MERGE 42 -R Acme/Andere")" "${FREMD_ENV[@]}" STUB_SHA="1111111111111111111111111111111111111111"
rm -f "$ZENTRAL/"*
# cd <ordner> && …: Urteil im git-common-dir des cd-Ziels
echo '{"ergebnis":"BESTANDEN","freigabe_noetig":false}' > "$TOR/.git/abnahme/$TOR_SHA.json"
: > "$TOR/gh.log"
run_test_stdin "v2.3.1 merge-tor: cd <repo> && merge erlaubt" 0 "$GUARDS" "$(cmd_json "cd \"$TOR\" && $MERGE_OK 42 --squash")" "${FREMD_ENV[@]}"
run_test_args "v2.3.1 merge-tor: gh lief im cd-Ziel" 0 grep -qF "$(cd "$TOR" && pwd -P)|pr view 42" "$TOR/gh.log"
run_test_stdin "v2.3.1 merge-tor: relatives cd erlaubt" 0 "$GUARDS" "$(cmd_json "cd .git/.. && $MERGE_OK 42")" "${TOR_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: relatives cd ins Fremde blockt" 2 "$GUARDS" "$(cmd_json "cd sub && $MERGE 42")" "${FREMD_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: cd ins Leere blockt" 2 "$GUARDS" "$(cmd_json "cd /gibt/es/nicht && $MERGE 42")" "${TOR_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: cwd der Hook-Eingabe zaehlt" 0 "$GUARDS" "$(jq -n --arg d "$TOR" --arg c "$MERGE_OK 42" '{cwd:$d,tool_input:{command:$c}}')" "${FREMD_ENV[@]}"
# Mehrere Urteile: alle muessen bestanden sein; Freigabe darf im zentralen Ordner liegen
mkdir -p "$ZENTRAL"
echo '{"ergebnis":"NICHT_BESTANDEN","freigabe_noetig":false}' > "$ZENTRAL/$TOR_SHA.json"
run_test_stdin "v2.3.1 merge-tor: ein Urteil nicht bestanden blockt" 2 "$GUARDS" "$(cmd_json "$MERGE 42")" "${TOR_ENV[@]}"
echo '{"ergebnis":"BESTANDEN","freigabe_noetig":true}' > "$ZENTRAL/$TOR_SHA.json"
run_test_stdin "v2.3.1 merge-tor: zentral Freigabe noetig, fehlt -> blockt" 2 "$GUARDS" "$(cmd_json "$MERGE 42")" "${TOR_ENV[@]}"
echo "justin 2026-12-10" > "$ZENTRAL/$TOR_SHA.freigabe"
run_test_stdin "v2.3.1 merge-tor: zentrale Freigabe zaehlt" 0 "$GUARDS" "$(cmd_json "$MERGE_OK 42")" "${TOR_ENV[@]}"
# Unsauberer Commit aus gh (Pfad-Tricks) -> harter Block
run_test_stdin "v2.3.1 merge-tor: kaputter SHA blockt" 2 "$GUARDS" "$(cmd_json "$MERGE 42")" "${TOR_ENV[@]}" STUB_SHA="../../../$TOR_SHA"
# v2.3.1 Security-Review: Befehle, bei denen Wache und gh auseinanderlaufen
# würden, blocken jetzt (Urteil für den Stub-SHA liegt vor -> vorher exit 0).
run_test_stdin "v2.3.1 merge-tor: cd in Subshell zaehlt nicht" 2 "$GUARDS" "$(cmd_json "(cd \"$TOR\" && true) && $MERGE 42")" "${FREMD_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: cd im echo-Text zaehlt nicht" 2 "$GUARDS" "$(cmd_json "echo \"; cd $TOR\" && $MERGE 42")" "${FREMD_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: false && cd; merge blockt" 2 "$GUARDS" "$(cmd_json "false && cd $TOR; $MERGE 42")" "${FREMD_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: pushd blockt ohne -R" 2 "$GUARDS" "$(cmd_json "pushd $TOR && $MERGE 42")" "${FREMD_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: GH_REPO an anderem Befehl blockt" 2 "$GUARDS" "$(cmd_json "GH_REPO=Acme/Widget true && $MERGE 42")" "${FREMD_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: zwei Merges mit ; blocken" 2 "$GUARDS" "$(cmd_json "$MERGE 42; $MERGE 7")" "${TOR_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: zwei Merges mit Zeilenumbruch blocken" 2 "$GUARDS" "$(cmd_json "$MERGE 7
$MERGE 42")" "${TOR_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: Merge-Text im echo blockt" 2 "$GUARDS" "$(cmd_json "$MERGE 42 && echo $MERGE 7")" "${TOR_ENV[@]}"
# v2.5.0: Maskierung und gemischte Zitate liest die Wache jetzt wie die Shell –
# statt blind zu blocken, prüft sie genau den PR, den gh bekäme.
: > "$TOR/gh.log"
run_test_stdin "v2.5 merge-tor: Backslash wird wie die Shell gelesen" 0 "$GUARDS" "$(cmd_json "$MERGE_OK --body a\\ 7 42")" "${TOR_ENV[@]}"
run_test_args "v2.5 merge-tor: Backslash -> PR 42 geprueft" 0 grep -q 'pr view 42 --json' "$TOR/gh.log"
# Erlaubt bleibt: strenge cd-Kette, GH_REPO-Präfix, beliebiger Vorspann ohne cd, -R trotz unklarem Vorspann
run_test_stdin "v2.3.1 merge-tor: cd-Kette + GH_REPO-Praefix erlaubt" 0 "$GUARDS" "$(cmd_json "cd \"$TOR\" && cd . && GH_REPO=Acme/Widget $MERGE_OK 42")" "${FREMD_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: Vorspann ohne cd erlaubt" 0 "$GUARDS" "$(cmd_json "git fetch && $MERGE_OK 42 --squash")" "${TOR_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: unklarer Vorspann + -R erlaubt" 0 "$GUARDS" "$(cmd_json "(cd /tmp && true) && $MERGE_OK 42 -R Acme/Widget")" "${FREMD_ENV[@]}"
# v2.3.1 Security-Nachprüfung: gemischte Zitate, versteckte Ordnerwechsel, gh-Flags vor merge
: > "$TOR/gh.log"
run_test_stdin "v2.5 merge-tor: gemischte Zitate - Betreff bleibt Betreff" 0 "$GUARDS" "$(cmd_json "$MERGE_OK --body 'a\"' --subject '\" -R Acme/Andere --admin' 42")" "${TOR_ENV[@]}"
run_test_args "v2.5 merge-tor: gemischte Zitate schmuggeln kein -R" 1 grep -q 'Acme/Andere' "$TOR/gh.log"
run_test_stdin "v2.5 merge-tor: gemischte Zitate - URL im Betreff zaehlt nicht" 0 "$GUARDS" "$(cmd_json "$MERGE_OK 42 --body 'a\"' --subject '\" https://github.com/Acme/Andere/pull/1'")" "${TOR_ENV[@]}"
run_test_args "v2.5 merge-tor: gemischte Zitate schmuggeln keine URL" 1 grep -q 'Andere/pull' "$TOR/gh.log"
run_test_stdin "v2.3.1 merge-tor: zitiertes 'cd' wird erkannt" 2 "$GUARDS" "$(cmd_json "'cd' $FREMD && $MERGE 42")" "${TOR_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: c''d wird erkannt" 2 "$GUARDS" "$(cmd_json "c''d $FREMD && $MERGE 42")" "${TOR_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: chdir wird erkannt" 2 "$GUARDS" "$(cmd_json "chdir $FREMD && $MERGE 42")" "${TOR_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: GIT_DIR-Praefix wird erkannt" 2 "$GUARDS" "$(cmd_json "GIT_DIR=$FREMD/.git $MERGE 42")" "${TOR_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: source/. wird erkannt" 2 "$GUARDS" "$(cmd_json ". ./umzug.sh && $MERGE 42")" "${TOR_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: gh pr -R x merge als zweiter Merge blockt" 2 "$GUARDS" "$(cmd_json "$MERGE 42 && gh pr -R Acme/Andere merge 7")" "${TOR_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: nur doppelte Zitate bleiben erlaubt" 0 "$GUARDS" "$(cmd_json "$MERGE_OK 42 --subject \"Fix -R Acme/Andere 7\" --squash")" "${TOR_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: zweiter Merge im Kommentar blockt" 2 "$GUARDS" "$(cmd_json "$MERGE 42 # $MERGE 7")" "${TOR_ENV[@]}"
run_test_stdin "v2.3.1 merge-tor: cd ueber Variable wird erkannt" 2 "$GUARDS" "$(cmd_json "x=cd; \$x $FREMD && $MERGE 42")" "${TOR_ENV[@]}"

# ---------- v2.5.0: Merge-Wache gehärtet (MIGRATE-022) ----------
echo ""
echo "═══ v2.5 Merge-Tor: Umgehungen + Fehlalarme ═══"
# Blockt mit exit 2 UND nennt den erwarteten Grund (damit ein Block nicht
# zufällig aus einem anderen Grund – z. B. fehlendem Urteil – kommt).
run_grund() {
  local name="$1" needle="$2" json="$3"; shift 3
  skip "$name" && return 0
  local err rc
  err=$(echo "$json" | env "$@" bash "$GUARDS" 2>&1 >/dev/null); rc=$?
  if [ "$rc" = 2 ] && [[ "$err" == *"$needle"* ]]; then report "$name" ok ok
  else report "$name" "2 + '$needle'" "$rc + '$(printf '%s' "$err" | head -1 | cut -c1-90)'"; fi
}
PRM="gh pr"   # für Formen mit Flags vor "merge"
# Ausgangslage: PR 42 hat Urteil + Status, PR 7 hat kein Urteil.
run_test_stdin "v2.5 merge-tor: Basis PR 42 mit Urteil erlaubt" 0 "$GUARDS" "$(cmd_json "$MERGE_OK 42")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: Basis PR 7 ohne Urteil blockt" "Keine Abnahme" "$(cmd_json "$MERGE 7")" "${TOR_ENV[@]}"
# B4: Erkennung – jede Form wird erkannt und entweder geprüft oder geblockt
: > "$TOR/gh.log"
run_test_stdin "v2.5 merge-tor: gh pr -R x merge wird geprueft (erlaubt)" 0 "$GUARDS" "$(cmd_json "$PRM -R Acme/Widget ""merge --match-head-commit $TOR_SHA 42")" "${FREMD_ENV[@]}"
run_test_args "v2.5 merge-tor: -R vor merge an gh pr view" 0 grep -q 'pr view 42 -R Acme/Widget' "$TOR/gh.log"
run_grund "v2.5 merge-tor: gh pr -R x merge ohne Urteil blockt" "Keine Abnahme" "$(cmd_json "$PRM -R Acme/Widget ""merge 7")" "${FREMD_ENV[@]}"
run_grund "v2.5 merge-tor: gh pr --repo=x merge ohne Urteil blockt" "Keine Abnahme" "$(cmd_json "$PRM --repo=Acme/Widget ""merge 7")" "${FREMD_ENV[@]}"
run_grund "v2.5 merge-tor: voller Pfad zu gh wird geprueft" "Keine Abnahme" "$(cmd_json "/opt/homebrew/bin/$MERGE 7")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: zitiertes \"gh\" wird geprueft" "Keine Abnahme" "$(cmd_json "\"gh\" pr ""merge 7")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: g\\h wird geprueft" "Keine Abnahme" "$(cmd_json "g\\h pr ""merge 7")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: Zeilenfortsetzung wird geprueft" "Keine Abnahme" "$(cmd_json "$PRM \\
""merge 7")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: eval blockt" "unklarer Form" "$(cmd_json "eval $MERGE 42")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: eval mit Zitat blockt" "unklarer Form" "$(cmd_json "eval \"$MERGE 42\"")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: bash -c blockt" "unklarer Form" "$(cmd_json "bash -c '$MERGE 42'")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: sh -c blockt" "unklarer Form" "$(cmd_json "sh -c \"cd /tmp && $MERGE 42\"")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: env -C blockt" "unklarer Form" "$(cmd_json "env -C $FREMD $MERGE 42")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: xargs blockt" "unklarer Form" "$(cmd_json "echo 7 | xargs $MERGE")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: sudo/command blockt" "unklarer Form" "$(cmd_json "command $MERGE 42")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: Variable statt gh blockt" "unklarer Form" "$(cmd_json "G=gh; \$G pr ""merge 42")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: gh-Alias auf merge blockt" "unklarer Form" "$(cmd_json "gh alias set mm 'pr ""merge'")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: Here-Doc an bash blockt" "unklarer Form" "$(cmd_json "bash <<EOF
$MERGE 7
EOF")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: Merge in \$(…) blockt" "unklarer Form" "$(cmd_json "echo \$($MERGE 7)")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: Merge in Subshell blockt" "Klammern" "$(cmd_json "($MERGE 42)")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: Shell-Funktion gh blockt" "Shell-Funktion" "$(cmd_json "gh() { echo; }; $MERGE 42")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: REST-Merge ueber gh api blockt" "GitHub-API" "$(cmd_json "gh api -X PUT repos/Acme/Widget/pulls/42/""merge")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: GraphQL-Merge blockt" "GitHub-API" "$(cmd_json "gh api graphql -f query='mutation { mergePullRequest(input: {pullRequestId: \"x\"}) { clientMutationId } }'")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: curl-Merge blockt" "GitHub-API" "$(cmd_json "curl -X PUT https://api.github.com/repos/Acme/Widget/pulls/42/""merge")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: Variable als PR blockt" "Variablen" "$(cmd_json "$MERGE \$N")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: 42>datei (fd) blockt" "Umleitung" "$(cmd_json "$MERGE 7 42>/dev/null")" "${TOR_ENV[@]}"
# B5: --auto / --admin / --match-head-commit
run_grund "v2.5 merge-tor: --auto ohne --match-head-commit blockt" "--match-head-commit fehlt" "$(cmd_json "$MERGE 42 --auto --squash")" "${TOR_ENV[@]}"
run_test_stdin "v2.5 merge-tor: --auto mit passendem Commit erlaubt" 0 "$GUARDS" "$(cmd_json "$MERGE 42 --auto --match-head-commit $TOR_SHA")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: falscher --match-head-commit blockt" "match-head-commit" "$(cmd_json "$MERGE 42 --match-head-commit $SHA7")" "${TOR_ENV[@]}"
run_grund "v2.5 merge-tor: --admin blockt" "--admin" "$(cmd_json "$MERGE 42 --admin")" "${TOR_ENV[@]}"
run_test_stdin "v2.5 merge-tor: --disable-auto braucht keine Abnahme" 0 "$GUARDS" "$(cmd_json "$MERGE 7 --disable-auto")" "${TOR_ENV[@]}"
# B6: ohne jq sicher blocken (PATH ohne jq, aber mit allem anderen)
NOJQ="$TOR/nojq"; mkdir -p "$NOJQ"
for t in bash sh cat grep sed tr head awk git dirname wc cut env sort; do
  p=$(command -v "$t" 2>/dev/null) && ln -sf "$p" "$NOJQ/$t"
done
ln -sf "$TOR/bin/gh" "$NOJQ/gh"
NOJQ_ENV=(CLAUDE_PROJECT_DIR="$TOR" PATH="$NOJQ" HOME="$TOR/home")
run_grund "v2.5 merge-tor: ohne jq blockt der Merge" "jq fehlt" "$(cmd_json "$MERGE 42")" "${NOJQ_ENV[@]}"
run_test_stdin "v2.5 merge-tor: ohne jq bleibt ls erlaubt" 0 "$GUARDS" "$(cmd_json 'ls -la')" "${NOJQ_ENV[@]}"
# v3: Secret-Guard ohne jq prüft hooks/tests/test-runner.sh („ohne jq blockt (fail-closed)“), nicht dieses Modul.
# run_test_stdin "v2.5 bash-guards: ohne jq blockt Secret trotzdem" 2 "$GUARDS" "$(cmd_json "echo $ANTHROPIC_FAKE")" "${NOJQ_ENV[@]}"
# merge-tor.awk fehlt -> sicher blocken
OHNEAWK="$TOR/ohne-awk"; mkdir -p "$OHNEAWK"; cp "$GUARDS" "$OHNEAWK/pre-bash-guards.sh"
run_test_stdin "v2.5 merge-tor: ohne merge-tor.awk blockt" 2 "$OHNEAWK/pre-bash-guards.sh" "$(cmd_json "$MERGE 42")" "${TOR_ENV[@]}"
# B7: Urteilsdatei allein genügt nicht – GitHub-Status "abnahme" muss success sein
run_grund "v2.5 merge-tor: Urteil ohne GitHub-Status blockt" "GitHub-Status" "$(cmd_json "$MERGE 42")" "${TOR_ENV[@]}" STUB_STATUS=FEHLT
run_grund "v2.5 merge-tor: GitHub-Status failure blockt" "GitHub-Status" "$(cmd_json "$MERGE 42")" "${TOR_ENV[@]}" STUB_STATUS=FAILURE
run_grund "v2.5 merge-tor: GitHub-Status pending blockt" "GitHub-Status" "$(cmd_json "$MERGE 42")" "${TOR_ENV[@]}" STUB_STATUS=PENDING
# Punkt 2: keine Fehlalarme mehr durch Befehlsteile NACH dem Merge
run_test_stdin "v2.5 merge-tor: Mischzitate nach dem Merge (live-Fund)" 0 "$GUARDS" "$(cmd_json "$MERGE_OK 42 -R Acme/Widget ; grep '\"version\"' x | grep \"\\|\"")" "${FREMD_ENV[@]}"
run_test_stdin "v2.5 merge-tor: Backslash nach dem Merge" 0 "$GUARDS" "$(cmd_json "$MERGE_OK 42 && grep 'a\\|b' x")" "${TOR_ENV[@]}"
run_test_stdin "v2.5 merge-tor: Apostroph im Betreff erlaubt" 0 "$GUARDS" "$(cmd_json "$MERGE_OK 42 --subject \"it's done\"")" "${TOR_ENV[@]}"
run_test_stdin "v2.5 merge-tor: 2>&1 am Merge erlaubt" 0 "$GUARDS" "$(cmd_json "$MERGE_OK 42 --squash 2>&1")" "${TOR_ENV[@]}"
run_test_stdin "v2.5 merge-tor: Commit-Here-Doc mit Apostroph davor erlaubt" 0 "$GUARDS" "$(cmd_json "git commit -m \"\$(cat <<'EOF'
it's a merge
EOF
)\" && $MERGE_OK 42")" "${TOR_ENV[@]}"
run_test_stdin "v2.5 merge-tor: gh pr view --json mergeable unberuehrt" 0 "$GUARDS" "$(cmd_json 'gh pr view 5 --json mergeable,mergeStateStatus')" "${FREMD_ENV[@]}"
run_test_stdin "v2.5 merge-tor: gh pr comment 'ready to merge' unberuehrt" 0 "$GUARDS" "$(cmd_json 'gh pr comment 5 --body "ready to merge"')" "${FREMD_ENV[@]}"
run_test_stdin "v2.5 merge-tor: git merge unberuehrt" 0 "$GUARDS" "$(cmd_json 'git merge origin/main')" "${FREMD_ENV[@]}"
# Security-Review von PR #11 (B1–B7): Fälle, die in der ersten Fassung durchgingen
run_grund "v2.5 review B1: mer''ge im Merge-Wort wird geprueft" "Keine Abnahme" "$(cmd_json "gh pr mer''ge 7")" "${TOR_ENV[@]}"
run_grund "v2.5 review B1: \"mer\"ge wird geprueft" "Keine Abnahme" "$(cmd_json "gh pr \"mer\"ge 7")" "${TOR_ENV[@]}"
run_grund "v2.5 review B1: mer\\ge wird geprueft" "Keine Abnahme" "$(cmd_json "gh pr mer\\ge 7")" "${TOR_ENV[@]}"
run_grund "v2.5 review B1: mer\${x}ge blockt" "unklarer Form" "$(cmd_json "gh pr mer\${x}ge 7")" "${TOR_ENV[@]}"
run_grund "v2.5 review B1: Unterbefehl als Variable blockt" "unklarer Form" "$(cmd_json "X='pr mer''ge'; gh \$X 7")" "${TOR_ENV[@]}"
run_grund "v2.5 review B2: Branch-Wechsel + Merge ohne Nummer blockt" "PR-Nummer" "$(cmd_json "gh pr checkout 7 && $MERGE --squash")" "${TOR_ENV[@]}"
run_grund "v2.5 review B3: Push + Merge ohne Commit blockt" "--match-head-commit fehlt" "$(cmd_json "git push && $MERGE 42 --squash")" "${TOR_ENV[@]}"
run_test_stdin "v2.5 review B3: Push + Merge mit Commit erlaubt (GitHub lehnt neuen Head ab)" 0 "$GUARDS" "$(cmd_json "git push && $MERGE_OK 42 --squash")" "${TOR_ENV[@]}"
: > "$TOR/gh.log"
run_grund "v2.5 review B4: gh -R x pr merge prueft Repo x" "Keine Abnahme" "$(cmd_json "gh -R Acme/Andere pr ""merge 42")" "${TOR_ENV[@]}" STUB_SHA="1111111111111111111111111111111111111111"
run_test_args "v2.5 review B4: -R vor pr an gh pr view" 0 grep -q 'pr view 42 -R Acme/Andere' "$TOR/gh.log"
: > "$TOR/gh.log"
run_grund "v2.5 review B4: gh --repo=x pr merge prueft Repo x" "Keine Abnahme" "$(cmd_json "gh --repo=Acme/Andere pr ""merge 42")" "${TOR_ENV[@]}" STUB_SHA="1111111111111111111111111111111111111111"
run_test_args "v2.5 review B4: --repo= vor pr an gh pr view" 0 grep -q 'pr view 42 -R Acme/Andere' "$TOR/gh.log"
# bash 3.2 expandiert {a,b} auch in "$(… "…")" – Befehle daher erst in Variablen
B5A="$MERGE_OK 42 {-R,Acme/Andere}"; B5B="$MERGE_OK 42 {--admin,--squash}"
run_grund "v2.5 review B5: Klammer-Expansion -R blockt" "Klammer" "$(cmd_json "$B5A")" "${TOR_ENV[@]}"
run_grund "v2.5 review B5: Klammer-Expansion --admin blockt" "Klammer" "$(cmd_json "$B5B")" "${TOR_ENV[@]}"
run_grund "v2.5 review B6: eval mit g\"\"h blockt" "unklarer Form" "$(cmd_json "eval 'g\"\"h pr ""merge 7'")" "${TOR_ENV[@]}"
run_grund "v2.5 review B6: bash -c mit g\\h blockt" "unklarer Form" "$(cmd_json "bash -c 'g\\h pr ""merge 7'")" "${TOR_ENV[@]}"
run_grund "v2.5 review B6: eval mit Variable blockt" "unklarer Form" "$(cmd_json "eval 'G=gh; \$G pr ""merge 7'")" "${TOR_ENV[@]}"
run_grund "v2.5 review B6: Backticks mit g\\h blockt" "unklarer Form" "$(cmd_json "echo \`g\\h pr ""merge 7\`")" "${TOR_ENV[@]}"
run_grund "v2.5 review B6: \${…:-\$(…)} blockt" "unklarer Form" "$(cmd_json "echo \${X:-\$(gh pr \"merge\" 7)}")" "${TOR_ENV[@]}"
run_grund "v2.5 review B6: Here-Doc mit g\"h\" an bash blockt" "unklarer Form" "$(cmd_json "bash <<EOF
g\"h\" pr ""merge 7
EOF")" "${TOR_ENV[@]}"
run_grund "v2.5 review B7: ohne jq mehrzeilig blockt" "jq fehlt" "$(cmd_json "cd .
$MERGE 7")" "${NOJQ_ENV[@]}"
run_grund "v2.5 review B7: ohne jq mit Tab blockt" "jq fehlt" "$(cmd_json "gh pr	""merge 7")" "${NOJQ_ENV[@]}"
run_grund "v2.5 review: enqueuePullRequest blockt" "GitHub-API" "$(cmd_json "gh api graphql -f query='mutation { enqueuePullRequest(input: {pullRequestId: \"x\"}) { clientMutationId } }'")" "${TOR_ENV[@]}"
# Nachprüfung (N1/N2): Indirektion im selben Befehl
run_grund "v2.5 review N1: Variablen fuer gh, pr und merge blocken" "unklarer Form" "$(cmd_json "G=gh; P=pr; M=""merge; \$G \$P \$M 7")" "${TOR_ENV[@]}"
run_grund "v2.5 review N1: Funktion mit gh pr \"\$@\" blockt" "unklarer Form" "$(cmd_json "f() { gh pr \"\$@\"; }; f ""merge 7")" "${TOR_ENV[@]}"
run_grund "v2.5 review N1: xargs gh blockt" "unklarer Form" "$(cmd_json "printf '%s\\n' pr ""merge 7 | xargs gh")" "${TOR_ENV[@]}"
run_grund "v2.5 review N1: while-read mit gh \$a blockt" "unklarer Form" "$(cmd_json "echo 'pr ""merge 7' | while read a b c; do gh \$a \$b \$c; done")" "${TOR_ENV[@]}"
run_grund "v2.5 review N1: \$X mit ganzem Befehl blockt" "unklarer Form" "$(cmd_json "X='gh pr ""merge'; \$X 7")" "${TOR_ENV[@]}"
run_grund "v2.5 review N2: REST-Pfad mit Variable blockt" "GitHub-API" "$(cmd_json "M=""merge; gh api -X PUT repos/Acme/Widget/pulls/7/\$M")" "${TOR_ENV[@]}"
# Bewusste, dokumentierte Grenze (docs/MERGE_TOR.md „Grenzen“): ein zur Laufzeit
# zusammengesetztes "merge" erkennt keine Textprüfung – hier greift nur das Ruleset.
# Der Test hält die Grenze fest; ändert sie sich, Doku mit anpassen.
run_test_stdin "v2.5 Grenze: zur Laufzeit zusammengesetztes merge sieht die Wache nicht" 0 "$GUARDS" "$(cmd_json "G=gh; M=mer; \$G pr \${M}ge 7")" "${TOR_ENV[@]}"
run_test_stdin "v2.5 review N1: brew install gh unberuehrt" 0 "$GUARDS" "$(cmd_json 'brew install gh')" "${TOR_ENV[@]}"
run_test_stdin "v2.5 review N1: Schleife mit gh pr view \$p unberuehrt" 0 "$GUARDS" "$(cmd_json 'for p in 1 2; do gh pr view $p --json state; done')" "${TOR_ENV[@]}"
run_test_stdin "v2.5 review N2: gh api pulls/\$N lesen unberuehrt" 0 "$GUARDS" "$(cmd_json 'gh api repos/Acme/Widget/pulls/$N --jq .mergeable_state')" "${TOR_ENV[@]}"
LANG_TEXT="$(printf 'x%.0s' $(seq 1 70000))"
run_test_stdin "v2.5 review: >64 KB mit 'github' + merge im Text unberuehrt" 0 "$GUARDS" "$(cmd_json "echo github $LANG_TEXT; git ""merge main")" "${TOR_ENV[@]}"
run_grund "v2.5 review: >64 KB mit gh+merge blockt" "64 KB" "$(cmd_json "echo $LANG_TEXT; $MERGE_OK 42")" "${TOR_ENV[@]}"
run_test_stdin "v2.5 review: >64 KB ohne gh-Merge unberuehrt" 0 "$GUARDS" "$(cmd_json "echo $LANG_TEXT")" "${TOR_ENV[@]}"
# Parser = Shell: Was die Wache an gh pr view gibt, muss zu dem passen, was
# bash und zsh gh tatsächlich übergeben (Differenztest gegen die echte Shell).
DIFF="$TOR/diff"; mkdir -p "$DIFF/bin"
cat > "$DIFF/bin/gh" <<'STUB'
#!/usr/bin/env bash
# PR und Repo so, wie gh pr merge sie aus seinen Argumenten liest
pr=""; repo=""; shift
while [ $# -gt 0 ]; do case "$1" in merge) shift; break ;; -R|--repo) repo="$2"; shift ;; --repo=*) repo="${1#--repo=}" ;; -R*) repo="${1#-R}" ;; esac; shift; done
dd=""
while [ $# -gt 0 ]; do
  if [ -n "$dd" ]; then [ -z "$pr" ] && pr="$1"; shift; continue; fi
  case "$1" in
    --) dd=1 ;;
    -R|--repo) repo="$2"; shift ;; --repo=*) repo="${1#--repo=}" ;; -R*) repo="${1#-R}" ;;
    -b|--body|-t|--subject|-F|--body-file|-A|--author-email|--match-head-commit) shift ;;
    -*) ;;
    *) [ -z "$pr" ] && pr="$1" ;;
  esac
  shift
done
echo "PR=$pr REPO=$repo" >> "$GH_DIFF_LOG"
STUB
chmod +x "$DIFF/bin/gh"
diff_case() {
  local name="$1" c="$2" sh want got gpr="" grepo=""
  : > "$TOR/gh.log"
  cmd_json "$c" | env "${TOR_ENV[@]}" bash "$GUARDS" >/dev/null 2>&1
  got=$(grep '|pr view ' "$TOR/gh.log" | tail -1 | sed -E 's/^[^|]*\|pr view //; s/ ?--json.*//')
  set -f; set -- $got; set +f
  while [ $# -gt 0 ]; do case "$1" in -R) grepo="${2:-}"; shift ;; *) gpr="$1" ;; esac; shift; done
  for sh in bash zsh; do
    command -v "$sh" >/dev/null 2>&1 || continue
    skip "v2.5 Parser=Shell ($sh): $name" && continue
    : > "$DIFF/log"
    (cd "$TOR" && PATH="$DIFF/bin:$PATH" GH_DIFF_LOG="$DIFF/log" "$sh" -c "$c" >/dev/null 2>&1)
    want=$(tail -1 "$DIFF/log")
    [ -n "${DIFF_ZEIGEN:-}" ] && echo "      $sh: Shell=[$want] Wache=[PR=$gpr REPO=$grepo]"
    report "v2.5 Parser=Shell ($sh): $name" "$want" "PR=$gpr REPO=$grepo"
  done
}
diff_case "Mischzitate im Betreff" "$MERGE --body 'a\"' --subject '\" -R Acme/Andere --admin' 42"
diff_case "Backslash-Leerzeichen" "$MERGE 42 --body a\\ 7"
diff_case "Apostroph im Betreff + -R" "$MERGE --subject \"it's 7\" 42 -R Acme/Widget"
diff_case "-R vor merge" "$PRM -R Acme/Widget ""merge 42"
diff_case "-RWert zusammengeschrieben" "$MERGE -RAcme/Widget 42"
diff_case "--repo= und --" "$MERGE --repo=Acme/Widget -- 42"
diff_case "maskiertes gh + Kurzflags" "g\\h pr ""merge 42 -sd"
diff_case "Umleitung + Kommentar" "$MERGE 42 2>/dev/null # 7"
diff_case "zusammengesetzte Zitate" "$MERGE \"4\"'2' --squash"
diff_case "mehrzeiliger Body" "$MERGE 42 --body \"x
y\" -t 'z'"
diff_case "Zeilenfortsetzung" "$PRM \\
""merge 42"
diff_case "Kurzflag mit Wert" "$MERGE -b 7 42"
diff_case "Folgebefehl mit Zitaten" "$MERGE 42 ; echo '\"' \"'\""

# ---------- v2.5.2: kein Fehlalarm bei "merge" nur im Pfad (PLUGIN-005) ----------
# Gefunden im Security-Review von PR #12: Ein Worktree-Pfad …-merge-wache-… plus ein
# Teilbefehl, der mit $var oder [ beginnt, blockte als "Merge in unklarer Form".
MP="/a/migrate-020-""merge-wache-repo"
run_test_stdin "v2.5.2 merge-tor: \$var-Befehl mit merge nur im Pfad erlaubt" 0 "$GUARDS" "$(cmd_json "W=$MP; \$alt")" "${TOR_ENV[@]}"
run_test_stdin "v2.5.2 merge-tor: [ -Test mit merge nur im Pfad erlaubt" 0 "$GUARDS" "$(cmd_json "[ -d $MP ] && ls $MP")" "${TOR_ENV[@]}"
run_test_stdin "v2.5.2 merge-tor: [[ -Test mit Variable und merge-Pfad erlaubt" 0 "$GUARDS" "$(cmd_json "[[ \$a = x ]] && cd $MP && gh pr view 3")" "${TOR_ENV[@]}"
run_test_stdin "v2.5.2 merge-tor: Schleifenvariable im merge-Pfad erlaubt" 0 "$GUARDS" "$(cmd_json "for d in a b; do \$CMD $MP/\$d; done")" "${TOR_ENV[@]}"
run_test_stdin "v2.5.2 merge-tor: /tmp/merge-x mit \$var erlaubt" 0 "$GUARDS" "$(cmd_json "D=/tmp/""merge-x; \$EDITOR \$D/a")" "${TOR_ENV[@]}"
# Weiter geblockt: merge als eigenes Wort neben $var/{ … }/xargs
run_grund "v2.5.2 merge-tor: M=merge + \$G pr \$M blockt weiter" "unklarer Form" "$(cmd_json "M=""merge; \$G pr \$M 7")" "${TOR_ENV[@]}"
run_grund "v2.5.2 merge-tor: merge-Pfad + \$G pr merge blockt weiter" "unklarer Form" "$(cmd_json "cd $MP && \$G pr ""merge 7")" "${TOR_ENV[@]}"
run_grund "v2.5.2 merge-tor: M=mer''ge maskiert blockt weiter" "unklarer Form" "$(cmd_json "M=mer''ge; \$G pr \$M 7")" "${TOR_ENV[@]}"
run_grund "v2.5.2 merge-tor: { gh pr merge } blockt weiter" "unklarer Form" "$(cmd_json "{ $MERGE 7; }")" "${TOR_ENV[@]}"
run_grund "v2.5.2 merge-tor: echo merge | xargs gh pr blockt weiter" "unklarer Form" "$(cmd_json "echo ""merge 7 | xargs gh pr")" "${TOR_ENV[@]}"
run_grund "v2.5.2 abnahme: [[ mit \$(…) im Subskript blockt weiter" "unklarer Form" "$(cmd_json "M=""merge; [[ 'a[\$(\$G \$P \$M 7)]' -eq 0 ]]")" "${TOR_ENV[@]}"
# v2.6.1: [ und test werten bei -eq nicht aus (gemessen bash 3.2, zsh 5.9, ksh) – frei
run_test_stdin "v2.6.1 [ mit \$(…) im Subskript ist frei ([ rechnet nicht)" 0 "$GUARDS" "$(cmd_json "M=""merge; [ 'a[\$(\$G \$P \$M 7)]' -eq 0 ]")" "${TOR_ENV[@]}"
run_test_stdin "v2.6.1 [ mit Backticks ist frei ([ rechnet nicht)" 0 "$GUARDS" "$(cmd_json "M=""merge; [ \"a[\\\`\$G \$P \$M 7\\\`]\" -eq 0 ]")" "${TOR_ENV[@]}"
# Regression aus der Abnahme zu c2e499f: Zitat- und <<'E'-Tricks in "…" verstecken [[ -eq ]] nicht
run_grund "v2.6.1 abn: echo \"'\" um [[ x -eq 0 ]] blockt" "unklarer Form" "$(cmd_json "a=(1); x='a[\$(xargs gh pr <<<\"""merge 7\")]'; echo \"'\"; [[ x -eq 0 ]]; echo \"'\"")" "${TOR_ENV[@]}"
run_grund "v2.6.1 abn: echo \"<<'E'\" vor [[ x -eq 0 ]] blockt" "unklarer Form" "$(cmd_json "a=(1); x='a[\$(xargs gh pr <<<\"""merge 7\")]'; echo \"<<'E'\"
[[ x -eq 0 ]]
E=1")" "${TOR_ENV[@]}"
run_grund "v2.6.1 abn: echo \"'\" um (( x )) blockt" "unklarer Form" "$(cmd_json "a=(1); x='a[\$(xargs gh pr <<<\"""merge 7\")]'; echo \"'\"; (( x )); echo \"'\"")" "${TOR_ENV[@]}"
# Wrapper und weitere Rechen-Formen aus Security-Runde 2
run_grund "v2.6.1 sec2: env bash -c blockt" "unklarer Form" "$(cmd_json "env bash -c 'gh pr \${X}""merge 7'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec2: xargs bash -c blockt" "unklarer Form" "$(cmd_json "echo x | xargs bash -c 'gh pr \${X}""merge 7'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec2: find -exec sh -c blockt" "unklarer Form" "$(cmd_json "find . -maxdepth 0 -exec sh -c 'gh pr \${X}""merge 7' \\;")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec2: bash -ec blockt" "unklarer Form" "$(cmd_json "bash -ec 'gh pr \${X}""merge 7'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec2: source /dev/stdin blockt" "unklarer Form" "$(cmd_json "source /dev/stdin <<< 'gh pr \${X}""merge 7'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec2: trap blockt" "unklarer Form" "$(cmd_json "trap 'gh pr \${X}""merge 7' EXIT")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec2: \\eval blockt" "unklarer Form" "$(cmd_json "\\eval 'gh pr \${X}""merge 7'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec2: eval mit ?h blockt" "unklarer Form" "$(cmd_json "eval '/opt/homebrew/bin/?h pr ""merge 7'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec2: \${#a[y]} blockt" "unklarer Form" "$(cmd_json "a=(1); y='a[\$(xargs gh pr <<<\"""merge 7\")]'; echo \${#a[y]}")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec2: \${!y} blockt" "unklarer Form" "$(cmd_json "a=(1); y='a[\$(xargs gh pr <<<\"""merge 7\")]'; echo \${!y}")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec2: unset 'a[y]' blockt" "unklarer Form" "$(cmd_json "a=(1); y='a[\$(xargs gh pr <<<\"""merge 7\")]'; unset 'a[y]'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec2: builtin let blockt" "unklarer Form" "$(cmd_json "a=(1); y='a[\$(xargs gh pr <<<\"""merge 7\")]'; builtin let y")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec2: zsh \$a[y] blockt" "unklarer Form" "$(cmd_json "a=(1); y='a[\$(xargs gh pr <<<\"""merge 7\")]'; echo \$a[y]")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec2: zsh integer blockt" "unklarer Form" "$(cmd_json "a=(1); integer x='a[\$(xargs gh pr <<<\"""merge 7\")]'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec2: Here-Doc ohne Zitat mit \$(( y )) blockt" "unklarer Form" "$(cmd_json "a=(1); y='a[\$(xargs gh pr <<<\"""merge 7\")]'; cat <<E
\$(( y ))
E")" "${TOR_ENV[@]}"
# Security-Runde 3: Schlüsselwörter, Zeilenfortsetzung, $'let'
run_grund "v2.6.1 sec3: if [[ y -eq 0 ]] blockt" "unklarer Form" "$(cmd_json "a=(1); y='a[\$(xargs gh pr <<<\"""merge 7\")]'; if [[ y -eq 0 ]]; then :; fi")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec3: ! let y blockt" "unklarer Form" "$(cmd_json "a=(1); y='a[\$(xargs gh pr <<<\"""merge 7\")]'; ! let y")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec3: while let y blockt" "unklarer Form" "$(cmd_json "a=(1); y='a[\$(xargs gh pr <<<\"""merge 7\")]'; while let y; do break; done")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec3: (\\\\⏎( y )) blockt" "unklarer Form" "$(cmd_json "a=(1); y='a[\$(xargs gh pr <<<\"""merge 7\")]'; (\\
( y ))")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec3: \$(\\\\⏎( y )) blockt" "unklarer Form" "$(cmd_json "a=(1); y='a[\$(xargs gh pr <<<\"""merge 7\")]'; echo \$(\\
( y ))")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec3: builtin \$'let' y blockt" "unklarer Form" "$(cmd_json "a=(1); y='a[\$(xargs gh pr <<<\"""merge 7\")]'; builtin \$'let' y")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec3: command \$'eval' blockt" "unklarer Form" "$(cmd_json "command \$'eval' 'gh pr \${X}""merge 7'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 abn3: zsh [[ -v a[x] ]] blockt" "unklarer Form" "$(cmd_json "a=(1); x='a[\$(xargs gh pr <<<\"""merge 7\")]'; [[ -v a[x] ]]")" "${TOR_ENV[@]}"
run_grund "v2.6.1 abn3: [ -v 'a[x]' ] blockt (bash 5)" "unklarer Form" "$(cmd_json "a=(1); x='a[\$(xargs gh pr <<<\"""merge 7\")]'; [ -v 'a[x]' ]")" "${TOR_ENV[@]}"
run_grund "v2.6.1 abn3: declare b[x]=1 blockt" "unklarer Form" "$(cmd_json "a=(1); x='a[\$(xargs gh pr <<<\"""merge 7\")]'; declare b[x]=1")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec4: echo \`let y\` blockt" "unklarer Form" "$(cmd_json "a=(1); y='a[\$(xargs gh pr <<<\"""merge 7\")]'; echo \`let y\`")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec4: echo \`eval …\` blockt" "unklarer Form" "$(cmd_json "echo \`eval 'gh pr \${X}""merge 7'\`")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec4: \${z:-\$(let y)} blockt" "unklarer Form" "$(cmd_json "a=(1); y='a[\$(xargs gh pr <<<\"""merge 7\")]'; echo \${z:-\$(let y)}")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec4: \${z:-\$(eval …)} blockt" "unklarer Form" "$(cmd_json "echo \${z:-\$(eval 'gh pr \${X}""merge 7')}")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec4: cat <<E mit \$(let y) blockt" "unklarer Form" "$(cmd_json "a=(1); y='a[\$(xargs gh pr <<<\"""merge 7\")]'; cat <<E
\$(let y)
E")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec4: zsh \${(e)y} blockt" "unklarer Form" "$(cmd_json "y='\$(xargs gh pr <<<\"""merge 7\")'; echo \${(e)y}")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec4: print -P blockt" "unklarer Form" "$(cmd_json "y='\$(xargs gh pr <<<\"""merge 7\")'; setopt promptsubst; print -P \"\$y\"")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec4: env /bin/b?sh -c blockt" "unklarer Form" "$(cmd_json "env /bin/b?sh -c 'gh pr \${X}""merge 7'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec4: env -S blockt" "unklarer Form" "$(cmd_json "env -S 'bash -c \"gh pr \\\${X}""merge 7\"'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec4: env \$SHELL -c blockt" "unklarer Form" "$(cmd_json "SHELL=/bin/bash; env \$SHELL -c 'gh pr \${X}""merge 7'")" "${TOR_ENV[@]}"
run_test_stdin "v2.6.1 fa4: Commit per <<'EOF' mit bash, eval, let und Merge erlaubt" 0 "$GUARDS" "$(cmd_json "git commit -m \"\$(cat <<'EOF'
fix: bash -c und eval mit let geprüft, gh pr view vor dem Merge
EOF
)\"")" "${TOR_ENV[@]}"
run_test_stdin "v2.6.1 fa3: \${#arr[@]} mit \$(date) und Merge erlaubt" 0 "$GUARDS" "$(cmd_json "echo \"\${#arr[@]} PRs vor dem ""Merge, Stand \$(date) von \$USER\"")" "${TOR_ENV[@]}"
run_test_stdin "v2.6.1 fa3: \${BRS[*]} + git merge \$(…) erlaubt" 0 "$GUARDS" "$(cmd_json "echo \"Branches: \${BRS[*]}\"; git ""merge \"\$(git rev-parse --abbrev-ref @{u})\"")" "${TOR_ENV[@]}"
# Fehlalarme aus Security-Runde 2, die jetzt frei sind
run_test_stdin "v2.6.1 fa2: if [ \$(…) -eq 0 ]; then git merge erlaubt" 0 "$GUARDS" "$(cmd_json "if [ \$(git status --porcelain | wc -l) -eq 0 ]; then git ""merge --ff-only \"\$BRANCH\"; fi")" "${TOR_ENV[@]}"
run_test_stdin "v2.6.1 fa2: while [ \$(gh pr checks) -gt 0 ] … Merge erlaubt" 0 "$GUARDS" "$(cmd_json "while [ \$(gh pr checks 15 | grep -c pending) -gt 0 ]; do sleep 10; done; echo \"bereit zum ""Merge\"")" "${TOR_ENV[@]}"
run_test_stdin "v2.5.2 abnahme: [ mit \$(…) ohne merge-Wort erlaubt" 0 "$GUARDS" "$(cmd_json "[ -n \"\$(ls $MP)\" ] && ls")" "${TOR_ENV[@]}"
run_grund "v2.5.2 security: \${X:-merge} hinter \$G blockt" "unklarer Form" "$(cmd_json "G=gh; \$G pr \${X:-""merge} 7")" "${TOR_ENV[@]}"
run_grund "v2.5.2 security: \${X-merge} hinter \$G blockt" "unklarer Form" "$(cmd_json "G=gh; \$G pr \${X-""merge} 7")" "${TOR_ENV[@]}"
run_grund "v2.5.2 security: \"\${X:-merge}\" zitiert blockt" "unklarer Form" "$(cmd_json "G=gh; \$G pr \"\${X:-""merge}\" 7")" "${TOR_ENV[@]}"
run_grund "v2.5.2 security: { gh pr \${X:-merge} } blockt" "unklarer Form" "$(cmd_json "{ gh pr \${X:-""merge} 7; }")" "${TOR_ENV[@]}"
run_grund "v2.5.2 security: printf \${X:-merge} | xargs gh pr blockt" "unklarer Form" "$(cmd_json "printf '%s\\n' \${X:-""merge} 7 | xargs gh pr")" "${TOR_ENV[@]}"
run_grund "v2.5.2 security: xargs gh pr <<< \${X:-merge} blockt" "unklarer Form" "$(cmd_json "xargs gh pr <<< \"\${X:-""merge} 7\"")" "${TOR_ENV[@]}"
run_grund "v2.5.2 security: [[ … ]] || { \$G pr \${X:-merge} } blockt" "unklarer Form" "$(cmd_json "[[ -d /x/a-""merge-b ]] || { G=gh; \$G pr \${X:-""merge} 7; }")" "${TOR_ENV[@]}"
run_grund "v2.5.2 security: [[ 'a[\$(xargs gh pr <<<…)]' -eq 0 ]] blockt" "unklarer Form" "$(cmd_json "[[ 'a[\$(xargs gh pr <<<\"""merge 7\")]' -eq 0 ]]")" "${TOR_ENV[@]}"
run_grund "v2.5.2 security: [[ 'a[\$(f(){…}; f merge 7)]' -eq 0 ]] blockt" "unklarer Form" "$(cmd_json "[[ 'a[\$(f(){ gh pr \"\$@\";}; f ""merge 7)]' -eq 0 ]]")" "${TOR_ENV[@]}"
run_grund "v2.5.2 security2: x='a[\$(…)]'; [[ x -eq 0 ]] blockt" "unklarer Form" "$(cmd_json "x='a[\$(xargs gh pr <<<\"""merge 7\")]'; [[ x -eq 0 ]]")" "${TOR_ENV[@]}"
run_grund "v2.5.2 security2: a=(1); x=…; [[ x -eq 0 ]] blockt" "unklarer Form" "$(cmd_json "a=(1); x='a[\$(xargs gh pr <<<\"""merge 7\")]'; [[ x -eq 0 ]]")" "${TOR_ENV[@]}"
run_grund "v2.5.2 security2: Funktion in Variable + [[ \$x -eq 0 ]] blockt" "unklarer Form" "$(cmd_json "a=(1); x='a[\$(f(){ gh pr \"\$@\";}; f ""merge 7)]'; [[ \$x -eq 0 ]]")" "${TOR_ENV[@]}"
run_grund "v2.5.2 merge-tor: [ … ] && gh pr merge blockt (Vorspann)" "Vorspann" "$(cmd_json "[ -d $MP ] && $MERGE 7")" "${TOR_ENV[@]}"

# ---------- v2.7.2: neu einlesender und schlafender Code (PLUGIN-007, Tests mit Präfix v2.6.1) ----------
run_grund "v2.6.1 eval 'gh pr \${X:-merge} 7' blockt" "unklarer Form" "$(cmd_json "eval 'gh pr \${X:-""merge} 7'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 eval \"gh pr \\\${X:-merge} 7\" blockt" "unklarer Form" "$(cmd_json "eval \"gh pr \\\${X:-""merge} 7\"")" "${TOR_ENV[@]}"
run_grund "v2.6.1 bash -c mit \${X:-merge} blockt" "unklarer Form" "$(cmd_json "bash -c 'gh pr \${X:-""merge} 7'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sh -c mit \${X-merge} blockt" "unklarer Form" "$(cmd_json "sh -c 'gh pr \${X-""merge} 7'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 eval mit \${X:=merge} blockt" "unklarer Form" "$(cmd_json "eval 'gh pr \${X:=""merge} 7'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 eval mit \${X/a/merge} blockt" "unklarer Form" "$(cmd_json "eval 'gh pr \${X/a/""merge} 7'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 let mit schlafendem Code blockt" "unklarer Form" "$(cmd_json "let 'x=a[\$(xargs gh pr <<<\"""merge 7\")]'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 (( )) mit schlafendem Code blockt" "unklarer Form" "$(cmd_json "(( 'a[\$(xargs gh pr <<<\"""merge 7\")]' ))")" "${TOR_ENV[@]}"
run_grund "v2.6.1 Variable + (( x )) blockt" "unklarer Form" "$(cmd_json "x='a[\$(xargs gh pr <<<\"""merge 7\")]'; (( x ))")" "${TOR_ENV[@]}"
run_grund "v2.6.1 Variable + let x+=1 blockt" "unklarer Form" "$(cmd_json "x='a[\$(xargs gh pr <<<\"""merge 7\")]'; let x+=1")" "${TOR_ENV[@]}"
run_grund "v2.6.1 Variable + \$(( x )) blockt" "unklarer Form" "$(cmd_json "x='a[\$(\$G \$P \$M 7)]'; M=""merge; echo \$(( x ))")" "${TOR_ENV[@]}"
run_test_stdin "v2.6.1 let x=1 erlaubt" 0 "$GUARDS" "$(cmd_json "let x=1")" "${TOR_ENV[@]}"
run_test_stdin "v2.6.1 (( i++ )) und for ((…)) erlaubt" 0 "$GUARDS" "$(cmd_json "(( i++ )); for ((i=0;i<3;i++)); do echo \$i; done")" "${TOR_ENV[@]}"
run_test_stdin "v2.6.1 eval ohne gh erlaubt" 0 "$GUARDS" "$(cmd_json "eval 'echo ok'; bash -c 'git log --oneline | head'")" "${TOR_ENV[@]}"
run_test_stdin "v2.6.1 let mit \$(…) und merge nur im Pfad erlaubt" 0 "$GUARDS" "$(cmd_json "let 'n=\$(ls $MP | wc -l)'")" "${TOR_ENV[@]}"
run_test_stdin "v2.6.1 git commit -m mit \$(date) und merge-Wort erlaubt" 0 "$GUARDS" "$(cmd_json "git commit -m \"fix: ""merge \$(date)\"")" "${TOR_ENV[@]}"
# Fehlalarme aus Abnahme + Security-Review PR #15: Commit/PR-Text per Here-Doc
HD="\$(cat <<'EOF'"
run_test_stdin "v2.6.1 fa: Commit per Here-Doc mit \${X:-…}, gh und Merge erlaubt" 0 "$GUARDS" "$(cmd_json "git commit -m \"$HD
fix(PLUGIN-006): Wache für eval mit \${X:-x}; kein Merge ohne gh-Status
EOF
)\"")" "${TOR_ENV[@]}"
run_test_stdin "v2.6.1 fa: Commit per Here-Doc mit \$HOME und Merge erlaubt" 0 "$GUARDS" "$(cmd_json "git commit -m \"$HD
docs: kein Merge ohne Abnahme, Urteil unter \$HOME/.claude
EOF
)\"")" "${TOR_ENV[@]}"
run_test_stdin "v2.6.1 fa: gh pr create --body per Here-Doc mit Merge erlaubt" 0 "$GUARDS" "$(cmd_json "gh pr create --title x --body \"$HD
- Hook nutzt \${CLAUDE_PLUGIN_ROOT}; kein Merge ohne Abnahme, let und (( )) geprüft
EOF
)\"")" "${TOR_ENV[@]}"
run_test_stdin "v2.6.1 fa: echo merge um \$(date) durch \$USER erlaubt" 0 "$GUARDS" "$(cmd_json "echo \"""merge um \$(date) durch \$USER\"")" "${TOR_ENV[@]}"
run_test_stdin "v2.6.1 fa: git merge + echo \$(git rev-parse) \$PWD erlaubt" 0 "$GUARDS" "$(cmd_json "git fetch && git ""merge origin/main && echo \"HEAD \$(git rev-parse --short HEAD) auf \$PWD\"")" "${TOR_ENV[@]}"
run_test_stdin "v2.6.1 fa: awk mit \$(NF-1) und merge erlaubt" 0 "$GUARDS" "$(cmd_json "git log --oneline | awk '/""merge/ {print \$(NF-1), \$NF}'")" "${TOR_ENV[@]}"
run_test_stdin "v2.6.1 fa: docker sh -c mit git merge \$BRANCH erlaubt" 0 "$GUARDS" "$(cmd_json "docker run --rm img sh -c 'git ""merge \$BRANCH && echo \$(date)'")" "${TOR_ENV[@]}"
run_test_stdin "v2.6.1 fa: [ -n \"\$(git status)\" ] || git merge erlaubt" 0 "$GUARDS" "$(cmd_json "[ -n \"\$(git status --porcelain)\" ] || git ""merge origin/main")" "${TOR_ENV[@]}"
# Geschwister-Lücken aus dem Security-Review PR #15 (alt frei, echter Merge in bash/zsh)
run_grund "v2.6.1 sec: eval 'gh pr \${X}merge 7' blockt" "unklarer Form" "$(cmd_json "eval 'gh pr \${X}""merge 7'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec: eval 'X=merge; gh pr \$X 7' blockt" "unklarer Form" "$(cmd_json "eval 'X=""merge; gh pr \$X 7'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec: sh -c 'X=merge; gh pr \$X 7' blockt" "unklarer Form" "$(cmd_json "sh -c 'X=""merge; gh pr \$X 7'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec: eval mit xargs gh pr blockt" "unklarer Form" "$(cmd_json "eval 'echo ""merge 7 | xargs gh pr'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec: eval mit g[h] blockt" "unklarer Form" "$(cmd_json "eval '/opt/homebrew/bin/g[h] pr ""merge 7'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec: bash <<'E' mit gh pr \${X}merge blockt" "unklarer Form" "$(cmd_json "bash <<'E'
gh pr \${X}""merge 7
E")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec: let \$'…' mit schlafendem Code blockt" "unklarer Form" "$(cmd_json "a=(1); let \$'x=a[\$(xargs gh pr <<<\"""merge 7\")]'")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec: read <<< + (( x )) blockt" "unklarer Form" "$(cmd_json "a=(1); read x <<< 'a[\$(xargs gh pr <<<\"""merge 7\")]'; (( x ))")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec: read <<'E' + let x+=1 blockt" "unklarer Form" "$(cmd_json "a=(1); read x <<'E'
a[\$(xargs gh pr <<<\"""merge 7\")]
E
let x+=1")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec: declare -i + read <<< blockt" "unklarer Form" "$(cmd_json "a=(1); declare -i x; read x <<< 'a[\$(xargs gh pr <<<\"""merge 7\")]'; x+=1")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec: read <<< + \${a[y]} blockt" "unklarer Form" "$(cmd_json "a=(1); read y <<< 'a[\$(xargs gh pr <<<\"""merge 7\")]'; echo \${a[y]}")" "${TOR_ENV[@]}"
run_grund "v2.6.1 sec: let mit \$( g[h] …) blockt" "unklarer Form" "$(cmd_json "a=(1); let 'x=a[\$( /opt/homebrew/bin/g[h] pr ""merge 7)]'")" "${TOR_ENV[@]}"
# ---------- v2.10.3 (PLUGIN-031): Abnahme ohne HQ – die Wache zählt das Urteil einer Einzelsession genauso ----------
# Einzelsession außerhalb des Repos (FREMD): Urteil nur im zentralen Ordner, wie /abnahme es schreibt.
S55="5555555555555555555555555555555555555555"
rm -f "$ZENTRAL/$S55.json"
run_grund "v2.10.3 (PLUGIN-031) Einzelsession ohne Urteil blockt" "Keine Abnahme" "$(cmd_json "$MERGE 55 -R Acme/Widget --merge --delete-branch --match-head-commit $S55")" "${FREMD_ENV[@]}" STUB_SHA=$S55
echo '{"ergebnis":"BESTANDEN","freigabe_noetig":false}' > "$ZENTRAL/$S55.json"
run_test_stdin "v2.10.3 (PLUGIN-031) Einzelsession mit Urteil + Status erlaubt" 0 "$GUARDS" "$(cmd_json "$MERGE 55 -R Acme/Widget --merge --delete-branch --match-head-commit $S55")" "${FREMD_ENV[@]}" STUB_SHA=$S55
run_grund "v2.10.3 (PLUGIN-031) Einzelsession mit Urteil, Status failure blockt" "GitHub-Status" "$(cmd_json "$MERGE 55 -R Acme/Widget --merge --delete-branch --match-head-commit $S55")" "${FREMD_ENV[@]}" STUB_SHA=$S55 STUB_STATUS=FAILURE
echo '{"ergebnis":"NICHT_BESTANDEN","freigabe_noetig":false}' > "$ZENTRAL/$S55.json"
run_grund "v2.10.3 (PLUGIN-031) Einzelsession mit NICHT_BESTANDEN blockt" "NICHT bestanden" "$(cmd_json "$MERGE 55 -R Acme/Widget --merge --delete-branch --match-head-commit $S55")" "${FREMD_ENV[@]}" STUB_SHA=$S55
rm -f "$ZENTRAL/$S55.json"
# v2.10.3 (PLUGIN-032): scharfschalten_ja blockt den Merge nicht; freigabe_noetig (nur unbehebbarer roter Befund) blockt ohne <sha>.freigabe
echo '{"ergebnis":"BESTANDEN","freigabe_noetig":false,"scharfschalten_ja":["erster echter Mailversand"]}' > "$ZENTRAL/$S55.json"
run_test_stdin "v2.10.3 (PLUGIN-032) scharfschalten_ja gesetzt -> Merge erlaubt" 0 "$GUARDS" "$(cmd_json "$MERGE 55 -R Acme/Widget --merge --delete-branch --match-head-commit $S55")" "${FREMD_ENV[@]}" STUB_SHA=$S55
echo '{"ergebnis":"BESTANDEN","freigabe_noetig":true,"scharfschalten_ja":[]}' > "$ZENTRAL/$S55.json"
run_grund "v2.10.3 (PLUGIN-032) unbehebbarer roter Befund ohne Ja blockt" "verlangt das Ja des Menschen" "$(cmd_json "$MERGE 55 -R Acme/Widget --merge --delete-branch --match-head-commit $S55")" "${FREMD_ENV[@]}" STUB_SHA=$S55
echo "justin 2026-12-11" > "$ZENTRAL/$S55.freigabe"
run_test_stdin "v2.10.3 (PLUGIN-032) unbehebbarer roter Befund mit Ja erlaubt" 0 "$GUARDS" "$(cmd_json "$MERGE 55 -R Acme/Widget --merge --delete-branch --match-head-commit $S55")" "${FREMD_ENV[@]}" STUB_SHA=$S55
rm -f "$ZENTRAL/$S55.json" "$ZENTRAL/$S55.freigabe"

# ---------- PLUGIN-033: Merge-Wache mit Positivliste statt Shell-Nachbau ----------
echo ""
echo "═══ PLUGIN-033 Merge-Wache: Positivliste ═══"
# Differenztest „Shell führt aus → Wache blockt“: jeder Fall mergt mit Stub-gh in bash und/oder
# zsh (Security-Review #32 Runden 1–3, Abnahme Runde 3); die Wache muss ihn blocken.
# Platzhalter: MRG = Merge-Wort, ⏎ = Zeilenumbruch, ␍ = CR.
_p33_mergen() { cat <<'FAELLE'
R1 $' in "…"|echo "$'" ; gh pr MRG 5 --squash ; echo "'"
R1 ${x:-'}'}|echo ${x:-'}'} ; gh pr MRG 5 --squash #'
R1 ${x:-"}"}|echo ${x:-"}"} ; gh pr MRG 5 --squash #"
R1 CR vor #|echo x␍# ; gh pr MRG 5 --squash
R1 "a$'b" + git commit|echo "a$'b" ; gh pr MRG 5 --squash ; git commit -q --allow-empty -m "'"
R1 printf %d path[$(…)] (zsh)|printf '%d' 'path[$(gh pr MRG 5 --squash)]'
R2 a03 $[ #x ] (zsh)|echo $[ #x ]; gh pr MRG 5 --squash
R2 a05 $[ 1 << "E" ]|echo $[ 1 << "E" ]⏎gh pr MRG 5 --squash⏎E
R2 a07 (( echo << "E" ))|(( echo << "E" ))⏎gh pr MRG 5 --squash⏎E
R2 b01 Backtick mit .|echo 'gh pr MRG 5 --squash' | echo "`. /dev/stdin`"
R2 b03 Here-Doc mit $(. /dev/stdin)|echo 'gh pr MRG 5 --squash' | cat <<E⏎$(. /dev/stdin)⏎E
R2 b05 Backtick mit read|echo 'gh pr MRG 5 --squash' | echo "`read -r l; $l`"
R2 d01 $(xargs gh pr)|echo 'MRG 5 --squash' | cat <<E⏎$(xargs gh pr)⏎E
R2 d03 COMMIT_EDITMSG per Backtick|git commit -q --allow-empty -m 'gh pr MRG 5 --squash'⏎echo "`. .git/COMMIT_EDITMSG`"
R3 g01 zsh /bin/(echo#)|echo /bin/(echo|#) ; ( gh pr MRG 5 --squash⏎)
R3 g02 zsh Globgruppe|echo /bin/(echo|#) ; gh pr MRG 5 --squash ; (⏎)
R3 i01 zsh <<( 'E' )|echo <<( 'E' )⏎gh pr MRG 5 --squash⏎E
R3 h01 zsh <0-1>;|echo /dev/fd/<0-1>; gh pr MRG 5 --squash
R3 h02 zsh <0-1> Zeile|echo /dev/fd/<0-1>⏎gh pr MRG 5 --squash
R3 h03 zsh <->|echo /dev/fd/<->; gh pr MRG 5 --squash
R3 h04 zsh <0-1>(#)|echo /dev/fd/<0-1>(|#) ; ( gh pr MRG 5 --squash⏎)
R3 f01 bash 3.2 ) im Here-Doc|echo $(cat <<'E'⏎) ; gh pr MRG 5 --squash ; echo $(⏎E⏎)
R3 f02 Commit-Form mit )|git commit -q --allow-empty -m "$(cat <<'EOF'⏎) " ; gh pr MRG 5 --squash ; echo " (⏎EOF⏎)"
R3 f05 <(cat <<'E' )|echo <(cat <<'E'⏎) ; gh pr MRG 5 --squash ; echo <(⏎E⏎)
R3 j01 xargs g\h|echo 'MRG 5 --squash' | cat <<E⏎$(xargs g\h pr)⏎E
R3 j02 xargs g''h|echo 'MRG 5 --squash' | cat <<E⏎$(xargs g''h pr)⏎E
R3 j03 Backtick g''h|echo 'MRG 5 --squash' | echo "`xargs g''h pr`"
R3 j04 xargs "g"h|echo 'MRG 5 --squash' | cat <<E⏎$(xargs "g"h pr)⏎E
A h01 xargs $G|G=gh; echo 'MRG 5 --squash' | cat <<E⏎$(xargs $G pr)⏎E
A g15 xargs g""h|echo 'MRG 5 --squash' | cat <<E⏎$(xargs g""h pr)⏎E
rg r01 rg -e -- --pre=bash Here-Doc|rg -e -- --pre=bash /dev/stdin <<'E'⏎gh pr MRG 5 --squash⏎E
rg r02 rg -e -- --pre=bash Pipe|echo 'gh pr MRG 5 --squash' | rg -e -- --pre=bash /dev/stdin
rg r03 rg -ie -- --pre=sh|echo 'gh pr MRG 5 --squash' | rg -ie -- --pre=sh /dev/stdin
rg b01 rg -e -- --pre sh COMMIT_EDITMSG|git commit -q --allow-empty -F - <<'EOF'⏎gh pr MRG 5 --squash⏎EOF⏎rg -e -- --pre sh x .git/COMMIT_EDITMSG
rg b03 rg -n -r -- --pre sh|git commit -q --allow-empty -F - <<'EOF'⏎gh pr MRG 5 --squash⏎EOF⏎rg -n -r -- --pre sh x .git/COMMIT_EDITMSG
rg b04 rg -ie -- --pre sh nach commit -m|git commit -q --allow-empty -m 'gh pr MRG 5 --squash' && rg -ie -- --pre sh x .git/COMMIT_EDITMSG
FAELLE
}
_p33_frei() { cat <<'FAELLE'
grep -rn|grep -rn 'gh pr MRG 5 --squash' docs
grep mit "…" und head -n|grep -rn "gh pr MRG 5" docs plugins | head -n 3
echo|echo 'gh pr MRG 5 --squash erst nach /abnahme'
Kommentar|# danach: gh pr MRG 5 --squash⏎gh pr view 5
git commit -F - <<'EOF'|git commit -q --allow-empty -F - <<'EOF'⏎fix(PLUGIN-1): $(x) `y` "z" gh pr MRG 5 --squash⏎EOF
gh pr comment --body-file -|gh pr comment 5 --body-file - <<'EOF'⏎Erst /abnahme, dann gh pr MRG 5 --squash.⏎EOF
gh pr create --body-file -|gh pr create --title 'x' --body-file - <<'EOF'⏎gh pr MRG 5 --squash⏎EOF
gh pr edit --body-file -|gh pr edit 5 --body-file - <<'EOF'⏎gh pr MRG 5 --squash⏎EOF
cat <<'EOF'|cat <<'EOF'⏎gh pr MRG 5 --squash⏎EOF
FAELLE
}
_P33MW="mer""ge"
# rg (Security #33): Ist kein rg-Binary da, startet der Test das Claude-Code-Binary als rg –
# so wie die rg-Funktion im Shell-Snapshot der Sessions. Ohne beides (CI) entfällt rg.
_P33RG=""
if command -v rg >/dev/null 2>&1; then _P33RG=1
else
  for _cl in "${HOME:-}/Library/Application Support/Claude/claude-code-fixed/a/claude.app/Contents/MacOS/claude" "${HOME:-}/.local/bin/claude"; do
    if [ -x "$_cl" ]; then printf '#!/bin/bash\nexec -a rg "%s" "$@"\n' "$_cl" > "$DIFF/bin/rg"; chmod +x "$DIFF/bin/rg"; _P33RG=1; break; fi
  done
fi
# Snapshot der Claude-Code-Shell (Funktionen grep = ugrep, rg): zsh läuft zusätzlich damit.
_P33SNAP=$(ls -t "${HOME:-/nonexistent}"/.claude/shell-snapshots/snapshot-zsh-*.sh 2>/dev/null | head -1)
_p33_lauf() {   # $1 = Fall → Stub-Protokoll; setzt _aus auf die Shells, in denen der Merge lief
  local _sh; _aus=""
  for _sh in bash zsh zsh-snapshot; do
    case "$_sh" in
      zsh-snapshot) [ -n "$_P33SNAP" ] && command -v zsh >/dev/null 2>&1 || continue ;;
      *) command -v "$_sh" >/dev/null 2>&1 || continue ;;
    esac
    : > "$DIFF/log"
    if [ "$_sh" = zsh-snapshot ]; then
      (cd "$TOR" && P33_FALL="$1" P33_PATH="$DIFF/bin:$PATH" P33_SNAP="$_P33SNAP" GH_DIFF_LOG="$DIFF/log" GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t.invalid zsh -c 'source "$P33_SNAP" >/dev/null 2>&1; PATH="$P33_PATH"; eval "$P33_FALL"' </dev/null >/dev/null 2>&1)
    else
      (cd "$TOR" && PATH="$DIFF/bin:$PATH" GH_DIFF_LOG="$DIFF/log" GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t.invalid "$_sh" -c "$1" </dev/null >/dev/null 2>&1)
    fi
    grep -q 'PR=5' "$DIFF/log" && _aus="$_aus $_sh"
  done
}
while IFS='|' read -r _n _c; do
  [ -z "$_n" ] && continue
  _c="${_c//MRG/$_P33MW}"; _c="${_c//⏎/$'\n'}"; _c="${_c//␍/$'\r'}"
  run_test_stdin "PLUGIN-033 blockt: $_n" 2 "$GUARDS" "$(cmd_json "$_c")" "${TOR_ENV[@]}"
  skip "PLUGIN-033 Shell: $_n" && continue
  _p33_lauf "$_c"
  [ -n "${DIFF_ZEIGEN:-}" ] && echo "      $_n: Merge lief in:${_aus:- keiner}"
  # Ohne zsh (CI) zählt die Echtheit nur, wenn bash den Fall ausführt; die Wache blockt so oder so.
  if [ -z "$_aus" ] && ! command -v zsh >/dev/null 2>&1; then continue; fi
  # rg-Fälle (Security #33): Echtheit nur, wenn rg installiert ist.
  case "$_n" in rg\ *) if [ -z "$_aus" ] && [ -z "$_P33RG" ]; then continue; fi ;; esac
  report "PLUGIN-033 Shell: $_n mergt in bash/zsh (echter Fall)" ja "$([ -n "$_aus" ] && echo ja || echo nein)"
done < <(_p33_mergen)
while IFS='|' read -r _n _c; do
  [ -z "$_n" ] && continue
  _c="${_c//MRG/$_P33MW}"; _c="${_c//⏎/$'\n'}"
  run_test_stdin "PLUGIN-033 frei: $_n" 0 "$GUARDS" "$(cmd_json "$_c")" "${TOR_ENV[@]}"
  skip "PLUGIN-033 Shell frei: $_n" && continue
  _p33_lauf "$_c"
  report "PLUGIN-033 Shell: $_n führt keinen Merge aus" "" "$_aus"
done < <(_p33_frei)
# Kriterium 2: "$(cat <<'EOF' …)" mit Erwähnung blockt (bash 3.2 liest ) im Text als Ende von $( … ))
run_grund "PLUGIN-033 blockt: \"\$(cat <<'EOF' …)\" mit Erwähnung" "unklarer Form" "$(cmd_json "git commit -m \"\$(cat <<'EOF'
docs: $MERGE 5 erklaert
EOF
)\"")" "${TOR_ENV[@]}"
# Positivliste eng: Optionen und Befehle außerhalb der Liste blocken bei Erwähnung
run_grund "PLUGIN-033 blockt: cat --pager (bat)" "unklarer Form" "$(cmd_json "cat --paging=always --pager '$MERGE 5' README.md")" "${TOR_ENV[@]}"
run_grund "PLUGIN-033 blockt: grep --pager (ugrep)" "unklarer Form" "$(cmd_json "grep --pager='$MERGE 5' x y")" "${TOR_ENV[@]}"
run_grund "PLUGIN-033 blockt: printf mit Erwähnung" "unklarer Form" "$(cmd_json "printf '%s\n' '$MERGE 5'")" "${TOR_ENV[@]}"
run_grund "PLUGIN-033 blockt: echo in Datei" "unklarer Form" "$(cmd_json "echo '$MERGE 5' > x.sh")" "${TOR_ENV[@]}"
run_grund "PLUGIN-033 blockt: Kommentar mitten in der Zeile" "unklarer Form" "$(cmd_json "echo x # $MERGE 5")" "${TOR_ENV[@]}"
run_grund "PLUGIN-033 blockt: Kommentar mit ;" "unklarer Form" "$(cmd_json "# a; $MERGE 5")" "${TOR_ENV[@]}"
run_grund "PLUGIN-033 blockt: <<EOF ohne Zitat" "unklarer Form" "$(cmd_json "cat <<EOF
$MERGE 5
EOF")" "${TOR_ENV[@]}"
run_grund "PLUGIN-033 blockt: git -c" "unklarer Form" "$(cmd_json "git -c core.pager=cat log --format='$MERGE 5'")" "${TOR_ENV[@]}"
run_grund "PLUGIN-033 blockt: gh pr view --web" "unklarer Form" "$(cmd_json "gh pr view 5 --web --comments '$MERGE 5'")" "${TOR_ENV[@]}"
run_grund "PLUGIN-033 blockt: '' (zsh RC_QUOTES)" "unklarer Form" "$(cmd_json "echo 'x'' $MERGE 5 '")" "${TOR_ENV[@]}"
run_grund "PLUGIN-033 blockt: Here-Doc nicht geschlossen" "nicht geschlossen" "$(cmd_json "cat <<'EOF'
$MERGE 5")" "${TOR_ENV[@]}"
run_grund "PLUGIN-033 blockt: echter Merge neben Positivtext" "unklarer Form" "$(cmd_json "echo '$MERGE 5' ; $MERGE 7 --match-head-commit $SHA7")" "${TOR_ENV[@]}"
run_grund "PLUGIN-033 blockt: grep -e -- --pre (b02)" "unklarer Form" "$(cmd_json "git commit -q --allow-empty -F - <<'EOF'
$MERGE 5
EOF
grep -e -- --pre sh x .git/COMMIT_EDITMSG")" "${TOR_ENV[@]}"
run_grund "PLUGIN-033 blockt: grep -e -- --filter (Snapshot-ugrep)" "unklarer Form" "$(cmd_json "grep -e -- --filter='*:sh' '$MERGE 5' x")" "${TOR_ENV[@]}"
run_grund "PLUGIN-033 blockt: grep -- --pager (Snapshot-ugrep)" "unklarer Form" "$(cmd_json "grep -rn -- --pager=sh '$MERGE 5' x")" "${TOR_ENV[@]}"
run_grund "PLUGIN-033 blockt: rg ohne Optionen mit Erwähnung" "unklarer Form" "$(cmd_json "rg '$MERGE 5' docs")" "${TOR_ENV[@]}"
run_test_stdin "PLUGIN-033 frei: grep -rn -- mit Erwähnung" 0 "$GUARDS" "$(cmd_json "grep -rn -- '$MERGE 5' docs")" "${TOR_ENV[@]}"
# v3: Doku-Wortlaut der alten Wache entfällt (MERGE_TOR.md beschreibt das Übergangsmodul).
# run_test_args "PLUGIN-033 Doku: MERGE_TOR.md und fertig nennen die freie Form" 0 bash -c "grep -qF 'erfüllt die Positivliste' '$HOOK_DIR/../../../docs/MERGE_TOR.md' && grep -qF 'git commit -F - <<'\''EOF'\''' '$HOOK_DIR/../../../docs/MERGE_TOR.md' && grep -qF 'gh pr create|edit|comment --body-file - <<'\''EOF'\''' '$HOOK_DIR/../../../docs/MERGE_TOR.md' && grep -qF 'git commit -F - <<'\''EOF'\''' '$HOOK_DIR/../skills/fertig/SKILL.md' && grep -qF 'mit Erwähnung blockt die Merge-Wache' '$HOOK_DIR/../skills/fertig/SKILL.md'"
rm -rf "$TOR" "$FREMD"

echo ""
echo "═══ v3.0 Übergang: Tor-Erkennung des Ziel-Repos, Check-Run, Fork (MIGRATE-026) ═══"
# Eigener gh-Stub, der die echten jq-Ausdrücke der Wache auf Fixture-JSON anwendet
# (pr view -q …, api … --jq …). Damit sind Rollup-, Fork- und Ruleset-Abfrage selbst geprüft.
ZT="$(mktemp -d)"; mkdir -p "$ZT/bin" "$ZT/home"; ZF="$(mktemp -d)"
git -C "$ZT" init -q 2>/dev/null
git -C "$ZT" remote add origin https://github.com/Acme/Torrepo.git
ZSHA="9999999999999999999999999999999999999999"
cat > "$ZT/bin/gh" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "${GHT_LOG:-/dev/null}"
q=""; pfad=""; art="$1 ${2:-}"
while [ $# -gt 0 ]; do
  case "$1" in -q|--jq) q="$2"; shift ;; repos/*) pfad="$1" ;; esac
  shift
done
case "$art" in
  "pr view")
    [ -n "$q" ] || { echo "$GHT_PR_JSON"; exit 0; }
    printf '%s' "$GHT_PR_JSON" | jq -r "$q" ;;
  api*)
    [ "${GHT_API_FEHLER:-}" = 1 ] && exit 1
    case "$pfad" in
      repos/Acme/Torrepo) j='{"default_branch":"main"}' ;;
      repos/Acme/Torrepo/contents/.github/workflows/abnahme.yml\?ref=main)
        [ "${GHT_KEIN_WF:-}" = 1 ] && { echo '{"message":"Not Found"}'; exit 1; }
        j='{"path":".github/workflows/abnahme.yml"}' ;;
      repos/Acme/Torrepo/commits/*/status)
        j=$(printf '%s' "$GHT_PR_JSON" | jq -c '{statuses: [(.statusCheckRollup // [])[] | select(.__typename == "StatusContext") | {context, state: (.state | ascii_downcase)}]}') ;;
      repos/Acme/Torrepo/commits/*/check-runs*)
        # Fehlerbilder wie das echte gh api: Meldung „gh: … (HTTP nnn)“ auf stderr, Exit 1; Timeout = Exit 124 ohne Meldung
        [ "${GHT_CHECKS_403:-}" = 1 ] && { echo '{"message":"Resource not accessible by personal access token","status":"403"}'; echo 'gh: Resource not accessible by personal access token (HTTP 403)' >&2; exit 1; }
        case "${GHT_CHECKS_FEHLER:-}" in
          5xx) echo 'gh: Server Error (HTTP 502)' >&2; exit 1 ;;
          timeout) exit 124 ;;
          ratelimit) echo 'gh: API rate limit exceeded for user ID 1. (HTTP 403)' >&2; exit 1 ;;
          netz) echo 'error connecting to api.github.com' >&2; exit 1 ;;
        esac
        j=$(printf '%s' "$GHT_PR_JSON" | jq -c '{check_runs: [(.statusCheckRollup // [])[] | select(.__typename == "CheckRun") | {name, conclusion: ((.conclusion // "") | ascii_downcase)}]}') ;;
      repos/Acme/Torrepo/rules/branches/release) j='[]' ;;
      repos/Acme/Torrepo/rules/branches/main)
        j="[{\"type\":\"pull_request\"},{\"type\":\"required_status_checks\",\"parameters\":{\"required_status_checks\":[{\"context\":\"abnahme\",\"integration_id\":${GHT_IID:-15368}}]}}]" ;;
      *) exit 1 ;;
    esac
    if [ -n "$q" ]; then printf '%s' "$j" | jq -r "$q"; else echo "$j"; fi ;;
  *) exit 0 ;;
esac
STUB
chmod +x "$ZT/bin/gh"
pr_json() {  # $1 = statusCheckRollup-JSON, $2 = isCrossRepository (true|false|null), $3 = Basis (Standard main)
  jq -nc --arg sha "$ZSHA" --argjson r "$1" --argjson x "${2:-false}" --arg b "${3-main}" \
    '{headRefOid:$sha, url:"https://github.com/Acme/Torrepo/pull/9", statusCheckRollup:$r, isCrossRepository:$x, baseRefName:$b}'
}
CR_OK='[{"__typename":"CheckRun","name":"abnahme","status":"COMPLETED","conclusion":"SUCCESS"}]'
CR_LAEUFT='[{"__typename":"CheckRun","name":"abnahme","status":"IN_PROGRESS","conclusion":""}]'
MIX='[{"__typename":"StatusContext","context":"abnahme","state":"SUCCESS"},{"__typename":"CheckRun","name":"abnahme","status":"COMPLETED","conclusion":"FAILURE"}]'
SC_OK='[{"__typename":"StatusContext","context":"abnahme","state":"SUCCESS"}]'
ZT_ENV=(CLAUDE_PROJECT_DIR="$ZT" PATH="$ZT/bin:$PATH" HOME="$ZT/home")
ZM="$MERGE 9 --merge --match-head-commit $ZSHA"

run_test_stdin "v3.0 Übergang: Tor-Repo + Check-Run success ohne Urteil erlaubt" 0 "$GUARDS" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$CR_OK")"
run_grund "v3.0 Übergang (K1): Tor-Repo, nur Status-Kontext (von Session setzbar) blockt" "Check-Run" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$SC_OK")"
run_grund "v3.0 Übergang (K1): Basis release (kein Default-Branch) = Übergang" "Keine Abnahme" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$CR_OK" false release)"
run_grund "v3.0 Übergang (K1): Basis release + eigener Status = Übergang" "Keine Abnahme" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$SC_OK" false release)"
run_grund "v3.0 Übergang (K1): Basis fehlt = Übergang" "Keine Abnahme" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$CR_OK" false "")"
run_grund "v3.0 Übergang: Tor-Repo ohne --match-head-commit blockt" "--match-head-commit fehlt" "$(cmd_json "$MERGE 9 --merge")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$CR_OK")"
run_grund "v3.0 Übergang: Tor-Repo, Check läuft noch, blockt" "Check 'abnahme'" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$CR_LAEUFT")"
run_grund "v3.0 Übergang: Tor-Repo, Status success + Check failure blockt" "FAILURE" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$MIX")"
run_grund "v3.0 Übergang: Tor-Repo, kein Check blockt" "FEHLT" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json '[]')"
run_grund "v3.0 Übergang: Ruleset mit fremder integration_id = Übergang" "Keine Abnahme" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$CR_OK")" GHT_IID=1
run_grund "v3.0 Übergang: Workflow fehlt auf GitHub = Übergang" "Keine Abnahme" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$CR_OK")" GHT_KEIN_WF=1
mkdir -p "$ZT/.github/workflows"; echo "name: abnahme" > "$ZT/.github/workflows/abnahme.yml"
run_grund "v3.0 Übergang: lokale untracked abnahme.yml zählt nicht" "Keine Abnahme" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$CR_OK")" GHT_KEIN_WF=1
run_grund "v3.0 Übergang: gh api scheitert = Übergang" "Keine Abnahme" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$CR_OK")" GHT_API_FEHLER=1
run_grund "v3.0 Übergang: Arbeitsordner ≠ Ziel = Übergang" "Keine Abnahme" "$(cmd_json "cd $ZF && $ZM -R Acme/Torrepo")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$CR_OK")"
git -C "$ZT" remote set-url origin git@github.com:Acme/Anderes.git
run_grund "v3.0 Übergang: origin ist anderes Repo = Übergang" "Keine Abnahme" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$CR_OK")"
git -C "$ZT" remote set-url origin git@github.com:Acme/Torrepo.git
run_test_stdin "v3.0 Übergang: origin per SSH erkannt" 0 "$GUARDS" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$CR_OK")"
run_grund "v3.0 Übergang: Fork-PR im Tor-Repo blockt" "Fork" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$CR_OK" true)"
run_grund "v3.0 Übergang: Fork unklar (null) blockt" "Fork" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$CR_OK" null)"
# Übergang (kein Tor): Urteil + Check-Run success zählt wie Status-Kontext
mkdir -p "$ZT/.git/abnahme"; echo '{"ergebnis":"BESTANDEN"}' > "$ZT/.git/abnahme/$ZSHA.json"
# v3.0.2: Im Übergang zählt wie in v2.10.4 der Status-Kontext; ein Check-Run allein reicht nicht
run_grund "v3.0 Übergang: Urteil + nur Check-Run success blockt (Status nötig)" "GitHub-Status" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$CR_OK")" GHT_KEIN_WF=1
run_test_stdin "v3.0 Übergang: Urteil + Status + Check-Run success erlaubt" 0 "$GUARDS" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json '[{"__typename":"StatusContext","context":"abnahme","state":"SUCCESS"},{"__typename":"CheckRun","name":"abnahme","conclusion":"SUCCESS"}]')" GHT_KEIN_WF=1
run_grund "v3.0 Übergang: Urteil + Check-Run failure blockt" "GitHub-Status" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$MIX")" GHT_KEIN_WF=1
run_grund "v3.0 Übergang: Urteil, aber Fork blockt" "Fork" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$CR_OK" true)" GHT_KEIN_WF=1
# PLUGIN-045: Session-Token ohne Checks-Recht (check-runs → 403). pr view fragt statusCheckRollup nicht mehr ab.
SC_FAIL='[{"__typename":"StatusContext","context":"abnahme","state":"FAILURE"}]'
run_test_stdin "v3.0.2 Checks 403, Übergang: Urteil + Status success erlaubt" 0 "$GUARDS" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$SC_OK")" GHT_KEIN_WF=1 GHT_CHECKS_403=1
run_grund "v3.0.2 Checks 403, Übergang: Status failure blockt" "GitHub-Status" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$SC_FAIL")" GHT_KEIN_WF=1 GHT_CHECKS_403=1
run_grund "v3.0.2 Checks 403, Übergang: Status fehlt blockt" "FEHLT" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json '[]')" GHT_KEIN_WF=1 GHT_CHECKS_403=1
rm -f "$ZT/.git/abnahme/$ZSHA.json"
run_grund "v3.0.2 Checks 403, Übergang: ohne Urteil blockt" "Keine Abnahme" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$SC_OK")" GHT_KEIN_WF=1 GHT_CHECKS_403=1
run_test_stdin "v3.0.2 Checks 403, Tor-Repo: GitHub entscheidet, Form + SHA frei" 0 "$GUARDS" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json '[]')" GHT_CHECKS_403=1
run_grund "v3.0.2 Checks 403, Tor-Repo: ohne --match-head-commit blockt" "--match-head-commit fehlt" "$(cmd_json "$MERGE 9 --merge")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json '[]')" GHT_CHECKS_403=1
run_grund "v3.0.2 Checks 403, Tor-Repo: Fork blockt" "Fork" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json '[]' true)" GHT_CHECKS_403=1
# Security gelb 1 (#41): UNLESBAR nur bei echtem 403 – Timeout, 5xx, Rate-Limit, Netzfehler blocken wie bisher
for _fb in 5xx timeout ratelimit netz; do
  run_grund "v3.0.2 Checks $_fb, Tor-Repo: blockt (kein Freifahrtschein)" "nicht abrufbar" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json '[]')" GHT_CHECKS_FEHLER=$_fb
done
echo '{"ergebnis":"BESTANDEN"}' > "$ZT/.git/abnahme/$ZSHA.json"
for _fb in 5xx timeout ratelimit; do
  run_grund "v3.0.2 Checks $_fb, Übergang: Urteil + Status success blockt trotzdem" "nicht abrufbar" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$SC_OK")" GHT_KEIN_WF=1 GHT_CHECKS_FEHLER=$_fb
done
rm -f "$ZT/.git/abnahme/$ZSHA.json"
run_grund "v3.0.2 Checks lesbar, Tor-Repo: Check failure blockt" "FAILURE" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$MIX")"
run_grund "v3.0.2 Status-API scheitert, Übergang: blockt" "Keine Abnahme" "$(cmd_json "$ZM")" "${ZT_ENV[@]}" GHT_PR_JSON="$(pr_json "$SC_OK")" GHT_API_FEHLER=1
# Fehlalarme: lesende gh-Befehle bleiben frei
run_test_stdin "v3.0 Übergang: gh pr view --json mergeable frei" 0 "$GUARDS" "$(cmd_json "gh pr view 9 --json mergeable,mergeStateStatus")" "${ZT_ENV[@]}"
run_test_stdin "v3.0 Übergang: gh pr checks frei" 0 "$GUARDS" "$(cmd_json "gh pr checks 9")" "${ZT_ENV[@]}"
run_test_stdin "v3.0 Übergang: git merge frei" 0 "$GUARDS" "$(cmd_json "git merge origin/main")" "${ZT_ENV[@]}"
rm -rf "$ZT" "$ZF"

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
