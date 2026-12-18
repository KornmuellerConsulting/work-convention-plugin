#!/usr/bin/env bash
# Opus-Tests MIGRATE-030 (v4 P2 Startlast), geschrieben von der HQ (Opus) VOR dem Bau.
# Die Bau-Session implementiert dagegen und ändert diese Datei NICHT
# (Hash in .opus-tests/MIGRATE-030.sha256; `sha256sum -c .opus-tests/MIGRATE-030.sha256` muss grün sein).
# Lauf: bash plugins/work-convention/hooks/tests/test-p2-opus.sh  (Exit ≠ 0 bei einem Fehler)
#
# Schnittstelle, die diese Tests festlegen:
# A) Agent-Hüllen (plugins/work-convention/agents/*.md, YAML-Frontmatter zwischen den ersten beiden ---)
#    - Jeder Agent: disallowedTools enthält „mcp__*“ (Zeichenkette, kommagetrennt, oder YAML-Liste).
#    - omitClaudeMd: true genau bei runner und researcher, sonst fehlt es oder ist false.
#    - Prüf-Agenten abnahme, security-reviewer, solver, deployer: Frontmatter ohne disallowedTools/omitClaudeMd
#      und der Text nach dem Frontmatter bleiben inhaltlich gleich wie in main 73c0729 (Prüfsummen unten).
#    - Kein Agent setzt hooks, mcpServers, permissionMode oder initialPrompt (in Plugin-Agents wirkungslos).
#    - Kein Agent erlaubt in tools ein mcp__-Werkzeug.
# B) Vorlage templates/CLAUDE.md
#    - höchstens 80 Zeilen; keine Regelzeile des Regelblocks (session-start.sh, Zeilen „- …“) doppelt;
#    - keine Erlaubnis für direkten Push auf main, --no-verify oder --admin (nur verneint erwähnt);
#    - mindestens 2 Auslöser-Verweise „… lies …<datei>.md“.
# C) scripts/startlast-einrichten.sh (läuft im Projekt-Wurzelordner = aktuelles Verzeichnis)
#    - ohne Option: Trockenlauf, Exit 0, ändert weder Projekt noch HOME, ruft claude nicht verändernd auf;
#    - --anwenden: ändert das Projekt (Dateien unter dem Projekt und/oder claude-Aufrufe mit --scope project / -s project),
#      fasst ~/.claude/settings.json nicht an, deaktiviert/entfernt work-convention nie; zweimal = gleicher Stand;
#      die Sicherung liegt außerhalb des Projekts und wird vom zweiten Lauf nicht überschrieben;
#    - --zurueck: stellt den Projektstand von vor dem ersten --anwenden wieder her;
#    - unbekannte Option: Exit ≠ 0, keine Änderung.
#    Verändernde claude-Aufrufe = Argumente mit install|uninstall|enable|disable|remove|add|update.
# D) docs/STARTLAST.md nennt --zurueck und /context.
set -uo pipefail
H="$(cd "$(dirname "$0")/.." && pwd)"; ROOT="$(cd "$H/.." && pwd)"; REPO="$(cd "$ROOT/../.." && pwd)"
F=0; T=0; TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
erwarte() { T=$((T + 1)); if [ "$2" = "$3" ]; then echo "✔ $1"; else echo "✘ $1 (erwartet $2, bekommen $3)"; F=$((F + 1)); fi; }
command -v ruby >/dev/null || { echo "✘ ruby fehlt (für YAML-Frontmatter)"; exit 1; }

