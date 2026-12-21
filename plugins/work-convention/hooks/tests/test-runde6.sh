#!/usr/bin/env bash
# Tests Runde 6 Teil A (MIGRATE-030, MIGRATE-033): bash plugins/work-convention/hooks/tests/test-runde6.sh
#   1. startlast-einrichten.sh fasst @builtin-Plugins nie an und stellt den Nutzerbereich (~/.claude/settings.json) byte-gleich
#      wieder her, wenn `claude plugin disable … --scope project` doch dorthin schreibt (claude-Attrappe, kein echtes claude).
#   2. Runner-Regel (opus_befunde in stufe1.sh UND vor-tor.sh): Zeilen von test-runner.sh, die im Tag-Stand genauso entfernt oder
#      geändert sind, sind erlaubt; alle anderen Änderungen bleiben rot.
#   3. ruhe-wache.sh sagt in einer HQ mit gültiger Marke bei einer Nachricht des Menschen „HQ-Wechsel fällig“ (PLUGIN-048).
# Eigene Datei, nicht test-runner.sh: Der Runner ist eine Opus-Datei (byte-gleich mit dem Tag), neue Tests kommen nicht hinein.
set -uo pipefail
ROOT=$(cd "$(dirname "$0")/../../../.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
N=0; F=0
pruef() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "✔ $1"; else echo "✘ $1 (erwartet [$2], bekommen [$3])"; F=$((F + 1)); fi; }
command -v jq >/dev/null || { echo "test-runde6: jq fehlt" >&2; exit 1; }

echo "— startlast-einrichten.sh: @builtin und Nutzerbereich"
mkdir -p "$T/bin" "$T/home/.claude" "$T/proj" "$T/daten"
cat > "$T/bin/claude" <<'STUB'
#!/usr/bin/env bash
# Attrappe: plugin list liefert vier aktive Plugins; plugin disable schreibt bei @builtin und bei schreibt@… in den NUTZERBEREICH
# (so verhielt sich die echte CLI 2.1.332), sonst ins Projekt.
if [ "$1 $2" = "plugin list" ]; then
  echo '[{"id":"work-convention@x","enabled":true},{"id":"eins@builtin","enabled":true},{"id":"zwei@markt","enabled":true},{"id":"schreibt@markt","enabled":true}]'
  exit 0
fi
if [ "$1 $2" = "plugin disable" ]; then
  echo "$3" >> "$CLAUDE_LOG"
  case "$3" in
    *@builtin|schreibt@*) mkdir -p "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"; echo '{"enabledPlugins":{"VERAENDERT":false}}' > "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json" ;;
    *) mkdir -p "$PWD/.claude"; printf '{"enabledPlugins":{"%s":false}}\n' "$3" > "$PWD/.claude/settings.json" ;;
  esac
  exit 0
fi
exit 1
STUB
chmod +x "$T/bin/claude"
printf '{"enabledPlugins":{"eins@builtin":true},"model":"opus"}\n' > "$T/home/.claude/settings.json"
cp "$T/home/.claude/settings.json" "$T/nutzer.vorher"
: > "$T/claude.log"
( cd "$T/proj" && git init -q . && HOME="$T/home" CLAUDE_CONFIG_DIR="$T/home/.claude" CLAUDE_LOG="$T/claude.log" CLAUDE_PLUGIN_DATA="$T/daten" PATH="$T/bin:$PATH" \
    bash "$ROOT/plugins/work-convention/scripts/startlast-einrichten.sh" --anwenden >"$T/out" 2>"$T/err" )
