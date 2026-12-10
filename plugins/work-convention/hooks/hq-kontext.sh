#!/usr/bin/env bash
# =============================================================================
# hq-kontext.sh — UserPromptSubmit (v2.3; seit v2.10 nur noch am Turn-ANFANG)
#
# Frische HQ statt vollem Kontext: Misst in einer HQ-Session den Kontext-
# Füllstand aus der usage der letzten Antwort im Transcript (Rückfall:
# Bytes seit der letzten Compaction / 4). Ab der Grenze (Plugin-Einstellung
# hq_wechsel_ab, Standard 350000 Tokens) oder bei der offenen Vormerkung
# "- [ ] HQ-Wechsel steht an" in HQ.md kommt am Turn-ANFANG ein Hinweis:
# erst das Anliegen dieses Turns erledigen, dann im SELBEN Turn den Wechsel
# ausführen (Skill work-convention:hq, "<projekt> wechsel").
#
# v2.10: Kein Stop-Block mehr. Die Fortsetzung durch einen Stop-Hook gilt für die
# App als automatisches Ereignis, dort lehnt sie start_session ab (Live-Test
# 10.12.2026). Am Turn-Anfang eines Turns, den der Mensch oder das Ende einer eigenen
# Unter-Session ausgelöst hat, läuft der Wechsel dagegen im zulässigen Turn.
# v2.10.1: Nur noch Turns des Menschen. Live-Test 10.12.2026: Ein <side-sessions-event>-Turn
# erlaubt start_session nur direkt nach einem Turn des Menschen; der Anstoß kam, die App
# lehnte trotzdem ab. Darum bleibt das Ende einer Unter-Session still und ungezählt.
#   - Auslöser aus der UPS-Eingabe: origin.kind (wenn vorhanden, "human" = Mensch),
#     sonst der Text von .prompt. Mensch | fremd; Unklares = fremd.
#   - Höchstens 3 Hinweise je HQ (Zähler .claude/state/hq-wechsel-versuche), danach
#     oder bei "(wartet auf …)" in der Vormerkung nur noch bei Nachrichten des Menschen.
#   - Fremd ausgelöste Turns: still, ohne Zählen.
#
# Einstellbar: Plugin-Einstellung hq_wechsel_ab (Tokens, Standard 350000).
#   Rückfall per Umgebung: WORK_CONVENTION_HQ_SCHWELLE (Prozent von
#   WORK_CONVENTION_HQ_FENSTER, Standard 1000000) – nur wenn hq_wechsel_ab fehlt.
# Lean Core: außerhalb von HQs und unter der Schwelle exakt null Ausgabe.
# =============================================================================
set -uo pipefail

