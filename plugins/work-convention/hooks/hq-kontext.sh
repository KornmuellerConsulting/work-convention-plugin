#!/usr/bin/env bash
# =============================================================================
# hq-kontext.sh — UserPromptSubmit + Stop (v2.3, Stop seit v2.9 über stop-completeness.sh)
#
# Frische HQ statt vollem Kontext: Misst in einer HQ-Session den Kontext-
# Füllstand aus der usage der letzten Antwort im Transcript (Rückfall:
# Bytes seit der letzten Compaction / 4). Ab der Grenze (Plugin-Einstellung
# hq_wechsel_ab, Standard 350000 Tokens) kommt
# EINMAL je Session der Anstoß zum HQ-Wechsel (Skill work-convention:hq, "<projekt> wechsel").
#   - UserPromptSubmit: als Hinweis-Text (wie bisher).
#   - Stop (v2.9, über stop-completeness.sh): als {"decision":"block"} am Ende JEDES Turns, auch wenn eine
#     Unter-Session oder eine Benachrichtigung den Turn ausgelöst hat. So wechselt
#     die HQ von selbst, ohne auf eine Nachricht des Menschen zu warten.
#   - Vorgemerkter Wechsel ("- [ ] HQ-Wechsel steht an" in HQ.md, weil die App den Start
#     abgelehnt hat): am Turn-Ende erneut anstoßen, höchstens 3-mal (Zähler in
#     .claude/state/hq-wechsel-versuche), danach nur noch als Hinweis bei einer
#     Nachricht des Menschen (UserPromptSubmit).
#   - stop_hook_active=true (Fortsetzung durch diesen Hook): still, keine Schleife.
#
# Einstellbar: Plugin-Einstellung hq_wechsel_ab (Tokens, Standard 350000).
#   Rückfall per Umgebung: WORK_CONVENTION_HQ_SCHWELLE (Prozent von
#   WORK_CONVENTION_HQ_FENSTER, Standard 1000000) – nur wenn hq_wechsel_ab fehlt.
# Lean Core: außerhalb von HQs und unter der Schwelle exakt null Ausgabe.
# =============================================================================
set -uo pipefail

INPUT="$(cat 2>/dev/null || true)"
EVENT="$(printf '%s' "$INPUT" | jq -r '.hook_event_name // empty' 2>/dev/null || true)"
AKTIV="$(printf '%s' "$INPUT" | jq -r '.stop_hook_active // false' 2>/dev/null || true)"
[ "$EVENT" = "Stop" ] && [ "$AKTIV" = "true" ] && exit 0

# HQ-Ordner bestimmen: Worktree-Wurzel mit echter HQ.md (kein Symlink). HQ ist sie,
# wenn HQ.md mit "# HQ " beginnt (v2.9, unabhängig vom Ordnernamen – eine über die
# App-Karte gestartete HQ landete z. B. in "gifted-gagarin-…") oder Name/Branch hq-* ist.
_hq_dir() {
  local d="$1" t b k
  [ -n "$d" ] && [ -d "$d" ] || return 1
  t="$(git -C "$d" rev-parse --show-toplevel 2>/dev/null || true)"
  [ -n "$t" ] && [ -f "$t/HQ.md" ] && d="$t"
  [ -f "$d/HQ.md" ] && [ ! -L "$d/HQ.md" ] || return 1
  # Eine von git verfolgte HQ.md ist keine HQ (HQ.md wird nie committet).
  git -C "$d" ls-files --error-unmatch HQ.md >/dev/null 2>&1 && return 1
  k="$(head -n 1 "$d/HQ.md" 2>/dev/null | tr -d '\r')"
  case "$k" in "# HQ "*|"# HQ") printf '%s' "$d"; return 0 ;; esac
  b="$(git -C "$d" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  case "$(basename "$d")|$b" in hq-*|*"|hq-"*|*"|"*/hq-*) printf '%s' "$d" ;; *) return 1 ;; esac
}
# Ordner der HQ (v2.9.1). Reihenfolge:
# 1. CLAUDE_PROJECT_DIR, wenn dort eine HQ liegt.
# 2. Die Eingabe-cwd, aber nur, wenn das Transcript dieser Session im Projektordner genau
#    dieses Worktrees liegt (Claude legt es unter dem kodierten Startordner ab). In
#    App-Sessions mit eigenem Worktree zeigt CLAUDE_PROJECT_DIR auf den Haupt-Checkout,
#    gemessen am 10.12.2026; ohne diesen Weg griff der Anstoß in echten HQs nie. Eine fremde
#    Session, die nur per cd im HQ-Worktree steht, hat ihr Transcript woanders -> still.
# 3. Ohne CLAUDE_PROJECT_DIR: pwd; der Hinweis (UPS) darf dann auch die cwd nehmen.
_kodiert() { printf '%s' "$1" | sed 's/[^A-Za-z0-9]/-/g'; }
PROJECT_DIR=""
if [ -n "${CLAUDE_PROJECT_DIR:-}" ]; then
  PROJECT_DIR="$(_hq_dir "$CLAUDE_PROJECT_DIR")" || PROJECT_DIR=""