pruef "Nutzerbereich nach --anwenden byte-gleich" "gleich" "$(cmp -s "$T/home/.claude/settings.json" "$T/nutzer.vorher" && echo gleich || echo anders)"
pruef "@builtin-Plugin wird nie an disable übergeben" "0" "$(grep -c 'builtin' "$T/claude.log")"
pruef "Plugin ohne Nutzerbereich-Schreiben wird abgeschaltet" "ja" "$(grep -q 'zwei@markt' "$T/claude.log" && jq -e '.enabledPlugins["zwei@markt"] == false' "$T/proj/.claude/settings.json" >/dev/null 2>&1 && echo ja || echo nein)"
pruef "Schreibt-in-den-Nutzerbereich: Meldung und übersprungen" "ja" "$(grep -q 'schreibt@markt: schreibt in den Nutzerbereich, übersprungen' "$T/err" && echo ja || echo nein)"
pruef "work-convention bleibt unberührt" "0" "$(grep -c 'work-convention' "$T/claude.log")"
# Nutzerbereich fehlt vorher: die Attrappe legt ihn an, das Skript entfernt ihn wieder
rm -f "$T/home/.claude/settings.json"; rm -rf "$T/proj/.claude" "$T/daten"; : > "$T/claude.log"
( cd "$T/proj" && HOME="$T/home" CLAUDE_CONFIG_DIR="$T/home/.claude" CLAUDE_LOG="$T/claude.log" CLAUDE_PLUGIN_DATA="$T/daten" PATH="$T/bin:$PATH" \
    bash "$ROOT/plugins/work-convention/scripts/startlast-einrichten.sh" --anwenden >/dev/null 2>&1 )
pruef "Nutzerbereich fehlte vorher: bleibt fehlend" "fehlt" "$([ -e "$T/home/.claude/settings.json" ] && echo da || echo fehlt)"
# Trockenlauf listet kein @builtin
pruef "Trockenlauf: kein @builtin im Vorschlag" "0" "$(cd "$T/proj" && HOME="$T/home" CLAUDE_CONFIG_DIR="$T/home/.claude" CLAUDE_PLUGIN_DATA="$T/daten" PATH="$T/bin:$PATH" bash "$ROOT/plugins/work-convention/scripts/startlast-einrichten.sh" 2>&1 | grep -c 'builtin')"

echo "— Runner-Regel (opus_befunde): Tag-Stand erlaubt"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
R="$T/r"; RUNNER=plugins/work-convention/hooks/tests/test-runner.sh
mkdir -p "$R/$(dirname "$RUNNER")"
g() { git -C "$R" "$@"; }
g init -q -b main . 2>/dev/null || { g init -q .; g checkout -q -b main; }
g config core.autocrlf false
printf 'echo A\necho B\necho C\n' > "$R/$RUNNER"; g add -A; g commit -q -m basis; BASIS=$(g rev-parse HEAD)
# Tag-Stand der HQ: B ersetzt durch B2, neue Zeile D
g checkout -q -b tagstand; printf 'echo A\necho B2\necho C\necho D\n' > "$R/$RUNNER"; g commit -q -am tag; g tag opus-tests/T-1
# (a) Head wie der Tag: erlaubt
g checkout -q "$BASIS" 2>/dev/null; g checkout -q -b kopf-a; printf 'echo A\necho B2\necho C\necho D\n' > "$R/$RUNNER"; g commit -q -am a; HA=$(g rev-parse HEAD)
# (b) Änderung nicht im Tag: C entfernt
g checkout -q "$BASIS" 2>/dev/null; g checkout -q -b kopf-b; printf 'echo A\necho B\n' > "$R/$RUNNER"; g commit -q -am b; HB=$(g rev-parse HEAD)
# (c) nur neue Zeilen angehängt, nichts entfernt (Tag-Stand fehlt dafür): bleibt durch die Opus-Datei-Regel rot, nicht durch die Runner-Regel
g checkout -q "$BASIS" 2>/dev/null; g checkout -q -b kopf-c; printf 'echo A\necho B\necho C\necho X\n' > "$R/$RUNNER"; g commit -q -am c; HC=$(g rev-parse HEAD)
befunde() {   # $1 Skript, $2 Head, $3 Tickets → Ausgabe von opus_befunde im Testrepo
  local f=$T/fn.sh
  awk '/^OPUS_RE=/{s=1} s{print} s && /^opus_befunde\(\)/{o=1} s && o && /^}$/{exit}' "$ROOT/$1" > "$f"
  # shellcheck source=/dev/null
  ( cd "$R" && set +u && . "$f" && opus_befunde "$BASIS" "$2" "$3" 2>/dev/null ); }
