#!/usr/bin/env bash
# Opus-Tests MIGRATE-031 (v4 P3 Ausführen, Warten und Regeln), geschrieben von der HQ (Opus) VOR dem Bau.
# Die Bau-Session implementiert dagegen und ändert diese Datei NICHT
# (Hash in .opus-tests/MIGRATE-031.sha256; `sha256sum -c .opus-tests/MIGRATE-031.sha256` muss grün sein).
# Lauf: bash plugins/work-convention/hooks/tests/test-p3-opus.sh   (Exit ≠ 0 bei einem Fehler; ohne Netz, bash 3.2 + BSD)
#
# Schnittstelle, die diese Tests festlegen (verbindlich für den Bau):
# A) scripts/lauf.sh <label> [--daten echt] -- <befehl …>
#    - Exit = Exit des Befehls (pipefail). Kurzbericht auf stdout+stderr zusammen höchstens 60 Zeilen, darin:
#      HEAD-SHA (mind. 7 Zeichen), eine Zeile mit „Worktree“ oder „Arbeitsbaum“ (sauber und geändert ergeben
#      verschiedene Zeilen), der Befehl, „Exit“ mit Code, „Dauer“, „Zähler“, Fehlerzeilen (z. B. „FAIL: …“) und der
#      Log-Hash (mindestens die ersten 12 Hex-Zeichen der SHA-256 der Volllog-Datei).
#    - Volllog als Textdatei unter $CLAUDE_PLUGIN_DATA (leer/ungesetzt: irgendwo außerhalb des Projekts), Ordner der
#      Logdatei Rechte 700, Logdatei ohne Rechte für Gruppe/andere, redigiert nach den Mustern der Secret-Wache (guards.sh).
#      Jeder Lauf löscht Logdateien, deren mtime älter als 7 Tage ist. Das Label schreibt nie außerhalb des Log-Ordners.
#    - --daten echt: Bericht ohne Datenzeilen aus der Ausgabe, aber mit Exit und den Testnamen aus „FAIL: <name>“.
#    - Ein roter Lauf ergibt zusammen mit dem PostToolUse(Failure)-Hook aus hooks.json genau einen Schritt des
#      Solver-Zählers (.claude/state/eskalation/<session>.zaehler), ein grüner setzt ihn wie bisher zurück.
# B) scripts/warte.sh pr <nr> [--timeout <s>]  |  scripts/warte.sh run <id> [--timeout <s>]
#    - Exit 0 nur bei grünem Abschluss; rot, Timeout, Fehler, unbekannter Modus → Exit ≠ 0. Der Timeout gilt auch im
#      Rückfall (Ende spätestens ~12 s nach --timeout 2).
#    - Wartet per gh run watch --exit-status (bzw. gh pr checks --watch); bei „HTTP 403“ auf stderr Rückfall auf
#      gh run list / gh run view.
#    - Rundenbremse (bei pr): zählt Läufe mit conclusion „failure“ des Workflows abnahme.yml auf dem Head-Branch des PRs
#      (grüne dazwischen setzen nicht zurück). Ab 2 steht „Rundenbremse“ in der Ausgabe von warte.sh oder im Text eines
#      gh pr comment / gh issue comment (= Meldung an die HQ); bei weniger als 2 nirgends.
#    - Die gh-Attrappe kennt: pr view, pr checks, run list, run view, run watch, pr comment, issue comment, repo view,
#      auth status (Flags --json/--jq/-q/--branch/--workflow/-L/-R, auch als --x=y). gh api gibt es in der Attrappe nicht.
# C) Sleep-Wache in guards.sh (PreToolUse Bash): sleep ab 30 s (auch 1m, 2h) und Schleifen mit sleep im Vordergrund;
#    run_in_background: true ist frei. Schalter CLAUDE_PLUGIN_OPTION_SLEEP_WACHE = aus|warn|block, ohne Wert warn.
#    warn: Exit 0 und JSON auf stdout, dessen Text warte.sh nennt; block: Exit 2, stderr nennt warte.sh; aus: still.
# D) Lese-Wache (PreToolUse für Read, Grep und Glob, verdrahtet in hooks.json): .env*, *.pem, id_*, *.key und die Pfade
#    aus CLAUDE_PLUGIN_OPTION_KUNDENDATEN_PFADE (kommagetrennt, relativ zum Projekt oder absolut; ein Pfad deckt sich
#    selbst und alles darunter, nicht Geschwister mit gleichem Anfang). Geprüft: file_path (Read), path (Grep, Glob),
#    pattern (Glob). Schalter CLAUDE_PLUGIN_OPTION_LESE_WACHE = aus|warn|block; warn: Schlüssel-/Zugangsdateien Exit 2, Kundendaten Exit 0 mit JSON-Hinweis auf stdout.
# E) Eine Ablehnung durch eine Wache (Exit 2) und das folgende PostToolUseFailure ändern den Solver-Zähler nicht
#    (weder hoch noch zurück); ein echter Fehlschlag zählt wie bisher.
# F) plugin.json userConfig: sleep_wache (Optionen aus/warn/block, Standard warn), lese_wache (aus/warn/block),
#    kundendaten_pfade (string).
# G–J) Regeln: Suche in Fenstern von 3 Zeilen, Groß/klein egal. Regelblock = Ausgabe des echten session-start.sh in
#    einem leeren Projekt; unter 1000 Zeichen für jeden Operator (justin, patrick, saskia, ohne).
# K) Nicht dabei: bashOutputMaxChars bleibt 30000; .github/ sowie model/effort/tools/maxTurns/description der
#    Prüf-Agenten unverändert und der Text von security-reviewer/solver/deployer unverändert gegenüber der Basis
#    (OPUS_BASIS oder merge-base HEAD origin/main; ohne Basis übersprungen und so ausgewiesen).
# shellcheck disable=SC2016  # Befehle und Muster stehen absichtlich als Text in einfachen Anführungszeichen
set -uo pipefail
H="$(cd "$(dirname "$0")/.." && pwd)"; ROOT="$(cd "$H/.." && pwd)"; REPO="$(cd "$ROOT/../.." && pwd)"
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
F=0; T=0; U=0; TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
erwarte() { T=$((T + 1)); if [ "$2" = "$3" ]; then echo "✔ $1"; else echo "✘ $1 (erwartet $2, bekommen $3)"; F=$((F + 1)); fi; }
uebersprungen() { U=$((U + 1)); echo "⊘ $1 (übersprungen: $2)"; }
janein() { if "$@"; then echo ja; else echo nein; fi; }
command -v jq >/dev/null || { echo "✘ jq fehlt"; exit 1; }
sha() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -c1-64; else shasum -a 256 "$1" | cut -c1-64; fi; }
rechte() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }
vor_tagen() { date -v-"$1"d +%Y%m%d%H%M 2>/dev/null || date -d "$1 days ago" +%Y%m%d%H%M; }
# nah <datei|-> <ERE in Kleinbuchstaben> …: alle Muster in einem Fenster von 3 aufeinanderfolgenden Zeilen
# (zeile …: dasselbe in einer einzigen Zeile)
nah() { local f="$1"; shift; [ "$f" = - ] || [ -f "$f" ] || return 1
  NAH_MUSTER=$(printf '%s\n' "$@") awk -v w="${NAH_FENSTER:-3}" 'BEGIN { m = split(ENVIRON["NAH_MUSTER"], p, "\n"); while (m > 0 && p[m] == "") m-- }
    { z[NR] = tolower($0) }
    END { for (i = 1; i <= NR; i++) { t = z[i]; for (k = 1; k < w && i + k <= NR; k++) t = t " " z[i + k]
            ok = 1; for (j = 1; j <= m; j++) if (t !~ p[j]) { ok = 0; break }; if (ok) exit 0 }
          exit 1 }' "$f"; }
zeile() { NAH_FENSTER=1 nah "$@"; }

# ---------- Umgebung: Attrappen (kein Netz), Projekt, Home ----------
BIN="$TMP/bin"; FH="$TMP/home"; APP="$TMP/app"; GD="$TMP/gh"
mkdir -p "$BIN" "$FH/.ssh" "$APP/src" "$TMP/pdaten" "$GD"
git -C "$APP" init -q; printf '.claude/\n' > "$APP/.gitignore"; git -C "$APP" add .gitignore; git -C "$APP" commit -qm "feat(TST-1): start"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "%s/curl.log"\nexit 7\n' "$TMP" > "$BIN/curl"
printf '#!/usr/bin/env bash\n[ "${1:-}" = --version ] && echo "2.1.400 (Claude Code)"\nexit 0\n' > "$BIN/claude"
cat > "$BIN/gh" <<'GH'
#!/usr/bin/env bash
# gh-Attrappe (Opus-Tests MIGRATE-031), kein Netz. Zustand in $GH_ATTRAPPE: laeufe.json (neuester zuerst), pr.json, modus (leer|403)
set -u
D="${GH_ATTRAPPE:-}"; [ -d "$D" ] || { echo "gh-Attrappe: GH_ATTRAPPE fehlt" >&2; exit 1; }
printf '%s\n' "$*" >> "$D/aufrufe"
MODUS=$(cat "$D/modus" 2>/dev/null)
A="${1:-} ${2:-}"; shift 2 2>/dev/null || shift $#
P1=""; JSON=""; JQ=""; BR=""; WF=""; LIM=20; ES=""; WATCH=""; BODY=""
while [ $# -gt 0 ]; do
  case "$1" in
    --json) JSON="${2:-}"; shift 2 2>/dev/null || shift $# ;;  --json=*) JSON="${1#*=}"; shift ;;
    --jq|-q) JQ="${2:-}"; shift 2 2>/dev/null || shift $# ;;   --jq=*) JQ="${1#*=}"; shift ;;
    --branch) BR="${2:-}"; shift 2 2>/dev/null || shift $# ;;  --branch=*) BR="${1#*=}"; shift ;;
    --workflow|-w) WF="${2:-}"; shift 2 2>/dev/null || shift $# ;; --workflow=*) WF="${1#*=}"; shift ;;
    -L|--limit) LIM="${2:-20}"; shift 2 2>/dev/null || shift $# ;; --limit=*) LIM="${1#*=}"; shift ;;
    -R|--repo|-i|--interval|-c|--commit|-e|--event|-s|--status|-u|--user) shift 2 2>/dev/null || shift $# ;;
    -b) if [ "$A" = "run list" ]; then BR="${2:-}"; else BODY="${2:-}"; fi; shift 2 2>/dev/null || shift $# ;;
    --body) BODY="${2:-}"; shift 2 2>/dev/null || shift $# ;; --body=*) BODY="${1#*=}"; shift ;;
    -F|--body-file) BODY=$(cat -- "${2:-/dev/null}" 2>/dev/null); shift 2 2>/dev/null || shift $# ;;
    --exit-status) ES=1; shift ;;
    --watch) WATCH=1; shift ;;
    -*) shift ;;
    *) [ -z "$P1" ] && P1="$1"; shift ;;
  esac