INPUT="$(cat 2>/dev/null || true)"
# v2.10: alle Felder in EINEM jq-Aufruf, dazu der Auslöser des Turns. Trenner \037
# (kein Leerraum, sonst fielen leere Felder weg); Steuerzeichen in den Feldern entfernt.
#   mensch: origin.kind "human" oder Klartext (nach führenden <system-reminder>-Blöcken),
#   fremd:  alles andere – andere Sessions, Unter-Session-Enden (<side-sessions-event>),
#           Hintergrund-/CI-Meldungen, Start-Briefs, Stop-Hook-Fortsetzungen,
#           App-Meldungen (Fortsetzung nach Compaction, abgeschnittene Antwort, Neustart),
#           Leeres und Unbekanntes.
IFS=$'\037' read -r EVENT _CWD _TP ANLASS < <(printf '%s' "$INPUT" | jq -r '
  def s: if type=="string" then . else "" end;
  (.origin.kind? // "" | s) as $k
  | (.prompt // "" | s) as $p
  | (if $k == "human" then "mensch"
     elif $k != "" then "fremd"
     elif ($p | test("<cross-session-message|<task-notification|<ci-monitor-event|\\[SYSTEM NOTIFICATION|Background \\(from the session that started this one\\)|<side-sessions-event|you started \\(local_|This session is being continued from a previous conversation|Your response above was cut off"; "i")) then "fremd"
     else ($p | sub("^(\\s*<system-reminder>[\\s\\S]*?</system-reminder>)*\\s*"; "")) as $r
       | if ($r | length) == 0 then "fremd"
         elif ($r | test("^(<|\\[|Another Claude session|Stop hook feedback|The app was quit|Please continue|This session is being continued|Your response above was cut off)")) then "fremd"
         else "mensch" end
     end) as $a
  | [(.hook_event_name // "" | s), (.cwd // "" | s), (.transcript_path // "" | s), $a]
  | map(gsub("[[:cntrl:]]"; "")) | join("\u001f")' 2>/dev/null || true)
EVENT="${EVENT:-}"; _CWD="${_CWD:-}"; _TP="${_TP:-}"; ANLASS="${ANLASS:-fremd}"
# Nur UserPromptSubmit (ohne Event-Namen: wie UPS). Ein Stop aus einer älteren
# stop-completeness.sh, die diese Datei noch aufruft, bleibt still.
case "$EVENT" in ""|UserPromptSubmit) ;; *) exit 0 ;; esac
# Fremd ausgelöst: die App würde den Start ablehnen -> still, nichts zählen, nichts messen.
[ "$ANLASS" = "fremd" ] && exit 0

# HQ-Ordner bestimmen: Worktree-Wurzel mit echter HQ.md (kein Symlink). HQ ist sie,
# wenn HQ.md mit "# HQ " beginnt (v2.9, unabhängig vom Ordnernamen – eine über die
# App-Karte gestartete HQ landete z. B. in "gifted-gagarin-…") oder Name/Branch hq-* ist.
_hq_dir() {
  local d="${1%/}" t b k
  [ -n "$d" ] && [ -d "$d" ] || return 1
  t="$(git -C "$d" rev-parse --show-toplevel 2>/dev/null || true)"
  [ -n "$t" ] && [ -f "$t/HQ.md" ] && d="$t"
  [ -f "$d/HQ.md" ] && [ ! -L "$d/HQ.md" ] || return 1
  # Eine von git verfolgte HQ.md ist keine HQ (HQ.md wird nie committet).
  git -C "$d" ls-files --error-unmatch HQ.md >/dev/null 2>&1 && return 1
  k="$(head -n 1 "$d/HQ.md" 2>/dev/null | tr -d '\r')"
  case "$k" in "# HQ "*|"# HQ") printf '%s' "$d"; return 0 ;; esac
  b="$(git -C "$d" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  case "${d##*/}|$b" in hq-*|*"|hq-"*|*"|"*/hq-*) printf '%s' "$d" ;; *) return 1 ;; esac
}
# Ordner der HQ (v2.9.1). Reihenfolge:
# 1. CLAUDE_PROJECT_DIR, wenn dort eine HQ liegt.
# 2. Die Eingabe-cwd, aber nur, wenn das Transcript dieser Session im Projektordner genau
#    dieses Worktrees liegt (Claude legt es unter dem kodierten Startordner ab). In
#    App-Sessions mit eigenem Worktree zeigt CLAUDE_PROJECT_DIR auf den Haupt-Checkout,
#    gemessen am 10.12.2026. Eine fremde Session, die nur per cd im HQ-Worktree steht,
#    hat ihr Transcript woanders -> still.
# 3. Ohne CLAUDE_PROJECT_DIR: pwd, sonst die cwd.
_kodiert() { printf '%s' "$1" | sed 's/[^A-Za-z0-9]/-/g'; }
PROJECT_DIR=""
if [ -n "${CLAUDE_PROJECT_DIR:-}" ]; then
  PROJECT_DIR="$(_hq_dir "$CLAUDE_PROJECT_DIR")" || PROJECT_DIR=""
fi
if [ -z "$PROJECT_DIR" ] && [ -n "$_CWD" ] && [ -n "$_TP" ]; then
  _K="$(_hq_dir "$_CWD")" || _K=""
  _TPD="${_TP%/*}"; _TPD="${_TPD##*/}"
  if [ -n "$_K" ] && [ "$_TPD" = "$(_kodiert "$_K")" ]; then
    PROJECT_DIR="$_K"
  fi
fi
if [ -z "$PROJECT_DIR" ] && [ -z "${CLAUDE_PROJECT_DIR:-}" ]; then
  PROJECT_DIR="$(_hq_dir "$(pwd)")" || PROJECT_DIR="$(_hq_dir "$_CWD")" || PROJECT_DIR=""
fi
[ -n "$PROJECT_DIR" ] || exit 0

# v2.9: Pfad der Anleitung aus DIESER (über starter.sh neuesten) Version – laufende
# HQs haben den HQ-Skill sonst in der Fassung ihres Sessionstarts.
ANLEITUNG="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)/skills/hq/SKILL.md"
ANL="Danach der aktuellen Anleitung ${ANLEITUNG} (Abschnitt „Wechsel“) folgen, nicht einer älteren Fassung."
TUN="Erledige zuerst das Anliegen dieses Turns, dann im SELBEN Turn den HQ-Wechsel ausführen: das Skill-Werkzeug aufrufen (Skill work-convention:hq, Argument \"<projekt> wechsel\"), ohne Rückfrage, ohne Meldung an den Menschen und ohne Turn-Ende dazwischen."
TRANSCRIPT="$_TP"

# Vorgemerkter Wechsel. Zählt nur als offene Aufgabenzeile, nicht als
# erledigt (- [x]), durchgestrichen, Fließtext oder HTML-Kommentar.
VORMERK='^[[:space:]]*- \[ \] HQ-Wechsel steht an'
STATE_DIR="$PROJECT_DIR/.claude/state"
VERSUCHE="$STATE_DIR/hq-wechsel-versuche"
_VK="$(printf '%s' "$PROJECT_DIR" | LC_ALL=C tr -c 'A-Za-z0-9' '_' | tail -c 80)"
VERSUCHE_TMP="${TMPDIR:-/tmp}/hq-wechsel-versuche-${_VK}"

GRUND=""
if grep -qE "$VORMERK" "$PROJECT_DIR/HQ.md" 2>/dev/null; then
  GRUND="vorgemerkt"
else
  # Grenze erreicht? Echter Kontext = usage der letzten Antwort (input + cache_read +
  # cache_creation + output). Bytes/4 seit der letzten Compaction nur als Rückfall.
  # v2.3.1: Eine Compaction-Grenze nach der letzten usage macht sie ungültig.
  if [ -n "$TRANSCRIPT" ] && [ -f "$TRANSCRIPT" ] && [ ! -L "$TRANSCRIPT" ]; then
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
    # Grenze: hq_wechsel_ab (Tokens, Standard 350000; außerhalb 50000..1000000 gilt 350000);
    # Rückfall: WORK_CONVENTION_HQ_SCHWELLE (Prozent von FENSTER), sonst 350000.
    AB="${CLAUDE_PLUGIN_OPTION_HQ_WECHSEL_AB:-}"
    AB="${AB%%.*}"
    case "$AB" in ''|*[!0-9]*) AB="" ;; esac
    [ -n "$AB" ] && { [ "${#AB}" -le 9 ] || AB=""; }
    if [ -n "$AB" ]; then
      GRENZE=$((10#$AB))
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
    if [ "$TOKENS" -ge "$GRENZE" ]; then
      GRUND="grenze"; PROZENT=$((TOKENS * 100 / FENSTER))
    fi
  fi
fi
# Nichts fällig: Zähler zurücksetzen (neuer Anlauf beim nächsten Mal), still.
if [ -z "$GRUND" ]; then
  rm -f "$VERSUCHE" "$VERSUCHE_TMP" 2>/dev/null || true
  exit 0
fi

N="$(cat "$VERSUCHE" 2>/dev/null || cat "$VERSUCHE_TMP" 2>/dev/null || true)"
case "$N" in ''|*[!0-9]*) N=0 ;; esac
[ "${#N}" -le 3 ] || N=999
N=$((10#$N))
# Nach 3 Hinweisen oder bei „(wartet auf …)“: nur noch bei Nachrichten des Menschen.
if [ "$N" -ge 3 ] || grep -qE "${VORMERK}.*wartet auf" "$PROJECT_DIR/HQ.md" 2>/dev/null; then
  [ "$ANLASS" = "mensch" ] || exit 0
  printf '%s\n' "🔄 HQ-Wechsel wartet auf eine Nachricht des Menschen: Ist DIESE Nachricht vom Menschen selbst getippt (keine Nachricht einer anderen Session, keine Benachrichtigung): ${TUN} ${ANL} Sonst diesen Hinweis ignorieren."
  exit 0
fi

N=$((N + 1))
if [ ! -L "$STATE_DIR" ] && [ ! -L "$VERSUCHE" ] && mkdir -p "$STATE_DIR" 2>/dev/null && printf '%s\n' "$N" > "$VERSUCHE" 2>/dev/null; then :
elif [ ! -L "$VERSUCHE_TMP" ]; then printf '%s\n' "$N" > "$VERSUCHE_TMP" 2>/dev/null || true; fi

if [ "$GRUND" = "vorgemerkt" ]; then
  KOPF="🔄 Vorgemerkter HQ-Wechsel (Anstoß ${N}/3):"
else
  KOPF="🔄 HQ-Kontext ca. ${PROZENT} % (${ART}), Zeit für eine frische HQ (Anstoß ${N}/3):"
fi
LETZT=""
[ "$N" -ge 3 ] && LETZT=" Letzter automatischer Anstoß: Lehnt die App den Start wieder ab, die Vormerkung zu \"- [ ] HQ-Wechsel steht an (wartet auf <Mensch>)\" ändern und dem Menschen genau eine Zeile schreiben: „HQ-Wechsel steht an, die App startet die neue HQ nur auf deine Nachricht.“"
printf '%s\n' "${KOPF} ${TUN} ${ANL}${LETZT}"
exit 0