hat() {   # $1 Skript, $2 Head, $3 Tickets, $4 Muster → ja|nein (Ausgabe erst einsammeln: grep -q in der Pipe wäre mit pipefail SIGPIPE-anfällig)
  local out; out=$(befunde "$1" "$2" "$3"); if grep -q -- "$4" <<<"$out"; then echo ja; else echo nein; fi; }
for S in .github/abnahme/stufe1.sh plugins/work-convention/scripts/vor-tor.sh; do
  n=$(basename "$S")
  pruef "$n: Änderung wie im Tag (B ersetzt, D neu) → grün" "" "$(befunde "$S" "$HA" T-1)"
  pruef "$n: Änderung nicht im Tag (C entfernt) → rot durch die Runner-Regel" "ja" "$(hat "$S" "$HB" T-1 'Zeilen früherer Blöcke')"
  pruef "$n: Änderung nicht im Tag (C entfernt), Ticket ohne Tag → rot" "ja" "$(hat "$S" "$HB" "" 'test-runner.sh')"
  pruef "$n: Änderung wie im Tag, aber Ticket ohne Tag → rot (kein Tag-Stand)" "ja" "$(hat "$S" "$HA" "" 'test-runner.sh')"
  pruef "$n: nur angehängte Zeile, nicht wie im Tag → rot" "ja" "$(hat "$S" "$HC" T-1 'test-runner.sh')"
  pruef "$n: Runner unverändert, Ticket ohne Tag → grün" "" "$(befunde "$S" "$BASIS" "")"
done

echo "— ruhe-wache.sh: Ansage HQ-Wechsel fällig (PLUGIN-048)"
RW="$ROOT/plugins/work-convention/hooks/ruhe-wache.sh"
HQW="$T/hq-ansage"; mkdir -p "$HQW/.claude/state"; git -C "$HQW" init -q; git -C "$HQW" commit -q --allow-empty -m "chore(DEMO-1): start"
git -C "$HQW" checkout -q -b hq-ansage; printf '# HQ\nZeile 2\n' > "$HQW/HQ.md"
NHQ="$T/normal-ansage"; mkdir -p "$NHQ/.claude/state"; git -C "$NHQ" init -q; git -C "$NHQ" commit -q --allow-empty -m "chore(DEMO-1): start"; printf '# x\n' > "$NHQ/HQ.md"
RJ=$(date +%s)
iso() { date -u -d "@$1" +%Y-%m-%dT%H:%M:%S.000Z 2>/dev/null || date -u -r "$1" +%Y-%m-%dT%H:%M:%S.000Z; }
TPR="$T/ansage.jsonl"   # letzte Antwort vor 5 min, Kontext 100k: legt selbst keine Marke an und löst keinen Pausenhinweis aus
jq -nc --arg ts "$(iso $((RJ - 300)))" '{type:"assistant",timestamp:$ts,isSidechain:false,message:{role:"assistant",usage:{input_tokens:10,cache_read_input_tokens:99990,cache_creation_input_tokens:0,output_tokens:100},content:[{type:"text",text:"ok"}]}}' > "$TPR"
ZEILE="HQ-Wechsel fällig: laufenden Schritt abschließen, HQ.md auf Stand bringen, dann Skill work-convention:hq-wechsel ausführen."
ansage() {   # $1 Ordner $2 Herkunft (human|peer) [env…] → „<Exit>|<stdout>“
  local d="$1" k="$2"; shift 2
  local ein; ein=$(jq -nc --arg d "$d" --arg t "$TPR" --arg k "$k" '{cwd:$d,transcript_path:$t,prompt:"x",origin:{kind:$k}}')
  local o; o=$(printf '%s' "$ein" | env -i HOME="$T/home" PATH="$PATH" "$@" bash "$RW" 2>/dev/null); echo "$?|$o"; }
