#!/usr/bin/env bash
# =============================================================================
# session-start-regeln.sh — SessionStart, alle Quellen (v2.4)
#
# Gibt die gemeinsamen Arbeitsregeln von Justin und Patrick in jede Session:
# beim Start, beim Fortsetzen und nach jeder Compaction. Damit braucht keiner
# die Regeln mehr in seiner privaten ~/.claude/CLAUDE.md, und beide arbeiten
# nach demselben Stand. Persönliches (Rechner, Ablage, HQ-Liste) bleibt dort.
#
# Name des Menschen kommt aus der Plugin-Einstellung "operator" (Rückfall:
# CURRENT_OPERATOR in der App-.env). Abschalten: Plugin-Einstellung
# regeln_laden = false oder WORK_CONVENTION_REGELN=off (Env bzw. App-.env).
# Bewusst knapp (v2.8: ~700 Zeichen, Grenze 1000): jede Zeile kostet in jeder Session.
# =============================================================================
set -uo pipefail

INPUT="$(cat 2>/dev/null || true)"
PROJECT_DIR="$(printf '%s' "$INPUT" | jq -r '.cwd // empty' 2>/dev/null || true)"
[ -n "$PROJECT_DIR" ] && [ -d "$PROJECT_DIR" ] || PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"

# .env nur gezielt lesen (nie sourcen)
_env() { [ -f "$PROJECT_DIR/.env" ] || return 0; sed -n "s/^\(export \)\{0,1\}$1=//p" "$PROJECT_DIR/.env" 2>/dev/null | tail -1 | tr -d '"'"'"'' | tr -d '[:space:]'; }

SCHALTER="${WORK_CONVENTION_REGELN:-$(_env WORK_CONVENTION_REGELN)}"
case "$(printf '%s' "$SCHALTER" | tr '[:upper:]' '[:lower:]')" in off|false|0|nein|no) exit 0 ;; esac
case "$(printf '%s' "${CLAUDE_PLUGIN_OPTION_REGELN_LADEN:-true}" | tr '[:upper:]' '[:lower:]')" in off|false|0|nein|no) exit 0 ;; esac

# v2.8: Version je Session unter ~/.claude/work-convention/sitzungen/<session_id>
merke_version() {
  local sid wurzel ver d
  sid="$(printf '%s' "$1" | jq -r '.session_id // empty' 2>/dev/null || true)"
  case "$sid" in ""|*[!A-Za-z0-9_-]*) return 0 ;; esac
  wurzel="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
  ver="$(jq -r '.version // empty' "$wurzel/.claude-plugin/plugin.json" 2>/dev/null || true)"
  [ -n "$ver" ] || return 0
  d="${HOME}/.claude/work-convention/sitzungen"
  mkdir -p "$d" 2>/dev/null && printf '%s\n' "$ver" > "$d/$sid" 2>/dev/null
  find "$d" -type f -mtime +30 -delete 2>/dev/null || true
}

# Plugin-Einstellung zuerst (wer an diesem Rechner sitzt), App-.env als Rückfall.
OP="${CLAUDE_PLUGIN_OPTION_OPERATOR:-}"
[ -n "$OP" ] || OP="$(_env CURRENT_OPERATOR)"
case "$(printf '%s' "$OP" | tr '[:upper:]' '[:lower:]')" in
  justin)  MENSCH="Justin";  PARTNER="Patrick"; KOPF="Mensch: Justin · Partner: Patrick" ;;
  patrick) MENSCH="Patrick"; PARTNER="Justin";  KOPF="Mensch: Patrick · Partner: Justin" ;;
  # Ohne Operator: Platzhalter wörtlich lassen (liest sich wie in den Skills).
  *)       MENSCH="<Mensch>"; PARTNER="<Partner>"; KOPF="Mensch: <Mensch> (Plugin-Einstellung operator fehlt) · Partner: <Partner>" ;;
esac

# v2.8: Nur Auslöser – Details stehen in den Skills (/fertig, /abnahme, /hq, /ticket,
# /gelernt) und werden erzwungen von den Wachen. Jede Zeile kostet in jeder Session.
cat <<REGELN
## Regeln (work-convention) · ${KOPF}
- Deutsch, immer: jede Nachricht, Statuszeile, sichtbares Denken – gerade nach englischen Ausgaben. Code, Befehle, Dateinamen bleiben wie im Projekt.
- Akzeptanzkriterien schreibst du selbst, ohne zu fragen. Fertig erst nach /fertig, gemergt erst nach /abnahme, gebündelt.
- Ein Ja von ${MENSCH} nur vorm Scharfschalten (Versand/Post, Geld/Trade, Limits, Prod-Daten), danach klein starten. Schaltet schon der Merge scharf: Ja vor dem Merge. Security rot: beheben, neu prüfen; nicht behebbar: Ja.
- Frag ${MENSCH} nur, was nur ${MENSCH} tun oder entscheiden kann – gebündelt. Unter-Sessions fragen nie ${MENSCH} und warten nie, sie melden alles ihrer Mutter-Session; jeder Brief nennt Regel und Mutter-ID.
- Jetzt statt später: Bedingungen selbst herbeiführen, Fristen in Stunden. Sonst: ein Satz, was fehlt und was ${MENSCH} tun kann.
- Korrigiert dich ${MENSCH} oder ${PARTNER} im Chat: sofort umstellen, /gelernt, Regeln für alle als PR ins Plugin.
REGELN

# v2.8: Version dieser Session merken – userprompt-context-refresh.sh erkennt
# daran ein Plugin-Update und reicht die neuen Regeln einmal nach.
merke_version "$INPUT"
exit 0
