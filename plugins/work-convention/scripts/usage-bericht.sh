#!/usr/bin/env bash
# usage-bericht.sh auto | messen <version> <start-epoch> <ende-epoch> — Verbrauch je Plugin-Version (PLUGIN-042)
# Misst ohne Modell: liest die Transkripte unter ~/.claude/projects (message.usage, je Antwort einmal).
# Fenster einer Version: 24 h ab ihrer Installation (Cache-Ordner), höchstens bis zur nächsten Version.
# auto (abgekoppelt aus session-start.sh): eigenen Bericht schreiben und privat senden (Issue „usage-berichte“
# in usage_repo); auf Justins Rechner Auswertung, Nachtrag (Patrick) oder Hinweis in den Postausgang legen.
# Zustellung: hooks/usage-meldung.sh (HQ Work-Plugin) bzw. session-start.sh. Nur Zahlen und Namen, nie committen.
set -uo pipefail
H="${USAGE_HOME:-$HOME/.claude}"; U="$H/work-convention/usage"; PA="$U/postausgang"; mkdir -p "$PA" "$U/zugestellt"
JETZT="${USAGE_NOW:-$(date +%s)}"; TAG=86400
ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
VER="${USAGE_VERSION:-$(jq -r .version "$ROOT/.claude-plugin/plugin.json" 2>/dev/null)}"
OP="${CLAUDE_PLUGIN_OPTION_OPERATOR:-$(jq -r '.pluginConfigs["work-convention@kornmueller-empire"].options.operator // "unbekannt"' "$H/settings.json" 2>/dev/null)}"
REPO="${CLAUDE_PLUGIN_OPTION_USAGE_REPO:-}"
iso() { date -u -r "$1" +%FT%TZ 2>/dev/null || date -u -d "@$1" +%FT%TZ; }
geburt() { local b; b=$(stat -f %B "$1" 2>/dev/null || stat -c %W "$1" 2>/dev/null); [ "${b:-0}" -gt 0 ] 2>/dev/null || b=$(stat -f %m "$1" 2>/dev/null || stat -c %Y "$1"); echo "$b"; }
versionen() {   # "<epoch> <version>" aufsteigend
  if [ -n "${USAGE_VERSIONEN:-}" ]; then printf '%s\n' "$USAGE_VERSIONEN"; return; fi
  for d in "$H/plugins/cache/kornmueller-empire/work-convention"/*/; do
    v=$(basename "$d"); [[ $v =~ ^[0-9]+(\.[0-9]+)+$ ]] && printf '%s %s\n' "$(geburt "$d")" "$v"
  done | sort -n
}

messen() {   # <version> <start> <ende> → Bericht als JSON
  local s e min; s=$(iso "$2"); e=$(iso "$3"); min=$(( (JETZT - $2) / 60 + 1 ))
  find "$H/projects" -name '*.jsonl' -mmin "-$min" 2>/dev/null | while IFS= read -r f; do
    a=main; case "$f" in */subagents/*) a=$(jq -r '.agentType // "unbekannt"' "${f%.jsonl}.meta.json" 2>/dev/null || echo unbekannt) ;; esac
    jq -c -n --arg s "$s" --arg e "$e" --arg a "$a" --arg f "$f" '[inputs | select(.timestamp? and .timestamp >= $s and .timestamp < $e and .type == "assistant")] as $z
      | ($z | map(select(.message.usage)) | unique_by(.message.id // .requestId) | .[] | .message as $m
          | {k: "u", a: $a, f: $f, m: ($m.model // "?"), i: ($m.usage.input_tokens // 0), o: ($m.usage.output_tokens // 0),
             r: ($m.usage.cache_read_input_tokens // 0), w: ($m.usage.cache_creation_input_tokens // 0)}),
        ($z | .[].message.content[]? | select(.type? == "tool_use" and .name == "Skill") | {k: "s", n: (.input.skill // "?")})' "$f" 2>/dev/null
  done | jq -s --arg v "$1" --arg op "$OP" --arg s "$s" --arg e "$e" --argjson h "$(( ($3 - $2) / 36 ))" --argjson t "$JETZT" \
      --arg cc "$(claude --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)" '
    def summe: {input: (map(.i) | add // 0), output: (map(.o) | add // 0), cache_read: (map(.r) | add // 0), cache_write: (map(.w) | add // 0)};
    def je($k): group_by(.[$k]) | map({key: .[0][$k], value: summe}) | from_entries;
    map(select(.k == "u")) as $u | ($u | map(select(.a != "main"))) as $sub
    | {art: "bericht", version: $v, operator: $op, claude_code: $cc, erstellt: $t,
       fenster: {start: $s, ende: $e, stunden: ($h / 100)}, sessions: ($u | map(select(.a == "main")) | map(.f) | unique | length),
       gesamt: ($u | summe), haupt: ($u | map(select(.a == "main")) | summe), subagents: ($sub | summe),
       modelle: ($u | je("m")), agents: ($sub | je("a")),
       skills: (map(select(.k == "s")) | group_by(.n) | map({key: .[0].n, value: length}) | from_entries)}'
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
  [ -n "$REPO" ] || return 1; local n; n=$(kanal_nr)
  [ -n "$n" ] || n=$(gh issue create -R "$REPO" -t usage-berichte -b "Verbrauchsberichte des Work-Plugins (PLUGIN-042), automatisch. Nur Zahlen." 2>/dev/null | grep -oE '[0-9]+$')
  [ -n "$n" ] && gh issue comment "$n" -R "$REPO" -b "wc-usage $1" >/dev/null 2>&1
}
lesen() {
  if [ -n "${USAGE_KANAL_DATEI:-}" ]; then cat "$USAGE_KANAL_DATEI" 2>/dev/null; return; fi
  local n; [ -n "$REPO" ] && n=$(kanal_nr) && [ -n "$n" ] && gh api "repos/$REPO/issues/$n/comments" --paginate --jq '.[].body' 2>/dev/null | sed -n 's/^wc-usage //p'
}
post() { printf '%s\n' "$2" > "$PA/$1.md"; }   # Postausgang: <art>-<version>.md

auto() {
  local L T V0 T0 TN B BP
  L=$(versionen); T=$(awk -v v="$VER" '$2 == v {print $1}' <<<"$L" | tail -1); [ -n "$T" ] || return 0
  V0=$(awk -v v="$VER" '$2 == v {print p; exit} {p = $2}' <<<"$L"); T0=$(awk -v v="$V0" '$2 == v {print $1}' <<<"$L" | tail -1)
  [ -f "$U/installiert-$VER" ] || { senden "$(jq -nc --arg v "$VER" --arg o "$OP" --argjson t "$JETZT" '{art: "installiert", version: $v, operator: $o, zeit: $t}')" && touch "$U/installiert-$VER"; }
  if [ -n "$V0" ] && [ ! -f "$U/$V0-$OP.json" ]; then TN=$((T0 + TAG)); [ "$TN" -gt "$T" ] && TN=$T; messen "$V0" "$T0" "$TN" > "$U/$V0-$OP.json"; fi
  if [ "$JETZT" -ge $((T + TAG)) ] && [ ! -f "$U/$VER-$OP.json" ]; then
    messen "$VER" "$T" $((T + TAG)) > "$U/$VER-$OP.json"; tabelle "$(cat "$U/$VER-$OP.json")" "$(cat "$U/$V0-$OP.json" 2>/dev/null)" > "$U/$VER-$OP.md"
  fi
  [ -f "$U/$VER-$OP.json" ] || return 0
  [ -f "$U/gesendet-$VER" ] || { senden "$(jq -c . "$U/$VER-$OP.json")" && touch "$U/gesendet-$VER"; }
  if [ "$OP" != justin ]; then [ -f "$U/gemeldet-$VER" ] || { post "bericht-$VER" "📊 Verbrauchsbericht v$VER (24 h, $OP) liegt in $U/$VER-$OP.md und ist an Justin gesendet." && touch "$U/gemeldet-$VER"; }; return 0; fi
  B=$(cat "$U/$VER-justin.json"); BP=$(lesen | jq -c --arg v "$VER" 'select(.art == "bericht" and .version == $v and .operator == "patrick")' 2>/dev/null | tail -1)
  PP=$(lesen | jq -c --arg v "$V0" 'select(.art == "bericht" and .version == $v and .operator == "patrick")' 2>/dev/null | tail -1)
  if [ ! -f "$U/meldung-$VER" ]; then
    post "auswertung-$VER" "$(printf '📊 Auswertung Work-Plugin v%s (24 h nach dem Update, Messung ohne Modell)\n\n%s\n' "$VER" "$(tabelle "$B" "$(cat "$U/$V0-justin.json" 2>/dev/null)")"
      [ -n "$BP" ] && printf '\n%s\n\n%s\n' "$(tabelle "$BP" "$PP")" "$(gesamt "$B" "$BP")" || printf '\nPatricks Bericht zu v%s steht noch aus (Nachtrag folgt).\n' "$VER")"
    touch "$U/meldung-$VER"; [ -n "$BP" ] && touch "$U/patrick-$VER"
  elif [ -n "$BP" ] && [ ! -f "$U/patrick-$VER" ]; then
    post "nachtrag-$VER" "$(printf '📊 Nachtrag v%s: Patricks Bericht\n\n%s\n\n%s\n' "$VER" "$(tabelle "$BP" "$PP")" "$(gesamt "$B" "$BP")")"; touch "$U/patrick-$VER"
  elif [ -z "$BP" ] && [ ! -f "$U/hinweis-$VER" ] && [ "$JETZT" -ge $(( $(jq -r .erstellt <<<"$B") + TAG )) ]; then
    IV=$(lesen | jq -r 'select(.art == "installiert" and .operator == "patrick") | .version' 2>/dev/null | tail -1)
    post "hinweis-$VER" "⚠️ Patricks Verbrauchsbericht zu v$VER fehlt (24 h nach Justins Bericht). Bei Patrick installiert: ${IV:-unbekannt}."; touch "$U/hinweis-$VER"
  fi
}
gesamt() { jq -rn --argjson a "$1" --argjson b "$2" '"**Gesamt (Justin + Patrick):** " + ([["input","output","cache_read","cache_write"][] as $k | "\($k) \($a.gesamt[$k] + $b.gesamt[$k])"] | join(" · ")) + " · Sessions \($a.sessions + $b.sessions)"'; }

case "${1:-}" in
  auto) auto ;;
  messen) messen "$2" "$3" "$4" ;;
  tabelle) tabelle "$(cat "$2")" "$( [ -n "${3:-}" ] && cat "$3")" ;;
  *) echo "Aufruf: usage-bericht.sh auto | messen <version> <start> <ende> | tabelle <bericht.json> [vorversion.json]" >&2; exit 2 ;;
esac