marke() { rm -f "$HQW/.claude/state/hq-wechsel-marke"; [ -z "${1:-}" ] || printf '%s\n' "$1" > "$HQW/.claude/state/hq-wechsel-marke"; }
marke "$((RJ - 60))"
pruef "Ansage: gültige Marke, Mensch → genau die Zeile, Exit 0" "0|🔁 $ZEILE" "$(ansage "$HQW" human)"
pruef "Ansage: Marke 1 h 59 min alt, Mensch → Zeile" "0|🔁 $ZEILE" "$(marke "$((RJ - 7140))"; ansage "$HQW" human)"
pruef "Ansage: Marke 3 h alt → keine Zeile, Exit 0" "0|" "$(marke "$((RJ - 10800))"; ansage "$HQW" human)"
pruef "Ansage: Marke aus der Zukunft → keine Zeile" "0|" "$(marke "$((RJ + 600))"; ansage "$HQW" human)"
pruef "Ansage: Marke ohne Ziffern → keine Zeile" "0|" "$(marke "gestern"; ansage "$HQW" human)"
pruef "Ansage: keine Marke → keine Zeile, Exit 0" "0|" "$(marke; ansage "$HQW" human)"
printf '%s\n' "$((RJ - 60))" > "$T/marke-ziel"; rm -f "$HQW/.claude/state/hq-wechsel-marke"; ln -s "$T/marke-ziel" "$HQW/.claude/state/hq-wechsel-marke"
pruef "Ansage: Marke als Symlink → keine Zeile, Exit 0" "0|" "$(ansage "$HQW" human)"
marke "$((RJ - 60))"
pruef "Ansage: Turn ohne Mensch (peer) → still" "0|" "$(ansage "$HQW" peer)"
pruef "Ansage: ruhe_wache=aus → still" "0|" "$(ansage "$HQW" human CLAUDE_PLUGIN_OPTION_RUHE_WACHE=aus)"
printf '%s\n' "$((RJ - 60))" > "$NHQ/.claude/state/hq-wechsel-marke"
pruef "Ansage: kein HQ-Worktree (Marke liegt trotzdem) → keine Zeile, Exit 0" "0|" "$(ansage "$NHQ" human)"
rm -f "$HQW/HQ.md"; printf '%s\n' "$((RJ - 60))" > "$HQW/.claude/state/hq-wechsel-marke"
pruef "Ansage: HQ ohne HQ.md → keine Zeile" "0|" "$(ansage "$HQW" human)"
pruef "Ansage: kaputte Eingabe → Exit 0, still" "0|" "$(printf 'kein json {' | env -i HOME="$T/home" PATH="$PATH" bash "$RW" >"$T/o" 2>/dev/null; echo "$?|$(cat "$T/o")")"

echo "— opusplan als vereinbarte Modellwahl (PLUGIN-049)"
PL="$ROOT/plugins/work-convention"
hcm() {   # $1 settings.json → Ausgabe des Healthchecks (Modellzeile)
  local h="$T/hcm-home"; rm -rf "$h"; mkdir -p "$h/.claude" "$h/app"; printf '%s' "$1" > "$h/.claude/settings.json"; git -C "$h/app" init -q
  env -u CLAUDE_CODE_SUBAGENT_MODEL HOME="$h" CLAUDE_PROJECT_DIR="$h/app" bash "$PL/scripts/healthcheck.sh" 2>&1 </dev/null | grep -iE 'Modell|Standardmodell' | grep -viE 'Subagent|Agent'; }
