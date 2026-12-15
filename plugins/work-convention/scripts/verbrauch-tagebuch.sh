#!/usr/bin/env bash
# verbrauch-tagebuch.sh auto | tag <JJJJ-MM-TT> | p90 <ISO-Zeit> — tägliches Verbrauchstagebuch (MIGRATE-027, v4 P0)
# Je UTC-Tag eine JSON-Zeile in $D/tagebuch.jsonl: API-Äquivalent je Rolle, Modell und Bestandteil, Kontext-Median/P90,
# Startlast, Cache-TTL und alle get_usage-Ablesungen des Tages (Wochenlimit in %, aus den Transkripten).
# Misst ohne Modell und sendet nichts: liest nur lokale Transkripte (verbrauch.py). Ablage 0700, nie committen.
# auto (aus usage-bericht.sh auto, also async beim Sessionstart): höchstens alle 20 h, trägt die fehlenden abgeschlossenen
# Tage der letzten 7 nach, nie den laufenden Tag. Ohne python3 still nichts. python3 immer mit -I: kein Modul aus dem
# Arbeitsordner (fremdes Repo) und keine PYTHON*-Variablen (PLUGIN-044).
set -uo pipefail
D="${VERBRAUCH_DATEN:-${CLAUDE_PLUGIN_DATA:-$HOME/.claude/work-convention}}/verbrauch"
mkdir -p "$D" && chmod 700 "$D"
PY="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/verbrauch.py"
command -v python3 >/dev/null 2>&1 || exit 0
B="$D/tagebuch.jsonl"

sperre() {   # mkdir ist atomar: höchstens ein Lauf zugleich; eine Sperre älter als 60 min gilt als verwaist
  find "$D/.sperre" -maxdepth 0 -mmin +60 -exec rmdir {} + 2>/dev/null
  mkdir "$D/.sperre" 2>/dev/null || return 1
  W=$(mktemp -d "$D/.lauf.XXXXXX") || { rmdir "$D/.sperre"; return 1; }
  trap 'rm -rf "$W"; rmdir "$D/.sperre" 2>/dev/null' EXIT
}

tag() {   # <JJJJ-MM-TT> → Zeile schreiben bzw. ersetzen
  local d=$1 bericht plan
  [[ $d =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || { echo "Datum JJJJ-MM-TT erwartet: $d" >&2; return 2; }
  bericht=$(python3 -I "$PY" bericht --von "$d" --bis "$d" --json) || return 1
  plan=$({ cat "$W/plan" 2>/dev/null || python3 -I "$PY" plan --json; } | jq -c --arg d "$d" '[.[] | select(.ts[0:10] == $d)]') || return 1
  jq -c --arg d "$d" --argjson p "$plan" '{tag: $d} + . + {plan: $p}' <<<"$bericht" > "$W/zeile" || return 1
  { jq -c --arg d "$d" 'select(.tag != $d)' "$B" 2>/dev/null; cat "$W/zeile"; } | jq -sc 'sort_by(.tag)[]' > "$W/neu" \
    && mv "$W/neu" "$B"
}

auto() {
  sperre || return 0
  [ -z "${VERBRAUCH_HEUTE:-}" ] && [ -n "$(find "$D/letzter-lauf" -mmin -1200 2>/dev/null)" ] && return 0
  touch "$D/letzter-lauf"
  local d
  python3 -I "$PY" plan --json > "$W/plan" || rm -f "$W/plan"
  for d in $(python3 -I -c 'import datetime, os
h = datetime.date.fromisoformat(os.environ.get("VERBRAUCH_HEUTE") or datetime.datetime.now(datetime.timezone.utc).date().isoformat())
print(" ".join(str(h - datetime.timedelta(days=i)) for i in range(7, 0, -1)))'); do
    jq -e --arg d "$d" 'select(.tag == $d)' "$B" >/dev/null 2>&1 || tag "$d"
  done
}

case "${1:-}" in
  auto) auto ;;
  tag) sperre || { echo "Tagebuch: ein anderer Lauf ist aktiv (.sperre)" >&2; exit 1; }; tag "${2:-}" ;;
  p90) python3 -I "$PY" p90 --ab "${2:?ISO-Zeit, z. B. 2026-12-14T23:04:00Z}" ;;
  *) echo "Aufruf: verbrauch-tagebuch.sh auto | tag <JJJJ-MM-TT> | p90 <ISO-Zeit>" >&2; exit 2 ;;
esac
