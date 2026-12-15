#!/usr/bin/env bash
# usage-bericht.sh auto | messen <version> <start-epoch> <ende-epoch> — Verbrauch je Plugin-Version (PLUGIN-042)
# Misst ohne Modell: liest die Transkripte unter ~/.claude/projects (message.usage, je Antwort einmal).
# Fenster einer Version: 24 h ab dem ersten Start mit ihr (versionen.txt), höchstens bis zur nächsten Version.
# auto (SessionStart, async, höchstens alle 6 h): eigenen Bericht schreiben und privat senden (Issue „usage-berichte“
# in usage_repo, nur wenn das Repo privat ist); auf Justins Rechner Auswertung, Nachtrag (Patrick) oder Hinweis in
# den Postausgang legen. Zustellung: Justin nur in der HQ Work-Plugin (hooks/usage-meldung.sh), sonst beim
# Sessionstart. Zustand in ${CLAUDE_PLUGIN_DATA}. Nur Zahlen und Namen, nie committen.
# Warum Transkripte statt OpenTelemetry: OTel-Metriken brauchen einen laufenden Collector; ohne ihn bleibt lokal
# nichts liegen. Gegen Formatänderungen: Drift-Test mit echtem, anonymisiertem Transkript und Feld "warnung".
set -uo pipefail
H="${USAGE_HOME:-$HOME/.claude}"; U="${USAGE_DATEN:-${CLAUDE_PLUGIN_DATA:-$H/work-convention}}/usage"; PA="$U/postausgang"; mkdir -p "$PA" "$U/zugestellt"
JETZT="${USAGE_NOW:-$(date +%s)}"; TAG=86400
ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
VER="${USAGE_VERSION:-$(jq -r .version "$ROOT/.claude-plugin/plugin.json" 2>/dev/null)}"
OP="${CLAUDE_PLUGIN_OPTION_OPERATOR:-$(jq -r '.pluginConfigs["work-convention@kornmueller-empire"].options.operator // "unbekannt"' "$H/settings.json" 2>/dev/null)}"
REPO="${CLAUDE_PLUGIN_OPTION_USAGE_REPO:-}"
iso() { date -u -r "$1" +%FT%TZ 2>/dev/null || date -u -d "@$1" +%FT%TZ; }
geburt() { local b; b=$(stat -c %W "$1" 2>/dev/null || stat -f %B "$1" 2>/dev/null); [ "${b:-0}" -gt 0 ] 2>/dev/null || b=$(stat -c %Y "$1" 2>/dev/null || stat -f %m "$1"); echo "$b"; }   # GNU zuerst
versionen() {   # "<epoch> <version>" aufsteigend: erster Start mit der Version; einmalig vorbelegt aus dem Cache
  if [ -n "${USAGE_VERSIONEN:-}" ]; then printf '%s\n' "$USAGE_VERSIONEN"; return; fi
  [ -f "$U/versionen.txt" ] || for d in "$H/plugins/cache/kornmueller-empire/work-convention"/*/; do
    v=$(basename "$d"); [[ $v =~ ^[0-9]+(\.[0-9]+)+$ ]] && [ "$v" != "$VER" ] && printf '%s %s\n' "$(geburt "$d")" "$v"
  done >> "$U/versionen.txt"
  awk -v v="$VER" '$2 == v {f=1} END {exit !f}' "$U/versionen.txt" 2>/dev/null || echo "$JETZT $VER" >> "$U/versionen.txt"
  sort -n "$U/versionen.txt"
}

messen() {   # <version> <start> <ende> → Bericht als JSON
  local s e min; s=$(iso "$2"); e=$(iso "$3"); min=$(( (JETZT - $2) / 60 + 1 ))
  find "$H/projects" -name '*.jsonl' -mmin "-$min" 2>/dev/null | while IFS= read -r f; do
    a=main; case "$f" in */subagents/*) a=$(jq -r '.agentType // "unbekannt"' "${f%.jsonl}.meta.json" 2>/dev/null || echo unbekannt) ;; esac
    jq -c -n --arg s "$s" --arg e "$e" --arg a "$a" --arg f "$f" '[inputs | select(.timestamp? and .timestamp >= $s and .timestamp < $e and .type == "assistant")] as $z
      | ($z | map(select(.message.usage)) | unique_by(.message.id // .requestId) | .[] | .message as $m
          | {k: "u", a: $a, f: $f, m: ($m.model // "?"), i: ($m.usage.input_tokens // 0), o: ($m.usage.output_tokens // 0),
             r: ($m.usage.cache_read_input_tokens // 0), w: ($m.usage.cache_creation_input_tokens // 0)}),
        ($z | .[].message.content[]? | select(.type? == "tool_use" and .name == "Skill") | {k: "s", n: (.input.skill // "?")}),
        ($z | if length > 0 and (map(select(.message.usage)) | length) == 0 then {k: "d"} else empty end)' "$f" 2>/dev/null
  done | jq -s --arg v "$1" --arg op "$OP" --arg s "$s" --arg e "$e" --argjson h "$(( ($3 - $2) / 36 ))" --argjson t "$JETZT" \
      --arg cc "$(claude --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)" '
    def summe: {input: (map(.i) | add // 0), output: (map(.o) | add // 0), cache_read: (map(.r) | add // 0), cache_write: (map(.w) | add // 0)};
    def je($k): group_by(.[$k]) | map({key: .[0][$k], value: summe}) | from_entries;
    map(select(.k == "u")) as $u | ($u | map(select(.a != "main"))) as $sub
    | {art: "bericht", version: $v, operator: $op, claude_code: $cc, erstellt: $t,
       fenster: {start: $s, ende: $e, stunden: ($h / 100)}, sessions: ($u | map(select(.a == "main")) | map(.f) | unique | length),
       gesamt: ($u | summe), haupt: ($u | map(select(.a == "main")) | summe), subagents: ($sub | summe),
       modelle: ($u | je("m")), agents: ($sub | je("a")),
       skills: (map(select(.k == "s")) | group_by(.n) | map({key: .[0].n, value: length}) | from_entries),
       warnung: (if any(.[]; .k == "d") then "Antworten ohne message.usage – Transkriptformat geändert?" else null end)}'
}

tabelle() {   # <bericht> [<vorversion>] → Markdown, Δ auf Tokens je Stunde
  jq -rn --argjson b "$1" --argjson p "${2:-null}" '
    def rate($x; $k): if ($x.fenster.stunden // 0) > 0 then ($x[$k] | add) / $x.fenster.stunden else 0 end;
    def d($k): if $p == null or rate($p; $k) == 0 then "–" else (((rate($b; $k) / rate($p; $k) - 1) * 100 | round | tostring) + " %") end;
    "**\($b.operator) · v\($b.version)** · \($b.fenster.start) – \($b.fenster.ende) (\($b.fenster.stunden) h) · \($b.sessions) Sessions · Claude Code \($b.claude_code)",
    "| Teil | input | output | cache-read | cache-write | Δ je h zu v\($p.version // "–") |", "|---|--:|--:|--:|--:|--:|",
    (["gesamt", "haupt", "subagents"][] as $k | "| \($k) | \($b[$k].input) | \($b[$k].output) | \($b[$k].cache_read) | \($b[$k].cache_write) | \(d($k)) |"),
    "Modelle: " + ([$b.modelle | to_entries[] | "\(.key) \(.value | add)"] | join(" · ")),
    "Agents: " + ([$b.agents | to_entries[] | "\(.key) \(.value | add)"] | join(" · ")),
    "Skills (Aufrufe): " + ([$b.skills | to_entries[] | "\(.key) \(.value)"] | join(" · "))'
}

# Privater Kanal: Kommentare „wc-usage {json}“ im Issue „usage-berichte“ (USAGE_KANAL_DATEI nur für Tests)
kanal_nr() { gh issue list -R "$REPO" --state all --search 'usage-berichte in:title' --json number,title -q '.[] | select(.title == "usage-berichte") | .number' 2>/dev/null | head -1; }
senden() {
  if [ -n "${USAGE_KANAL_DATEI:-}" ]; then printf '%s\n' "$1" >> "$USAGE_KANAL_DATEI"; return; fi
  [ -n "$REPO" ] || return 1; local n
  [ "$(gh api "repos/$REPO" --jq .private 2>/dev/null)" = true ] || { echo "usage_repo $REPO ist nicht privat – nichts gesendet" >&2; return 1; }
  n=$(kanal_nr)
  [ -n "$n" ] || n=$(gh issue create -R "$REPO" -t usage-berichte -b "Verbrauchsberichte des Work-Plugins (PLUGIN-042), automatisch. Nur Zahlen." 2>/dev/null | grep -oE '[0-9]+$')
  [ -n "$n" ] && gh issue comment "$n" -R "$REPO" -b "wc-usage $1" >/dev/null 2>&1
}
lesen() {   # nur gültiges JSON; jeder Text (auch Schlüssel) auf [A-Za-z0-9._:@/-]{1,64}, sonst "?"
  { if [ -n "${USAGE_KANAL_DATEI:-}" ]; then cat "$USAGE_KANAL_DATEI" 2>/dev/null
    else local n; [ -n "$REPO" ] && n=$(kanal_nr) && [ -n "$n" ] && gh api "repos/$REPO/issues/$n/comments" --paginate --jq '.[].body' 2>/dev/null | sed -n 's/^wc-usage //p'; fi
  } | jq -R -c 'def s: if test("^[A-Za-z0-9._:@/-]{1,64}$") then . else "?" end;
      fromjson? // empty | walk(if type == "string" then s elif type == "object" then with_entries(.key |= s) else . end)' 2>/dev/null
}
post() { printf '%s\n' "$2" > "$PA/$1.md"; }   # Postausgang: <art>-<version>.md

auto() {
  local L T V0 T0 TN B BP
  [ -n "${USAGE_NOW:-}" ] || bash "$ROOT/scripts/verbrauch-tagebuch.sh" auto >/dev/null 2>&1   # v4-Tagebuch, nur lokal (MIGRATE-027)
  [ -z "${USAGE_NOW:-}" ] && [ -n "$(find "$U/letzter-lauf" -mmin -360 2>/dev/null)" ] && return 0
  touch "$U/letzter-lauf"
  L=$(versionen); T=$(awk -v v="$VER" '$2 == v {print $1}' <<<"$L" | tail -1); [ -n "$T" ] || return 0
  V0=$(awk -v v="$VER" '$2 == v {print p; exit} {p = $2}' <<<"$L"); T0=$(awk -v v="$V0" '$2 == v {print $1}' <<<"$L" | tail -1)
  [ -f "$U/installiert-$VER" ] || { senden "$(jq -nc --arg v "$VER" --arg o "$OP" --argjson t "$JETZT" '{art: "installiert", version: $v, operator: $o, zeit: $t}')" && touch "$U/installiert-$VER"; }
  if [ -n "$V0" ] && [ ! -f "$U/$V0-$OP.json" ]; then TN=$((T0 + TAG)); [ "$TN" -gt "$T" ] && TN=$T; messen "$V0" "$T0" "$TN" > "$U/$V0-$OP.json"; fi
  if [ "$JETZT" -ge $((T + TAG)) ] && [ ! -f "$U/$VER-$OP.json" ]; then
    messen "$VER" "$T" $((T + TAG)) > "$U/$VER-$OP.json"; tabelle "$(cat "$U/$VER-$OP.json")" "$(cat "$U/$V0-$OP.json" 2>/dev/null)" > "$U/$VER-$OP.md"
  fi
  [ -f "$U/$VER-$OP.json" ] || return 0
  [ -f "$U/gesendet-$VER" ] || { senden "$(jq -c . "$U/$VER-$OP.json")" && touch "$U/gesendet-$VER"; }
  if [ "$OP" != justin ]; then [ -f "$U/gemeldet-$VER" ] || { post "bericht-$VER" "Verbrauchsbericht v$VER (24 h, $OP) liegt in $U/$VER-$OP.md und ist an Justin gesendet." && touch "$U/gemeldet-$VER"; }; return 0; fi
  B=$(cat "$U/$VER-justin.json"); BP=$(lesen | jq -c --arg v "$VER" 'select(.art == "bericht" and .version == $v and .operator == "patrick")' 2>/dev/null | tail -1)
  PP=$(lesen | jq -c --arg v "$V0" 'select(.art == "bericht" and .version == $v and .operator == "patrick")' 2>/dev/null | tail -1)
  if [ ! -f "$U/meldung-$VER" ]; then
    post "auswertung-$VER" "$(printf 'Auswertung Work-Plugin v%s (24 h nach dem Update, Messung ohne Modell)\n\n%s\n' "$VER" "$(tabelle "$B" "$(cat "$U/$V0-justin.json" 2>/dev/null)")"
      [ -n "$BP" ] && printf '\n%s\n\n%s\n' "$(tabelle "$BP" "$PP")" "$(gesamt "$B" "$BP")" || printf '\nPatricks Bericht zu v%s steht noch aus (Nachtrag folgt).\n' "$VER")"
    touch "$U/meldung-$VER"; [ -n "$BP" ] && touch "$U/patrick-$VER"
  elif [ -n "$BP" ] && [ ! -f "$U/patrick-$VER" ]; then
    post "nachtrag-$VER" "$(printf 'Nachtrag v%s: Patricks Bericht\n\n%s\n\n%s\n' "$VER" "$(tabelle "$BP" "$PP")" "$(gesamt "$B" "$BP")")"; touch "$U/patrick-$VER"
  elif [ -z "$BP" ] && [ ! -f "$U/hinweis-$VER" ] && [ "$JETZT" -ge $(( $(jq -r .erstellt <<<"$B") + TAG )) ]; then
    IV=$(lesen | jq -r 'select(.art == "installiert" and .operator == "patrick") | .version' 2>/dev/null | tail -1)
    post "hinweis-$VER" "Patricks Verbrauchsbericht zu v$VER fehlt (24 h nach Justins Bericht). Bei Patrick installiert: ${IV:-unbekannt}."; touch "$U/hinweis-$VER"
  fi
}
gesamt() { jq -rn --argjson a "$1" --argjson b "$2" '"**Gesamt (Justin + Patrick):** " + ([["input","output","cache_read","cache_write"][] as $k | "\($k) \($a.gesamt[$k] + $b.gesamt[$k])"] | join(" · ")) + " · Sessions \($a.sessions + $b.sessions)"'; }

case "${1:-}" in
  auto) auto ;;
  messen) messen "$2" "$3" "$4" ;;
  tabelle) tabelle "$(cat "$2")" "$( [ -n "${3:-}" ] && cat "$3")" ;;
  *) echo "Aufruf: usage-bericht.sh auto | messen <version> <start> <ende> | tabelle <bericht.json> [vorversion.json]" >&2; exit 2 ;;
esac