pruef "Healthcheck opusplan: ok mit Haken" "ja nein" "$(o=$(hcm '{"model":"opusplan","effortLevel":"high"}'); echo "$(grep -q '✅ Modell opusplan' <<<"$o" && echo ja || echo nein) $(grep -q '⚠' <<<"$o" && echo ja || echo nein)")"
pruef "Healthcheck opus: Warnung mit Hinweis auf opusplan" "ja ja" "$(o=$(hcm '{"model":"opus","effortLevel":"high"}'); echo "$(grep -q '⚠.*Standardmodell nicht opusplan' <<<"$o" && echo ja || echo nein) $(grep -q 'opusplan' <<<"$o" && echo ja || echo nein)")"
pruef "Healthcheck ohne Modell: Warnung mit Hinweis auf opusplan" "ja ja" "$(o=$(hcm '{"effortLevel":"high"}'); echo "$(grep -q '⚠.*Standardmodell nicht opusplan' <<<"$o" && echo ja || echo nein) $(grep -q 'opusplan' <<<"$o" && echo ja || echo nein)")"
pruef "Healthcheck sonnet: bleibt ok" "ja" "$(grep -q '✅ Modell Sonnet' <<<"$(hcm '{"model":"sonnet","effortLevel":"high"}')" && echo ja || echo nein)"
pruef "Healthcheck: Aufwand-Prüfung unverändert (high ok, sonst Warnung)" "ja ja" "$(h=$T/hcm-home; hcm '{"model":"opusplan","effortLevel":"high"}' >/dev/null; a=$(env -u CLAUDE_CODE_SUBAGENT_MODEL HOME="$h" CLAUDE_PROJECT_DIR="$h/app" bash "$PL/scripts/healthcheck.sh" 2>&1 </dev/null | grep -c '✅ Aufwand high'); hcm '{"model":"opusplan"}' >/dev/null; b=$(env -u CLAUDE_CODE_SUBAGENT_MODEL HOME="$h" CLAUDE_PROJECT_DIR="$h/app" bash "$PL/scripts/healthcheck.sh" 2>&1 </dev/null | grep -c '⚠️  Aufwand nicht high'); echo "$([ "$a" = 1 ] && echo ja || echo nein) $([ "$b" = 1 ] && echo ja || echo nein)")"
rb() {   # $1 Operator → Regelblock (Ausgabe des echten session-start.sh)
  local d="$T/rb-$1x"; rm -rf "$d"; mkdir -p "$d/p" "$d/h" "$d/daten"; git -C "$d/p" init -q
  printf '{"cwd":"%s","source":"startup","session_id":"s-rb"}' "$d/p" | (cd "$d/p" && env -i HOME="$d/h" PATH="$PATH" CLAUDE_PROJECT_DIR="$d/p" CLAUDE_PLUGIN_ROOT="$PL" CLAUDE_PLUGIN_DATA="$d/daten" CLAUDE_PLUGIN_OPTION_OPERATOR="$1" bash "$PL/hooks/session-start.sh") 2>/dev/null; }
for op in justin patrick ""; do
  b=$(rb "$op")
  z=$(grep -iE 'plan-modus' <<<"$b")
  pruef "Regelblock ${op:-ohne Operator}: Plan-Modus-Satz (Neues, Architektur, knifflige Fehler, Opus, Sonnet)" "ja" "$(grep -qi 'architektur' <<<"$z" && grep -qi 'knifflig' <<<"$z" && grep -qi 'opus' <<<"$z" && grep -qi 'sonnet' <<<"$z" && echo ja || echo nein)"
done
for op in justin patrick saskia ""; do pruef "Regelblock ${op:-ohne Operator}: unter 1000 Zeichen" "ja" "$([ "$(rb "$op" | jq -Rs length)" -lt 1000 ] && echo ja || echo nein)"; done
pruef "Pins unverändert: abnahme und security-reviewer Opus, builder Sonnet" "opus opus sonnet" "$(for a in abnahme security-reviewer builder; do sed -n 's/^model: *//p' "$PL/agents/$a.md" | head -1 | tr -d ' \r'; done | tr '\n' ' ' | sed 's/ $//')"
pruef "Doku: MODEL_ROUTING.md und EINRICHTEN.md nennen opusplan mit Begründung" "ja ja" "$(grep -q 'opusplan' "$ROOT/docs/MODEL_ROUTING.md" && grep -q 'Warum `opusplan`' "$ROOT/docs/MODEL_ROUTING.md" && echo ja || echo nein) $(grep -q 'opusplan' "$ROOT/docs/EINRICHTEN.md" && echo ja || echo nein)"

echo "test-runde6: $((N - F))/$N grün"; [ "$F" = 0 ]