fi
if [ -z "$PROJECT_DIR" ]; then
  _CWD="$(printf '%s' "$INPUT" | jq -r '.cwd // empty' 2>/dev/null || true)"
  _TP="$(printf '%s' "$INPUT" | jq -r '.transcript_path // empty' 2>/dev/null || true)"
  _K="$(_hq_dir "$_CWD")" || _K=""
  if [ -n "$_K" ] && [ -n "$_TP" ] && [ "$(basename "$(dirname "$_TP")")" = "$(_kodiert "$_K")" ]; then
    PROJECT_DIR="$_K"
  fi
fi
if [ -z "$PROJECT_DIR" ] && [ -z "${CLAUDE_PROJECT_DIR:-}" ]; then
  PROJECT_DIR="$(_hq_dir "$(pwd)")" || PROJECT_DIR=""
  if [ -z "$PROJECT_DIR" ] && [ "$EVENT" != "Stop" ]; then
    PROJECT_DIR="$(_hq_dir "${_CWD:-}")" || PROJECT_DIR=""
  fi
fi
[ -n "$PROJECT_DIR" ] || exit 0

# v2.9: Pfad der Anleitung aus DIESER (über starter.sh neuesten) Version – laufende
# HQs haben den HQ-Skill sonst in der Fassung ihres Sessionstarts.
ANLEITUNG="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)/skills/hq/SKILL.md"
ANL="Lies zuerst die aktuelle Anleitung ${ANLEITUNG} (Abschnitt „Wechsel“) und folge ihr, nicht einer älteren Fassung."

# Ausgabe je Event: Stop -> JSON-Block (Claude macht im selben Turn weiter),
# sonst Klartext (UserPromptSubmit-Kontext).
melden() {
  if [ "$EVENT" = "Stop" ]; then
    jq -n --arg r "$1" '{decision:"block",reason:$r}'
  else
    printf '%s\n' "$1"
  fi
}

TRANSCRIPT="$(printf '%s' "$INPUT" | jq -r '.transcript_path // empty' 2>/dev/null || true)"