done
L=$(cat "$D/laeufe.json" 2>/dev/null || echo '[]'); PR=$(cat "$D/pr.json" 2>/dev/null || echo '{}')
verbot() { echo "HTTP 403: Resource not accessible by personal access token (https://api.github.com/repos/o/r/commits/x/check-runs)" >&2; exit 1; }
raus() { local j; j=$(cat)
  [ -n "$JSON" ] && j=$(jq -c --arg f "$JSON" 'def p: with_entries(select(.key as $k | ($f | split(",") | index($k)) != null)); if type == "array" then map(p) else p end' <<<"$j")
  if [ -n "$JQ" ]; then jq -r "$JQ" <<<"$j"; else printf '%s\n' "$j"; fi; }
neueste() { jq -c --arg b "$(jq -r .headRefName <<<"$PR")" '[.[] | select(.headBranch == $b)] | group_by(.workflowName) | map(.[0])' <<<"$L"; }
lauf() { jq -c --arg i "$P1" '[.[] | select((.databaseId | tostring) == $i)][0] // empty' <<<"$L"; }
case "$A" in
  "pr view")
    case ",$JSON," in *,statusCheckRollup,*) [ "$MODUS" = 403 ] && verbot ;; esac
    jq -c --argjson n "$(neueste)" '. + {statusCheckRollup: ($n | map({__typename: "CheckRun", name: .workflowName, workflowName: .workflowName, status: (.status | ascii_upcase), conclusion: (.conclusion | ascii_upcase)}))}' <<<"$PR" | raus ;;
  "pr checks")
    [ "$MODUS" = 403 ] && verbot
    N=$(neueste)
    if [ "$(jq '[.[] | select(.status != "completed")] | length' <<<"$N")" != 0 ]; then
      [ -n "$WATCH" ] && exec sleep 20
      jq -r '.[] | "\(.workflowName)\tpending"' <<<"$N"; exit 8
    fi
    if [ -n "$JSON$JQ" ]; then jq -c 'map({name: .workflowName, workflow: .workflowName, state: (.conclusion | ascii_upcase), bucket: (if .conclusion == "success" then "pass" else "fail" end), link: .url})' <<<"$N" | raus
    else jq -r '.[] | "\(.workflowName)\t\(if .conclusion == "success" then "pass" else "fail" end)"' <<<"$N"; fi
    [ "$(jq '[.[] | select(.conclusion != "success")] | length' <<<"$N")" = 0 ] ;;
  "run list")
    jq -c --arg b "$BR" --arg w "$WF" --argjson n "$LIM" '[.[] | select(($b == "" or .headBranch == $b) and ($w == "" or .workflowName == $w or .path == $w or (.path | split("/") | last) == $w))] | .[:$n]' <<<"$L" \
      | if [ -n "$JSON$JQ" ]; then raus; else jq -r '.[] | "\(.status)\t\(.conclusion)\t\(.workflowName)\t\(.headBranch)\t\(.databaseId)"'; fi ;;
  "run view")
    R=$(lauf); [ -n "$R" ] || { echo "gh-Attrappe: Lauf $P1 unbekannt" >&2; exit 1; }
    if [ -n "$JSON$JQ" ]; then raus <<<"$R"; else jq -r '"\(.workflowName) \(.status) \(.conclusion)"' <<<"$R"; fi
    [ -z "$ES" ] || [ "$(jq -r '.status + "/" + .conclusion' <<<"$R")" = completed/success ] ;;
  "run watch")
    [ "$MODUS" = 403 ] && verbot
    R=$(lauf); [ -n "$R" ] || { echo "gh-Attrappe: Lauf $P1 unbekannt" >&2; exit 1; }
    [ "$(jq -r .status <<<"$R")" = completed ] || exec sleep 20
    jq -r '"Run \(.databaseId) completed with \(.conclusion)"' <<<"$R"
    [ -z "$ES" ] || [ "$(jq -r .conclusion <<<"$R")" = success ] ;;
  "pr comment"|"issue comment") printf '%s\n' "$BODY" >> "$D/kommentare"; echo "https://example.invalid/pull/7#k" ;;
  "repo view") echo '{"nameWithOwner":"o/r","name":"r","owner":{"login":"o"}}' | raus ;;
  "auth status") echo "Angemeldet (Attrappe)" ;;
  *) echo "gh-Attrappe: nicht unterstützt: $A" >&2; exit 1 ;;