# ---------- A) Agent-Hüllen ----------
FM="$TMP/fm.rb"
cat > "$FM" <<'RB'
require "yaml"; require "json"; require "digest"
t = File.read(ARGV[1], encoding: "UTF-8"); m = t.match(/\A---\n(.*?)\n---\n/m) or (puts "KEIN_FM"; exit)
h = YAML.safe_load(m[1]) || {}
liste = ->(v) { v.is_a?(Array) ? v.map(&:to_s) : v.to_s.split(",").map(&:strip) }
case ARGV[0]
when "dis"  then puts(liste.(h["disallowedTools"]).include?("mcp__*") ? "ja" : "nein")
when "omit" then puts(h["omitClaudeMd"] == true ? "ja" : "nein")
when "verboten" then puts((%w[hooks mcpServers permissionMode initialPrompt] & h.keys).join(",").then { |s| s.empty? ? "keins" : s })
when "mcptools" then puts(liste.(h["tools"]).any? { |x| x.start_with?("mcp__") } ? "ja" : "nein")
when "fm" then h.delete("disallowedTools"); h.delete("omitClaudeMd"); puts Digest::SHA256.hexdigest(JSON.generate(h.sort.to_h))
when "text" then puts Digest::SHA256.hexdigest(t[m[0].length..])
end
RB
AG="$ROOT/agents"
for f in "$AG"/*.md; do
  n=$(basename "$f" .md)
  erwarte "A $n: disallowedTools enthält mcp__*" ja "$(ruby "$FM" dis "$f")"
  case "$n" in runner|researcher) soll=ja ;; *) soll=nein ;; esac
  erwarte "A $n: omitClaudeMd nur bei runner/researcher" "$soll" "$(ruby "$FM" omit "$f")"
  erwarte "A $n: keine in Plugins wirkungslosen Felder" keins "$(ruby "$FM" verboten "$f")"
  erwarte "A $n: tools ohne mcp__-Werkzeug" nein "$(ruby "$FM" mcptools "$f")"
done
for n in runner researcher abnahme security-reviewer solver deployer; do
  erwarte "A $n.md vorhanden" ja "$([ -f "$AG/$n.md" ] && echo ja || echo nein)"
done
# Prüfsummen aus main 73c0729 (Frontmatter ohne die beiden neuen Felder, JSON sortiert; Text nach dem Frontmatter)
pruef() { erwarte "A $1: Frontmatter sonst unverändert" "$2" "$(ruby "$FM" fm "$AG/$1.md")"
          [ "$3" = - ] || erwarte "A $1: Auftragstext unverändert" "$3" "$(ruby "$FM" text "$AG/$1.md")"; }
# abnahme: Auftragstext nicht eingefroren – P3 (#47) ergänzt dort Annahmen, Rot-vor-Grün und Beleg zum Head.
pruef abnahme           6a097909566db96a50dbe21b3752b231d4a69c1e5f3a2f476f9c1e4834e0336b -
pruef security-reviewer 05dbfa0e996e7c4ae09ca724564a4a659e5049ede15f33eab0328b59798a3d1d 54d656b424a26559367a0a617925bafeb6635bce8dd813e47927c6e1eb27ff02
pruef solver            1cb6fb0baf52cd08b5d306a8c9b17c1c156f993d4597184424fba2af9bf5ff37 639153e074db52c190c9624c1dcafd8a17f539034368cbf59131b576838cfe15
pruef deployer          c12776df0326d84bb1ce10ebd95e1280a4ceb8fcfa43431e09b8b91b56af8d93 190c733e8f686060dbc8b73902dae7cf1beda90916e04c5d15c6d4a7ad38c58b

# ---------- B) Vorlage ----------
V="$REPO/templates/CLAUDE.md"
erwarte "B Vorlage höchstens 80 Zeilen" ja "$([ -f "$V" ] && [ "$(wc -l < "$V")" -le 80 ] && echo ja || echo nein)"
doppelt=0
while IFS= read -r z; do
  k=$(printf '%s' "$z" | sed -E 's/^- //; s/\*\*//g' | cut -c1-28)
  [ "${#k}" -ge 20 ] && grep -qF -- "$k" "$V" 2>/dev/null && { echo "   doppelt: $k"; doppelt=$((doppelt + 1)); }
done < <(sed -n '/cat <<REGELN/,/^REGELN$/p' "$H/session-start.sh" | grep '^- ' | sed 's/\$[A-Z]*//g')
erwarte "B keine Regelzeile doppelt in der Vorlage" 0 "$doppelt"
erlaubt=$(grep -niE 'push[^|]*(auf|nach|to) main|--no-verify|--admin' "$V" 2>/dev/null | grep -viE 'nie|kein|nicht|verboten|niemals' | wc -l | tr -d ' ')
erwarte "B Vorlage erlaubt keinen Push auf main, --no-verify, --admin" 0 "$erlaubt"
erwarte "B mindestens 2 Auslöser-Verweise (lies … .md)" ja "$([ "$(grep -ciE 'lies[^.]*[A-Za-z0-9_/-]+\.md' "$V" 2>/dev/null)" -ge 2 ] && echo ja || echo nein)"

# ---------- C) startlast-einrichten.sh ----------
S="$ROOT/scripts/startlast-einrichten.sh"
erwarte "C Skript vorhanden und Syntax ok" 0 "$([ -f "$S" ] && bash -n "$S" 2>/dev/null; echo $?)"
FH="$TMP/home"; P="$TMP/projekt"; BIN="$TMP/bin"; LOG="$TMP/claude.log"
mkdir -p "$FH/.claude" "$P/.claude" "$BIN"
printf '{"model":"sonnet"}\n' > "$FH/.claude/settings.json"
printf '{"permissions":{}}\n' > "$P/.claude/settings.json"; printf 'x\n' > "$P/README.md"; git -C "$P" init -q
cat > "$BIN/claude" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$LOG"
case "\$*" in
  "plugin list --json"*) cat <<'J'
