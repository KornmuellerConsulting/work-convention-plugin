#!/usr/bin/env bash
# Tests Runde 6 Teil A (MIGRATE-030, MIGRATE-033): bash plugins/work-convention/hooks/tests/test-runde6.sh
#   1. startlast-einrichten.sh fasst @builtin-Plugins nie an und stellt den Nutzerbereich (~/.claude/settings.json) byte-gleich
#      wieder her, wenn `claude plugin disable … --scope project` doch dorthin schreibt (claude-Attrappe, kein echtes claude).
#   2. Runner-Regel (opus_befunde in stufe1.sh UND vor-tor.sh): Zeilen von test-runner.sh, die im Tag-Stand genauso entfernt oder
#      geändert sind, sind erlaubt; alle anderen Änderungen bleiben rot.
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

echo "test-runde6: $((N - F))/$N grün"; [ "$F" = 0 ]