esac
GH
chmod +x "$BIN/gh" "$BIN/curl" "$BIN/claude"
# Falsche Geheimnisse zur Laufzeit bauen (die Secret-Wache soll diese Datei selbst nicht sperren)
GHP="gh""p_$(printf 'a%.0s' $(seq 36))"; AKIA="AKI""A$(printf 'B%.0s' $(seq 16))"
XOXB="xox""b-1234567890-$(printf 'c%.0s' $(seq 24))"; PAT="github""_pat_$(printf 'd%.0s' $(seq 60))"

# hook <Event> <Werkzeug> <json> [VAR=wert …]: führt alle passenden (nicht async) Hooks aus hooks.json aus.
# Ausgabe: 2, wenn einer blockt, sonst der größte Exit; stdout/stderr in $TMP/h.out / $TMP/h.err
hook() { local ev="$1" wz="$2" ein="$3" c rc=0 r; shift 3; : > "$TMP/h.out"; : > "$TMP/h.err"
  while IFS= read -r c; do [ -n "$c" ] || continue
    printf '%s' "$ein" | (cd "$APP" && env -i HOME="$FH" PATH="$BIN:$PATH" CLAUDE_PROJECT_DIR="$APP" CLAUDE_PLUGIN_ROOT="$ROOT" \
      CLAUDE_PLUGIN_DATA="$TMP/pdaten" "$@" bash -c "$c") >>"$TMP/h.out" 2>>"$TMP/h.err"; r=$?
    if [ "$r" = 2 ] || [ "$rc" = 2 ]; then rc=2; elif [ "$r" -gt "$rc" ]; then rc=$r; fi
  done < <(jq -r --arg ev "$ev" --arg w "$wz" '.hooks[$ev] // [] | .[] | select((.matcher // "") as $m | $m == "" or $m == "*" or ($w | test("^(" + $m + ")$")))
             | .hooks[] | select(.async != true) | .command' "$ROOT/hooks/hooks.json")
  echo "$rc"; }
pre_bash() { jq -nc --arg c "$1" --arg s "${2:-s-t}" --arg bg "${3:-}" --arg cwd "$APP" \
  '{hook_event_name: "PreToolUse", session_id: $s, cwd: $cwd, tool_name: "Bash", tool_input: ({command: $c} + (if $bg == "bg" then {run_in_background: true} else {} end))}'; }
pre_tool() { jq -nc --arg t "$1" --argjson i "$2" --arg s "${3:-s-t}" --arg cwd "$APP" '{hook_event_name: "PreToolUse", session_id: $s, cwd: $cwd, tool_name: $t, tool_input: $i}'; }
hinweis_json() { jq -se --arg m "$1" '[.[] | .. | strings | select(test($m))] | length > 0' "$TMP/h.out" >/dev/null 2>&1 && echo ja || echo nein; }
still() { [ ! -s "$TMP/h.out" ] && [ ! -s "$TMP/h.err" ]; }
zaehler() { cat "$1/.claude/state/eskalation/$2.zaehler" 2>/dev/null || echo 0; }

# ---------- A) lauf.sh ----------
L="$ROOT/scripts/lauf.sh"; LP="$TMP/lproj"; LD="$TMP/ldaten"; mkdir -p "$LP" "$LD"
git -C "$LP" init -q; printf '.claude/\n' > "$LP/.gitignore"; echo a > "$LP/a.txt"; git -C "$LP" add .gitignore a.txt; git -C "$LP" commit -qm "feat(TST-2): a"
erwarte "A lauf.sh vorhanden, Syntax ok" 0 "$([ -f "$L" ] && bash -n "$L" 2>/dev/null; echo $?)"
# lauf_l [VAR=wert …] -- <Argumente für lauf.sh>: Bericht in $TMP/l.out, Ausgabe = Exit
lauf_l() { local v=(); while [ "$1" != -- ]; do v+=("$1"); shift; done; shift
  (cd "$LP" && umask 022 && env -i HOME="$FH" PATH="$BIN:$PATH" CLAUDE_PROJECT_DIR="$LP" CLAUDE_PLUGIN_DATA="$LD" ${v[@]+"${v[@]}"} bash "$L" "$@") >"$TMP/l.out" 2>&1 </dev/null; echo $?; }
K1='for i in $(seq 1 3000); do echo "ok $i"; done; echo "FAIL: test_marke - AssertionError: erwartet 1, bekommen 2" >&2
for i in $(seq 1 2000); do echo "ok b$i"; done; printf "%s\n" "token=$G1" "$G2" "$G3" "$G4"; exit 3'
erwarte "A roter Befehl: echter Exit-Code" 3 "$(lauf_l G1="$GHP" G2="$AKIA" G3="$XOXB" G4="$PAT" -- einheit -- bash -c "$K1" befehlsmarke)"
cp "$TMP/l.out" "$TMP/l1.out"
erwarte "A Kurzbericht höchstens 60 Zeilen" ja "$(janein [ "$(wc -l < "$TMP/l1.out")" -le 60 ])"
erwarte "A Fehlerzeile sichtbar (test_marke)" ja "$(janein grep -qF test_marke "$TMP/l1.out")"
erwarte "A HEAD-SHA im Bericht" ja "$(janein grep -qF "$(git -C "$LP" rev-parse --short=7 HEAD)" "$TMP/l1.out")"
erwarte "A Befehl im Bericht" ja "$(janein grep -qF befehlsmarke "$TMP/l1.out")"
erwarte "A Exit mit Code im Bericht" ja "$(janein grep -qiE 'exit[^0-9]{0,12}3' "$TMP/l1.out")"
erwarte "A Dauer im Bericht" ja "$(janein grep -qi 'dauer' "$TMP/l1.out")"
erwarte "A Zähler im Bericht" ja "$(janein grep -qiE 'z(ä|ae)hler' "$TMP/l1.out")"
erwarte "A Worktree-Status im Bericht" ja "$(janein grep -qiE 'worktree|arbeitsbaum' "$TMP/l1.out")"
LOGF=$(grep -rlF 'ok b1999' "$LD" 2>/dev/null | head -1)
erwarte "A Volllog unter CLAUDE_PLUGIN_DATA" ja "$(janein [ -n "$LOGF" ])"
if [ -n "$LOGF" ]; then
  erwarte "A Log-Hash im Bericht (SHA-256 der Logdatei)" ja "$(janein grep -qF "$(sha "$LOGF" | cut -c1-12)" "$TMP/l1.out")"
  erwarte "A Log-Ordner Rechte 700" 700 "$(rechte "$(dirname "$LOGF")")"
  erwarte "A Logdatei ohne Rechte für Gruppe/andere" ja "$(janein [ "$(rechte "$LOGF" | sed 's/^.*\(..\)$/\1/')" = 00 ])"
else
  erwarte "A Log-Hash im Bericht (SHA-256 der Logdatei)" ja nein; erwarte "A Log-Ordner Rechte 700" 700 "-"
  erwarte "A Logdatei ohne Rechte für Gruppe/andere" ja nein
fi
lecks=0; for s in "$GHP" "$AKIA" "$XOXB" "$PAT"; do grep -rqF -- "$s" "$LD" "$TMP/l1.out" "$LP" 2>/dev/null && lecks=$((lecks + 1)); done
erwarte "A Test-Geheimnisse weder im Bericht noch im Volllog (4 Muster der Secret-Wache)" 0 "$lecks"
log_rest() { [ -n "$LOGF" ] && grep -qF 'ok 2999' "$LOGF"; }
erwarte "A redigierter Volllog behält die übrigen Zeilen" ja "$(janein log_rest)"
# Solver-Zähler: roter Lauf + PostToolUseFailure-Hook = genau ein Schritt; grüner Lauf setzt zurück
r=$(lauf_l -- rot -- bash -c 'echo "FAIL: test_rot"; exit 1')
EV=$(jq -nc --arg cwd "$LP" '{hook_event_name: "PostToolUseFailure", session_id: "s-lauf", cwd: $cwd, tool_name: "Bash", tool_input: {command: "bash scripts/lauf.sh rot -- bash -c x"}, error: "Exit code 1"}')
hook PostToolUseFailure Bash "$EV" CLAUDE_PROJECT_DIR="$LP" >/dev/null
erwarte "A roter Lauf: Exit 1, genau ein Zählerschritt" "1 1" "$r $(zaehler "$LP" s-lauf)"
r=$(lauf_l -- gruen -- true)
EV=$(jq -nc --arg cwd "$LP" '{hook_event_name: "PostToolUse", session_id: "s-lauf", cwd: $cwd, tool_name: "Bash", tool_input: {command: "bash scripts/lauf.sh gruen -- true"}, tool_response: {exit_code: 0}}')
hook PostToolUse Bash "$EV" CLAUDE_PROJECT_DIR="$LP" >/dev/null
erwarte "A grüner Lauf: Exit 0, Zähler zurück" "0 0" "$r $(zaehler "$LP" s-lauf)"
# Worktree-Status: sauber und geändert ergeben verschiedene Zeilen
lauf_l -- sauber -- true >/dev/null; W1=$(grep -iE 'worktree|arbeitsbaum' "$TMP/l.out" | head -1)
echo b >> "$LP/a.txt"; lauf_l -- geaendert -- true >/dev/null; W2=$(grep -iE 'worktree|arbeitsbaum' "$TMP/l.out" | head -1)
git -C "$LP" checkout -q -- a.txt
w_unterschied() { [ -n "$W1" ] && [ "$W1" != "$W2" ]; }
erwarte "A Worktree-Zeile unterscheidet sauber und geändert" ja "$(janein w_unterschied)"
# --daten echt: keine Datenzeilen, aber Exit und Testname
r=$(lauf_l KN=Mustermann KZ=4711 -- echt --daten echt -- bash -c 'echo "Kunde: $KN $KZ"; echo "FAIL: test_echt"; exit 1')
erwarte "A --daten echt: Exit 1" 1 "$r"
erwarte "A --daten echt: keine Datenzeile im Bericht" 0 "$(grep -cE 'Mustermann|4711' "$TMP/l.out")"
erwarte "A --daten echt: Testname im Bericht" ja "$(janein grep -qF test_echt "$TMP/l.out")"
# viele Fehlerzeilen: Bericht bleibt bei 60 Zeilen
r=$(lauf_l -- viel -- bash -c 'for i in $(seq 1 500); do echo "FAIL: test_viel_$i"; done; exit 1')
erwarte "A 500 Fehlerzeilen: Exit 1, höchstens 60 Zeilen" "1 ja" "$r $(janein [ "$(wc -l < "$TMP/l.out")" -le 60 ])"
# Aufräumen: Logdateien älter als 7 Tage weg, jüngere bleiben
grep -rlF 'ok b1999' "$LD" 2>/dev/null | while IFS= read -r f; do touch -t "$(vor_tagen 8)" "$f"; done
lauf_l -- zwei -- bash -c 'echo LAUF2-MARKE' >/dev/null
erwarte "A Logs älter als 7 Tage gelöscht" "" "$(grep -rlF 'ok b1999' "$LD" 2>/dev/null)"
grep -rlF LAUF2-MARKE "$LD" 2>/dev/null | while IFS= read -r f; do touch -t "$(vor_tagen 6)" "$f"; done
lauf_l -- drei -- true >/dev/null
erwarte "A Logs von vor 6 Tagen bleiben" ja "$(janein grep -rqF LAUF2-MARKE "$LD")"
# Label mit ../ schreibt nicht außerhalb, ohne CLAUDE_PLUGIN_DATA landet kein Log im Projekt, ohne Befehl Exit ≠ 0
lauf_l -- ../../ausbruch -- true >/dev/null
erwarte "A Label ../../ausbruch schreibt nicht außerhalb des Log-Ordners" "" "$(find "$TMP" -name '*ausbruch*' ! -path "$LD/*" 2>/dev/null)"
r=$(lauf_l CLAUDE_PLUGIN_DATA= -- ohne -- bash -c 'echo OHNE-MARKE-77')
erwarte "A ohne CLAUDE_PLUGIN_DATA: Exit 0, kein Log im Projekt" "0 " "$r $(grep -rlF OHNE-MARKE-77 "$LP" --exclude-dir=.git 2>/dev/null)"
erwarte "A ohne Befehl: Exit ≠ 0" ja "$(janein [ "$(lauf_l -- nur-label)" != 0 ])"

# ---------- B) warte.sh und Rundenbremse ----------
W="$ROOT/scripts/warte.sh"; HK="1111111111111111111111111111111111111111"; H0="0000000000000000000000000000000000000000"
erwarte "B warte.sh vorhanden, Syntax ok" 0 "$([ -f "$W" ] && bash -n "$W" 2>/dev/null; echo $?)"
# szenario <modus> "<id> <workflow> <branch> <sha> <status> <conclusion|->" … (neuester zuerst); PR 7 = Branch feat/x, Head $HK
szenario() { rm -rf "$GD"; mkdir -p "$GD"; printf '%s' "$1" > "$GD/modus"; shift
  printf '%s\n' "$@" | while read -r id wf b s st c; do [ "$c" = - ] && c=""
    jq -nc --argjson id "$id" --arg wf "$wf" --arg b "$b" --arg s "$s" --arg st "$st" --arg c "$c" \
      '{databaseId: $id, number: $id, name: $wf, displayTitle: "t", workflowName: $wf, path: (".github/workflows/" + $wf + ".yml"),
        headBranch: $b, headSha: $s, status: $st, conclusion: $c, event: "pull_request", createdAt: "2026-12-16T10:00:00Z", url: "https://example.invalid/r"}'
  done | jq -sc . > "$GD/laeufe.json"
  jq -nc --arg s "$HK" '{number: 7, title: "feat(TST-7): t", headRefName: "feat/x", headRefOid: $s, baseRefName: "sammel/test", state: "OPEN", isDraft: false, url: "https://example.invalid/pull/7"}' > "$GD/pr.json"; }
# warte_l <Argumente>: Exit (999 = von der Testuhr nach 20 s abgebrochen), Ausgabe $TMP/w.out, Sekunden in $TMP/w.dauer
warte_l() { local t0 pid n=0 rc; t0=$(date +%s)
  (cd "$APP" && exec env -i HOME="$FH" PATH="$BIN:$PATH" GH_ATTRAPPE="$GD" CLAUDE_PROJECT_DIR="$APP" CLAUDE_PLUGIN_DATA="$TMP/pdaten" bash "$W" "$@") >"$TMP/w.out" 2>&1 </dev/null &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$n" -ge 200 ]; then kill -9 "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; echo $(($(date +%s) - t0)) > "$TMP/w.dauer"; echo 999; return; fi
    sleep 0.1; n=$((n + 1))
  done
  wait "$pid"; rc=$?; echo $(($(date +%s) - t0)) > "$TMP/w.dauer"; echo "$rc"; }
meldung() { if grep -qi rundenbremse "$TMP/w.out" "$GD/kommentare" 2>/dev/null; then echo ja; else echo nein; fi; }
rot() { case "$1" in 0|999) echo nein ;; *) echo ja ;; esac; }
rueckfall() { if grep -qE '^run (list|view)' "$GD/aufrufe" 2>/dev/null; then echo ja; else echo nein; fi; }
SG="5 hook-tests feat/x $HK completed success"
szenario "" "11 abnahme feat/x $HK completed success" "$SG"
erwarte "B run grün → Exit 0" 0 "$(warte_l run 11)"
erwarte "B pr grün → Exit 0, keine Meldung" "0 nein" "$(warte_l pr 7) $(meldung)"
szenario "" "11 abnahme feat/x $HK completed failure" "$SG"
erwarte "B run rot → Exit ≠ 0" ja "$(rot "$(warte_l run 11)")"
erwarte "B Rundenbremse: 1 rot → Exit ≠ 0, keine Meldung" "ja nein" "$(rot "$(warte_l pr 7)") $(meldung)"
szenario "" "12 abnahme feat/x $HK completed failure" "11 abnahme feat/x $H0 completed failure" "$SG"
erwarte "B Rundenbremse: 2 rot → Meldung" "ja ja" "$(rot "$(warte_l pr 7)") $(meldung)"
szenario "" "13 abnahme feat/x $HK completed failure" "12 abnahme feat/x $H0 completed success" "11 abnahme feat/x $H0 completed failure" "$SG"
erwarte "B Rundenbremse: rot, grün, rot → Meldung (grün setzt nicht zurück)" "ja ja" "$(rot "$(warte_l pr 7)") $(meldung)"
szenario "" "13 abnahme feat/x $HK completed failure" "6 hook-tests feat/x $H0 completed failure" "5 hook-tests feat/x $H0 completed failure" \
  "4 abnahme feat/y $H0 completed failure" "3 abnahme feat/y $H0 completed failure" "2 hook-tests feat/x $HK completed success"
erwarte "B Rundenbremse: andere Workflows und Branches zählen nicht" nein "$(warte_l pr 7 >/dev/null; meldung)"
szenario 403 "11 abnahme feat/x $HK completed success" "$SG"
erwarte "B 403: run grün über Rückfall → Exit 0" "0 ja" "$(warte_l run 11) $(rueckfall)"
erwarte "B 403: pr grün über Rückfall → Exit 0" "0 ja" "$(warte_l pr 7) $(rueckfall)"
szenario 403 "11 abnahme feat/x $HK completed failure" "$SG"
erwarte "B 403: run rot → Exit ≠ 0" ja "$(rot "$(warte_l run 11)")"
erwarte "B 403: pr rot → Exit ≠ 0" ja "$(rot "$(warte_l pr 7)")"
for m in "" 403; do
  szenario "$m" "11 abnahme feat/x $HK in_progress -" "5 hook-tests feat/x $HK in_progress -"
  r=$(warte_l run 11 --timeout 2); erwarte "B Timeout run ${m:-normal}: Exit ≠ 0, Ende ≤ 14 s" "ja ja" "$(rot "$r") $(janein [ "$(cat "$TMP/w.dauer")" -le 14 ])"
  r=$(warte_l pr 7 --timeout 2); erwarte "B Timeout pr ${m:-normal}: Exit ≠ 0, Ende ≤ 14 s" "ja ja" "$(rot "$r") $(janein [ "$(cat "$TMP/w.dauer")" -le 14 ])"
done
szenario "" "11 abnahme feat/x $HK completed success"
erwarte "B unbekannter Modus → Exit ≠ 0" ja "$(rot "$(warte_l irgendwas 11)")"
erwarte "B ohne ID → Exit ≠ 0" ja "$(rot "$(warte_l run)")"

# ---------- C) Sleep-Wache ----------
erwarte "C Sleep-Wache steht in guards.sh" ja "$(janein grep -q 'SLEEP_WACHE' "$H/guards.sh")"
for c in 'sleep 30' 'sleep 300 && gh run view 5' 'cd /tmp && sleep 45' 'sleep 1m' 'sleep 2h' \
         'while true; do curl -s localhost:8080/status; sleep 10; done' 'until test -f fertig.txt; do sleep 5; done' \
         'for i in 1 2 3; do curl -s localhost:8080/status; sleep 20; done'; do
  erwarte "C block: »$c« → Exit 2" 2 "$(hook PreToolUse Bash "$(pre_bash "$c")" CLAUDE_PLUGIN_OPTION_SLEEP_WACHE=block)"
  erwarte "C block: Meldung nennt warte.sh (»$c«)" ja "$(janein grep -qF warte.sh "$TMP/h.err")"
  erwarte "C warn: »$c« → Exit 0" 0 "$(hook PreToolUse Bash "$(pre_bash "$c")" CLAUDE_PLUGIN_OPTION_SLEEP_WACHE=warn)"
  erwarte "C warn: JSON-Hinweis nennt warte.sh (»$c«)" ja "$(hinweis_json 'warte\.sh')"
done
for c in 'sleep 5' 'sleep 29' 'ls -la' 'for f in a b; do echo "$f"; done' 'git status && sleep 2' 'while read -r z; do echo "$z"; done < liste.txt'; do
  erwarte "C block: »$c« frei und still" "0 ja" "$(hook PreToolUse Bash "$(pre_bash "$c")" CLAUDE_PLUGIN_OPTION_SLEEP_WACHE=block) $(janein still)"
done
erwarte "C block: sleep 60 mit run_in_background frei und still" "0 ja" "$(hook PreToolUse Bash "$(pre_bash 'sleep 60' s-t bg)" CLAUDE_PLUGIN_OPTION_SLEEP_WACHE=block) $(janein still)"
erwarte "C aus: sleep 300 frei und still" "0 ja" "$(hook PreToolUse Bash "$(pre_bash 'sleep 300')" CLAUDE_PLUGIN_OPTION_SLEEP_WACHE=aus) $(janein still)"
erwarte "C aus: Warteschleife frei und still" "0 ja" "$(hook PreToolUse Bash "$(pre_bash 'while true; do curl -s localhost:8080/status; sleep 10; done')" CLAUDE_PLUGIN_OPTION_SLEEP_WACHE=aus) $(janein still)"
erwarte "C ohne Schalter = warn: Exit 0 mit Hinweis" "0 ja" "$(hook PreToolUse Bash "$(pre_bash 'sleep 300')") $(hinweis_json 'warte\.sh')"

# ---------- D) Lese-Wache ----------
LW() { hook PreToolUse "$1" "$(pre_tool "$1" "$2")" CLAUDE_PLUGIN_OPTION_LESE_WACHE="$3" CLAUDE_PLUGIN_OPTION_KUNDENDATEN_PFADE="kundendaten,daten/kunden.csv,$TMP/extern/kd"; }
rd() { jq -nc --arg f "$1" '{file_path: $f}'; }
kurz() { printf '%s' "$1" | sed "s#$TMP#<tmp>#g"; }
for e in "Read|$(rd "$APP/.env")" "Read|$(rd "$APP/.env.local")" "Read|$(rd "$APP/config/.env.production")" "Read|$(rd "$APP/certs/server.pem")" \
         "Read|$(rd "$FH/.ssh/id_ed25519")" "Read|$(rd "$APP/tls/private.key")" "Read|$(rd "$APP/kundendaten/liste.csv")" \
         "Read|$(rd "$APP/daten/kunden.csv")" "Read|$(rd "$TMP/extern/kd/a.txt")" \
         "Grep|$(jq -nc --arg p "$APP/.env" '{pattern: "TOKEN", path: $p}')" "Grep|$(jq -nc --arg p "$APP/kundendaten" '{pattern: "x", path: $p}')" \
         "Glob|$(jq -nc --arg p "$APP" '{pattern: "**/.env*", path: $p}')" "Glob|$(jq -nc '{pattern: "**/*.pem"}')"; do
  erwarte "D block: ${e%%|*} $(kurz "${e#*|}") → Exit 2" 2 "$(LW "${e%%|*}" "${e#*|}" block)"
done
for e in "Read|$(rd "$APP/src/main.ts")" "Read|$(rd "$APP/README.md")" "Read|$(rd "$APP/docs/identity.md")" "Read|$(rd "$APP/src/env.ts")" \
         "Read|$(rd "$APP/src/keyboard.ts")" "Read|$(rd "$APP/kundendaten-oeffentlich/info.md")" "Read|$(rd "$APP/daten/kunden.csv.md")" \
         "Grep|$(jq -nc --arg p "$APP/src" '{pattern: "x", path: $p}')" "Glob|$(jq -nc '{pattern: "src/**/*.ts"}')"; do
  erwarte "D block: ${e%%|*} $(kurz "${e#*|}") frei und still" "0 ja" "$(LW "${e%%|*}" "${e#*|}" block) $(janein still)"
done
erwarte "D warn: Read .env → Exit 2 (Schlüssel-/Zugangsdatei immer gesperrt, Security #55)" 2 "$(LW Read "$(rd "$APP/.env")" warn)"
erwarte "D warn: Read id_ed25519 → Exit 2" 2 "$(LW Read "$(rd "$FH/.ssh/id_ed25519")" warn)"
erwarte "D warn: Read Kundendaten → Exit 0 mit JSON-Hinweis" "0 ja" "$(LW Read "$(rd "$APP/kundendaten/liste.csv")" warn) $(hinweis_json '.')"
erwarte "D aus: Read .env frei und still" "0 ja" "$(LW Read "$(rd "$APP/.env")" aus) $(janein still)"

# ---------- E) Ablehnung durch eine Wache zählt nicht ----------
E_="$APP/.claude/state/eskalation"; mkdir -p "$E_"
abgelehnt() { # abgelehnt <session> <vorher> <Werkzeug> <tool_input-json> [VAR=wert …] → "<Exit der Wache> <Zähler danach>"
  local s="$1" vorher="$2" wz="$3" ti="$4" rc fehl; shift 4; echo "$vorher" > "$E_/$s.zaehler"
  rc=$(hook PreToolUse "$wz" "$(pre_tool "$wz" "$ti" "$s")" "$@"); fehl=$(cat "$TMP/h.err")
  hook PostToolUseFailure "$wz" "$(jq -nc --arg s "$s" --arg t "$wz" --argjson i "$ti" --arg e "PreToolUse:$wz hook error: [guards]: $fehl" --arg cwd "$APP" \
    '{hook_event_name: "PostToolUseFailure", session_id: $s, cwd: $cwd, tool_name: $t, tool_input: $i, error: $e}')" "$@" >/dev/null
  echo "$rc $(zaehler "$APP" "$s")"; }
erwarte "E Sleep-Wache blockt, Zähler bleibt 2" "2 2" "$(abgelehnt s-w 2 Bash '{"command":"sleep 60"}' CLAUDE_PLUGIN_OPTION_SLEEP_WACHE=block)"
erwarte "E Secret-Wache blockt, Zähler bleibt 2" "2 2" "$(abgelehnt s-g 2 Bash "$(jq -nc --arg c "curl -H 'Authorization: $GHP' x" '{command: $c}')")"
erwarte "E Eskalations-Sperre bei 4 blockt, Zähler bleibt 4" "2 4" "$(abgelehnt s-e 4 Bash '{"command":"ls"}')"
erwarte "E Lese-Wache blockt, Zähler bleibt 2" "2 2" "$(abgelehnt s-r 2 Read "$(rd "$APP/.env")" CLAUDE_PLUGIN_OPTION_LESE_WACHE=block)"
echo 2 > "$E_/s-n.zaehler"
hook PostToolUseFailure Bash "$(jq -nc --arg cwd "$APP" '{hook_event_name: "PostToolUseFailure", session_id: "s-n", cwd: $cwd, tool_name: "Bash", tool_input: {command: "false"}, error: "Exit code 1"}')" >/dev/null
erwarte "E echter Fehlschlag zählt weiter (2 → 3)" 3 "$(zaehler "$APP" s-n)"

# ---------- F) Schalter in plugin.json ----------
PJ="$ROOT/.claude-plugin/plugin.json"
erwarte "F sleep_wache: Optionen aus/warn/block" aus,block,warn "$(jq -r '.userConfig.sleep_wache.options // [] | sort | join(",")' "$PJ")"
erwarte "F sleep_wache: Standard warn" warn "$(jq -r '.userConfig.sleep_wache.default // empty' "$PJ")"
erwarte "F lese_wache: Optionen aus/warn/block" aus,block,warn "$(jq -r '.userConfig.lese_wache.options // [] | sort | join(",")' "$PJ")"
erwarte "F kundendaten_pfade: string" string "$(jq -r '.userConfig.kundendaten_pfade.type // empty' "$PJ")"

# ---------- G) Regelblock ----------
regelblock() { local d="$TMP/rb"; rm -rf "$d"; mkdir -p "$d/p" "$d/h" "$d/daten"; git -C "$d/p" init -q
  printf '{"cwd":"%s","source":"startup","session_id":"s-rb"}' "$d/p" \
    | env -i HOME="$d/h" PATH="$PATH" CLAUDE_PLUGIN_DATA="$d/daten" CLAUDE_PLUGIN_OPTION_OPERATOR="$1" bash "$H/session-start.sh" 2>/dev/null; }
im_rahmen() { [ "$1" -gt 300 ] && [ "$1" -lt 1000 ]; }
for op in justin patrick saskia ""; do
  n=$(regelblock "$op" | jq -Rs length)
  erwarte "G Regelblock (Operator ${op:-ohne}) geladen und unter 1000 Zeichen" ja "$(janein im_rahmen "$n")"
  [ "$n" -lt 1000 ] || echo "   gemessen: $n Zeichen"
done
RB="$TMP/rb-justin.txt"; regelblock justin > "$RB"
erwarte "G Kostenzeile im Regelblock (Kosten, Tokens, Minuten, Runden, Nachteile)" ja "$(janein nah "$RB" 'kosten' 'token' 'minuten' 'runden' 'nachteil')"
erwarte "G HQ-Regel ein Turn, ein Bündel paralleler Aufträge" ja "$(janein nah "$RB" 'turn' 'bündel' 'parallel')"

# ---------- H) Merge-Zeitpunkt (Regelblock oder skills/fertig) ----------
S="$ROOT/skills"; FE="$S/fertig/SKILL.md"; HQ="$S/hq/SKILL.md"; AG="$ROOT/agents"
rb_fe() { zeile "$RB" "$@" || zeile "$FE" "$@"; }
erwarte "H nur Zusammengehöriges bündeln" ja "$(janein rb_fe 'bündel|gebündelt' 'zusammengehör')"
erwarte "H fertige, unabhängige Arbeit wartet nie" ja "$(janein rb_fe 'unabhängig' '(^|[^a-z])(nie|nicht)([^a-z]|$)' 'wart')"
erwarte "H sofort: baut auf, wartet, repariert, Mensch benutzt" ja "$(janein rb_fe 'sofort' 'aufbau|baut[^.]*auf' 'wart' 'repar|kaputt' 'benutz')"
erwarte "H im Zweifel mergen" ja "$(janein rb_fe 'im zweifel' 'merg')"
erwarte "H Zwischenstand: »jetzt, weil« / »wartet auf …, weil«" ja "$(janein rb_fe 'jetzt,? weil' 'wartet auf')"

# ---------- I) Kritiker vor jedem Plan (skills/hq und skills/fertig) ----------
for f in "$HQ" "$FE"; do n=$(basename "$(dirname "$f")")
  erwarte "I $n: Kritiker vor dem Plan" ja "$(janein nah "$f" 'kritiker' 'plan')"
  erwarte "I $n: Kritiker als Opus-Subagent mit frischem Kontext" ja "$(janein nah "$f" 'kritiker' 'opus' 'frisch')"
  erwarte "I $n: Funde eingearbeitet, bevor der Mensch den Plan sieht" ja "$(janein nah "$f" 'kritiker|funde' 'eingearbeitet|einarbeit')"
  erwarte "I $n: keine Fragen nach Vorlieben" ja "$(janein nah "$f" 'vorliebe' 'frag')"
  erwarte "I $n: »Nicht belegt« im Plan" ja "$(janein nah "$f" 'nicht belegt')"
done

# ---------- J) Qualitätsregeln (Agent-Prompts, Prüfauftrag, fertig) ----------
erwarte "J builder: Annahmen in den PR-Text" ja "$(janein nah "$AG/builder.md" 'annahmen' 'pr')"
erwarte "J abnahme: falsche Annahme ist ein Befund" ja "$(janein nah "$AG/abnahme.md" 'annahme' 'befund')"
for f in "$AG/builder.md" "$AG/debugger.md" "$FE"; do
  erwarte "J $(basename "$(dirname "$f")")/$(basename "$f"): Rot vor Grün bei Fixes" ja "$(janein nah "$f" '(^|[^a-z])rot([^a-z]|$)' 'grün' 'fix')"
done
erwarte "J abnahme: fehlender Rot-Beleg bei Fixes ist ein Befund" ja "$(janein zeile "$AG/abnahme.md" '(^|[^a-z])rot([^a-z]|$)' 'beleg' 'befund' 'fix')"
erwarte "J abnahme: Beleg zu altem Commit ist veraltet (Befund)" ja "$(janein nah "$AG/abnahme.md" 'beleg' 'veraltet' 'commit|head')"
erwarte "J Qualitätsregeln nicht im Regelblock" nein "$(janein nah "$RB" 'annahmen')"

# ---------- K) Nicht dabei ----------
BO=$(grep -rnE 'bashOutputMaxChars|BASH_MAX_OUTPUT_LENGTH' "$REPO/plugins" "$REPO/templates" "$REPO/docs" "$REPO/.claude-plugin" 2>/dev/null \
  | grep -v '/hooks/tests/' | grep -vE '30000|30\.000|30_000')
erwarte "K bashOutputMaxChars bleibt 30000" "" "$BO"
BASIS="${OPUS_BASIS:-}"
[ -n "$BASIS" ] || BASIS=$(git -C "$REPO" merge-base HEAD origin/main 2>/dev/null || git -C "$REPO" merge-base HEAD main 2>/dev/null)
git -C "$REPO" cat-file -e "${BASIS:-x}^{commit}" 2>/dev/null || BASIS=""
felder() { awk 'NR == 1 && /^---$/ { f = 1; next } f && /^---$/ { exit } f { if ($0 ~ /^(model|effort|tools|maxTurns|description):/) { k = 1; print; next }
  if (k && $0 ~ /^[ \t]/) { print; next } k = 0 }'; }
rumpf() { awk 'NR == 1 && /^---$/ { f = 1; next } f == 1 && /^---$/ { f = 2; next } f == 2 { print }'; }
github_gleich() { git -C "$REPO" diff --quiet "$BASIS" -- .github && [ -z "$(git -C "$REPO" status --porcelain -- .github)" ]; }
if [ -n "$BASIS" ]; then
  erwarte "K .github/ unverändert gegenüber Basis ${BASIS:0:7}" ja "$(janein github_gleich)"
  for a in abnahme security-reviewer solver deployer; do
    p="plugins/work-convention/agents/$a.md"
    erwarte "K $a: model/effort/tools/maxTurns/description unverändert" ja "$(janein [ "$(felder < "$REPO/$p")" = "$(git -C "$REPO" show "$BASIS:$p" 2>/dev/null | felder)" ])"
  done
  for a in security-reviewer solver deployer; do
    p="plugins/work-convention/agents/$a.md"
    erwarte "K $a: Auftragstext unverändert" ja "$(janein [ "$(rumpf < "$REPO/$p")" = "$(git -C "$REPO" show "$BASIS:$p" 2>/dev/null | rumpf)" ])"
  done
else
  uebersprungen "K .github/ und Prüf-Agenten unverändert" "keine Basis (OPUS_BASIS setzen oder origin/main holen)"
fi
erwarte "K hooks.json gültig" 0 "$(jq -e . "$ROOT/hooks/hooks.json" >/dev/null 2>&1; echo $?)"

echo "Opus-Tests P3: $((T - F))/$T grün$([ "$U" -gt 0 ] && echo ", $U übersprungen")"
[ "$F" -eq 0 ]