# v2.9: „Nächster sinnvoller Zeitpunkt“. Die App startet neue Sessions nur in Turns,
# die der Mensch oder das Ende einer eigenen Unter-Session ausgelöst hat (getestet:
# Hintergrund-Meldung abgelehnt, Unter-Session-Ende zugelassen; Session-Nachricht laut
# Fehlertext abgelehnt). Der Auslöser steht als letzte echte Nutzer-Nachricht im
# Transcript. Ergebnis: sinnvoll | fremd | unbekannt.
_anlass() {
  local r
  [ -n "${TRANSCRIPT:-}" ] && [ -f "$TRANSCRIPT" ] && [ ! -L "$TRANSCRIPT" ] || { printf 'fremd'; return; }
  # Nur Nutzer-Zeilen ohne Werkzeug-Ergebnisse, die letzten 50 – unabhängig von der Turn-Länge.
  # "sinnvoll" nur bei origin.kind "human" oder einem am Anfang verankerten Ende einer
  # eigenen Unter-Session (ohne origin). Alles andere, auch Unbekanntes, ist "fremd".
  r="$(grep -E '"type": ?"user"' "$TRANSCRIPT" 2>/dev/null | grep -vE '"type": ?"tool_result"' | tail -n 50 | jq -nrR '
    [inputs | fromjson?
     | select(.type=="user" and (.isCompactSummary|not) and ((.isMeta|not) or ((.origin.kind? // "") == "peer")))
     | {k: (.origin.kind? // ""),
        t: (.message.content | if type=="string" then . elif type=="array" then ([.[]? | select(.type=="text") | .text] | join(" ")) else "" end)}
     | select(.t | startswith("Stop hook feedback") | not)] | last // {k: "x", t: ""}
    | if .k == "human" then "sinnvoll"
      elif .k == "" and (.t | test("^<system-reminder>\\s*The session \"[^\\n]*\" you started \\(local_[^)]*\\) (finished a turn|was archived)")) and (.t | test("<side-sessions-event>")) then "sinnvoll"
      else "fremd" end' 2>/dev/null)" || true
  # Genau zwei Werte: alles außer "sinnvoll" (auch leer oder Fehler) ist "fremd".
  if [ "$r" = "sinnvoll" ]; then printf 'sinnvoll'; else printf 'fremd'; fi
}

# v2.9: Vorgemerkter Wechsel. Zählt nur als offene Aufgabenzeile, nicht als
# erledigt (- [x]), durchgestrichen, Fließtext oder HTML-Kommentar.
VORMERK='^[[:space:]]*- \[ \] HQ-Wechsel steht an'
STATE_DIR="$PROJECT_DIR/.claude/state"
VERSUCHE="$STATE_DIR/hq-wechsel-versuche"
_VK="$(printf '%s' "$PROJECT_DIR" | LC_ALL=C tr -c 'A-Za-z0-9' '_' | tail -c 80)"
VERSUCHE_TMP="${TMPDIR:-/tmp}/hq-wechsel-versuche-${_VK}"
if grep -qE "$VORMERK" "$PROJECT_DIR/HQ.md" 2>/dev/null; then
  N="$(cat "$VERSUCHE" 2>/dev/null || cat "$VERSUCHE_TMP" 2>/dev/null || true)"
  case "$N" in ''|*[!0-9]*) N=0 ;; esac
  [ "${#N}" -le 3 ] || N=999
  N=$((10#$N))
  # Nach 3 abgelehnten Versuchen (oder „wartet auf“ in der Zeile): nur noch bei
  # einer Nachricht des Menschen anstoßen, nie mehr am Turn-Ende.
  if [ "$N" -ge 3 ] || grep -qE "${VORMERK}.*wartet auf" "$PROJECT_DIR/HQ.md" 2>/dev/null; then
    [ "$EVENT" = "Stop" ] && exit 0
    melden "🔄 Vorgemerkter HQ-Wechsel wartet: Ist DIESE Nachricht vom Menschen selbst getippt (keine <cross-session-message>, keine Benachrichtigung), erledige zuerst ihr Anliegen und führe dann den Wechsel aus (Skill work-convention:hq mit \"<projekt> wechsel\"), ohne Rückfrage und ohne Meldung. ${ANL} Sonst diesen Hinweis ignorieren."
    exit 0
  fi
  [ "$EVENT" = "Stop" ] || exit 0
  # v2.9: In einem fremd ausgelösten Turn würde die App den Start ablehnen ->
  # still bleiben, nicht mitzählen; am nächsten Turn-Ende neu prüfen.
  [ "$(_anlass)" = "fremd" ] && exit 0
  N=$((N + 1))
  if [ ! -L "$STATE_DIR" ] && [ ! -L "$VERSUCHE" ] && mkdir -p "$STATE_DIR" 2>/dev/null && printf '%s\n' "$N" > "$VERSUCHE" 2>/dev/null; then :
  elif [ ! -L "$VERSUCHE_TMP" ]; then printf '%s\n' "$N" > "$VERSUCHE_TMP" 2>/dev/null || true; fi
  if [ "$N" -ge 3 ]; then
    melden "🔄 Vorgemerkter HQ-Wechsel, letzter automatischer Versuch (3/3): Rufe den Skill work-convention:hq mit \"<projekt> wechsel\" auf und führe den Abschnitt „Wechsel“ aus, ohne Rückfrage. ${ANL} Lehnt die App den Start wieder ab: die Zeile zu \"- [ ] HQ-Wechsel steht an (wartet auf <Mensch>)\" ändern und dem Menschen genau eine Zeile schreiben: „HQ-Wechsel steht an, die App startet die neue HQ nur auf deine Nachricht.“"
  else
    melden "🔄 Vorgemerkter HQ-Wechsel (Versuch ${N}/3): Rufe den Skill work-convention:hq mit \"<projekt> wechsel\" auf und führe den Abschnitt „Wechsel“ aus, ohne Rückfrage und ohne Meldung an den Menschen. ${ANL}"
  fi
  exit 0
fi
rm -f "$VERSUCHE" "$VERSUCHE_TMP" 2>/dev/null || true

SESSION="$(printf '%s' "$INPUT" | jq -r '.session_id // empty' 2>/dev/null || true)"
[ -n "$TRANSCRIPT" ] && [ -f "$TRANSCRIPT" ] || exit 0
# Ohne session_id: Transcript-Name als Kennung (je Session eindeutig).
[ -z "$SESSION" ] && SESSION="$(basename "$TRANSCRIPT" .jsonl)"
_ID="$(printf '%s' "$SESSION" | LC_ALL=C tr -cd 'A-Za-z0-9_-' | cut -c1-64)"
[ -z "$_ID" ] && _ID="$(basename "$TRANSCRIPT" .jsonl | LC_ALL=C tr -cd 'A-Za-z0-9_-' | cut -c1-64)"
KENNUNG="hq-kontext-${_ID:-ohne-id}"

STATE_DIR="$PROJECT_DIR/.claude/state"
MARKER="$STATE_DIR/$KENNUNG"
# Ersatz-Merker im Temp, falls .claude/state nicht beschreibbar ist – sonst
# käme der Hinweis bei jedem Prompt statt einmal.
MARKER_TMP="${TMPDIR:-/tmp}/$KENNUNG"
[ -f "$MARKER" ] || [ -f "$MARKER_TMP" ] && exit 0

# Echter Kontext = usage der letzten Antwort (input + cache_read + cache_creation
# + output). Die Abnahme hat gemessen: Bytes/4 liegt wegen Verwaltungs-Zeilen im
# Transcript 2-12x zu hoch. Bytes/4 seit der letzten Compaction nur als Rückfall.
# v2.3.1: Eine Compaction-Grenze nach der letzten usage macht sie ungültig (sonst
# zählte direkt nach /compact noch der alte, volle Stand) -> Rückfall-Rechnung.
TOKENS=$(tail -n 500 "$TRANSCRIPT" 2>/dev/null | jq -r 'if ((.type=="system" and .subtype=="compact_boundary") or .isCompactSummary==true) then "C"
  elif (.type=="assistant" and .message.usage != null) then (.message.usage
  | ((.input_tokens//0)+(.cache_read_input_tokens//0)+(.cache_creation_input_tokens//0)+(.output_tokens//0))) else empty end' 2>/dev/null | tail -1)
ART="gemessen"
case "$TOKENS" in ''|*[!0-9]*)
  ART="Schätzung"
  LETZTE=$(grep -nE '"compact_boundary"|"isCompactSummary":[[:space:]]*true' "$TRANSCRIPT" 2>/dev/null | tail -1 | cut -d: -f1)
  if [ -n "$LETZTE" ]; then
    BYTES=$(tail -n +"$LETZTE" "$TRANSCRIPT" | wc -c | tr -d ' ')
  else
    BYTES=$(wc -c < "$TRANSCRIPT" | tr -d ' ')
  fi
  TOKENS=$((BYTES / 4)) ;;
esac

FENSTER="${WORK_CONVENTION_HQ_FENSTER:-1000000}"
case "$FENSTER" in ''|*[!0-9]*) exit 0 ;; esac
[ "${#FENSTER}" -le 9 ] || exit 0
FENSTER=$((10#$FENSTER))
[ "$FENSTER" -gt 0 ] || exit 0
# Grenze: Plugin-Einstellung hq_wechsel_ab (Tokens, Standard 350000, v2.9; außerhalb 50000..1000000 gilt 350000);
# Rückfall: WORK_CONVENTION_HQ_SCHWELLE (Prozent von FENSTER), sonst 350000.
AB="${CLAUDE_PLUGIN_OPTION_HQ_WECHSEL_AB:-}"
AB="${AB%%.*}"
case "$AB" in ''|*[!0-9]*) AB="" ;; esac
[ -n "$AB" ] && { [ "${#AB}" -le 9 ] || AB=""; }
if [ -n "$AB" ]; then
  GRENZE=$((10#$AB))
  # Grenzen wie in plugin.json (min 50000, max 1000000); sonst Standard.
  { [ "$GRENZE" -lt 50000 ] || [ "$GRENZE" -gt 1000000 ]; } && GRENZE=350000
elif [ -n "${WORK_CONVENTION_HQ_SCHWELLE:-}" ]; then
  SCHWELLE="$WORK_CONVENTION_HQ_SCHWELLE"
  case "$SCHWELLE" in ''|*[!0-9]*) exit 0 ;; esac
  [ "${#SCHWELLE}" -le 3 ] || exit 0
  SCHWELLE=$((10#$SCHWELLE))
  [ "$SCHWELLE" -gt 0 ] || exit 0
  GRENZE=$((FENSTER * SCHWELLE / 100))
else
  GRENZE=350000
fi
[ "$TOKENS" -ge "$GRENZE" ] || exit 0
# v2.9: Am Turn-Ende nur anstoßen, wenn der Turn ein sinnvoller Zeitpunkt ist.
# Sonst still und OHNE Merker – das nächste Turn-Ende prüft erneut.
if [ "$EVENT" = "Stop" ] && [ "$(_anlass)" = "fremd" ]; then exit 0; fi

if [ ! -L "$STATE_DIR" ] && [ ! -L "$MARKER" ] && mkdir -p "$STATE_DIR" 2>/dev/null && : > "$MARKER" 2>/dev/null; then :
elif [ ! -L "$MARKER_TMP" ]; then : > "$MARKER_TMP" 2>/dev/null || true; fi
PROZENT=$((TOKENS * 100 / FENSTER))
melden "🔄 HQ-Kontext ca. ${PROZENT} % (${ART}). Zeit für eine frische HQ:
   1. HQ.md vollständig aktualisieren (Lage, offene Punkte, Unter-Sessions mit IDs, nächste Schritte).
   2. Skill work-convention:hq mit \"<projekt> wechsel\" aufrufen und den Abschnitt „Wechsel“ ausführen – ohne Rückfrage und ohne Meldung an den Menschen. ${ANL}"
exit 0