[{"id":"work-convention@kornmueller-empire","version":"3.2.0","scope":"user","enabled":true,"projectEnabled":false},
 {"id":"context7@claude-plugins-official","version":"1","scope":"user","enabled":true,"projectEnabled":false,"mcpServers":{"context7":{"type":"http","url":"https://example.invalid"}}},
 {"id":"playwright@claude-plugins-official","version":"1","scope":"user","enabled":true,"projectEnabled":false},
 {"id":"superpowers@claude-plugins-official","version":"1","scope":"user","enabled":true,"projectEnabled":false}]
J
  ;;
  "mcp list"*) printf 'Keine MCP-Server konfiguriert.\n' ;;
esac
exit 0
EOF
chmod +x "$BIN/claude"
summe() { (cd "$1" && find . -path ./.git -prune -o -type f -print | LC_ALL=C sort | while IFS= read -r d; do printf '%s ' "$d"; shasum -a 256 "$d" | cut -c1-64; done) | shasum -a 256 | cut -c1-64; }
st() { (cd "$P" && env -i HOME="$FH" PATH="$BIN:$PATH" CLAUDE_PROJECT_DIR="$P" bash "$S" "$@" >"$TMP/out" 2>&1); echo $?; }
veraendernd() { grep -E '(^| )(install|uninstall|enable|disable|remove|add|update)( |$)' "$LOG" 2>/dev/null; }
P0=$(summe "$P"); HS0=$(shasum -a 256 "$FH/.claude/settings.json" | cut -c1-64)
: > "$LOG"
erwarte "C unbekannte Option → Exit ≠ 0" ja "$([ "$(st --gibtsnicht)" != 0 ] && echo ja || echo nein)"
erwarte "C unbekannte Option ändert nichts" "$P0" "$(summe "$P")"
: > "$LOG"
erwarte "C Trockenlauf Exit 0" 0 "$(st)"
erwarte "C Trockenlauf ändert das Projekt nicht" "$P0" "$(summe "$P")"
erwarte "C Trockenlauf ändert ~/.claude/settings.json nicht" "$HS0" "$(shasum -a 256 "$FH/.claude/settings.json" | cut -c1-64)"
erwarte "C Trockenlauf ruft claude nicht verändernd auf" "" "$(veraendernd)"
: > "$LOG"
erwarte "C --anwenden Exit 0" 0 "$(st --anwenden)"
P1=$(summe "$P"); V1=$(veraendernd)
erwarte "C --anwenden bewirkt etwas (Projekt oder claude --scope project)" ja "$([ "$P1" != "$P0" ] || [ -n "$V1" ] && echo ja || echo nein)"
erwarte "C verändernde claude-Aufrufe nur mit Scope project" "" "$(printf '%s\n' "$V1" | grep -v '^$' | grep -vE -- '(--scope|-s) project')"
erwarte "C work-convention wird nie deaktiviert/entfernt" "" "$(printf '%s\n' "$V1" | grep -E 'disable|uninstall|remove' | grep 'work-convention')"
erwarte "C --anwenden lässt ~/.claude/settings.json unverändert" "$HS0" "$(shasum -a 256 "$FH/.claude/settings.json" | cut -c1-64)"
erwarte "C keine Sicherung im Projektordner" "" "$(cd "$P" && find . -path ./.git -prune -o \( -iname '*sicherung*' -o -iname '*backup*' -o -iname '*.bak' -o -iname '*.orig' \) -print)"
: > "$LOG"
erwarte "C --anwenden zweimal Exit 0" 0 "$(st --anwenden)"
erwarte "C --anwenden zweimal = gleicher Projektstand" "$P1" "$(summe "$P")"
erwarte "C --zurueck Exit 0" 0 "$(st --zurueck)"
erwarte "C --zurueck stellt den Stand vor dem ersten --anwenden her" "$P0" "$(summe "$P")"
erwarte "C --zurueck lässt ~/.claude/settings.json unverändert" "$HS0" "$(shasum -a 256 "$FH/.claude/settings.json" | cut -c1-64)"

# ---------- D) Doku ----------
D="$REPO/docs/STARTLAST.md"
erwarte "D docs/STARTLAST.md nennt --zurueck und /context" ja "$(grep -qF -- '--zurueck' "$D" 2>/dev/null && grep -qF '/context' "$D" && echo ja || echo nein)"

echo "Opus-Tests P2: $((T - F))/$T grün"
[ "$F" -eq 0 ]
