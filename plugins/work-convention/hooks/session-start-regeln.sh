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
# Bewusst kurz (< 2000 Zeichen): jede Zeile kostet in jeder Session Tokens.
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

# Plugin-Einstellung zuerst (wer an diesem Rechner sitzt), App-.env als Rückfall.
OP="${CLAUDE_PLUGIN_OPTION_OPERATOR:-}"
[ -n "$OP" ] || OP="$(_env CURRENT_OPERATOR)"
case "$(printf '%s' "$OP" | tr '[:upper:]' '[:lower:]')" in
  justin)  MENSCH="Justin";  PARTNER="Patrick" ;;
  patrick) MENSCH="Patrick"; PARTNER="Justin" ;;
  *)       MENSCH="dein Mensch"; PARTNER="der andere Co-Founder" ;;
esac

cat <<REGELN
## Arbeitsregeln (work-convention, gelten für Justin und Patrick)
<Mensch> = ${MENSCH} (Operator dieser Session) · <Partner> = ${PARTNER}
- Sprache: Deutsch in jeder Nachricht, Frage und Zusammenfassung. Code, Befehle, Dateinamen bleiben wie im Projekt.
- Ablauf: planen → bauen → testen → abnehmen → mergen. Akzeptanzkriterien (2–6 prüfbare Punkte, auch was nicht dazugehört) schreibst du selbst ins Ticket bzw. den PR und zeigst sie – nicht vorher fragen.
- Getestet heißt: Unit-Tests grün, neue Funktion einmal Ende-zu-Ende mit echten Daten (bei Außenwirkung als Trockenlauf), Beleg festgehalten. Vor dem Merge ehrlich auflisten: getestet / nicht getestet.
- Merge-Tor: gemergt wird nur nach bestandener /abnahme für genau den aktuellen Commit. Ausdrückliche Freigabe von ${MENSCH} zusätzlich nur bei Außenwirkung (Bewerbungen, Mails, Posts, Zahlungen, Produktions-Deploys/-Migrationen) oder rotem Security-Befund. In HQ-Projekten nimmt die HQ ab und mergt.
- Außenwirkung startet nach dem Merge klein (z. B. 1–2 pro Tag) und wird gemeinsam geprüft, bevor es hochgefahren wird.
- Ein Sprachrohr: Pro Projekt spricht nur die HQ bzw. Mutter-Session mit ${MENSCH}. Unter-Sessions schicken Fragen, Blocker und Ergebnisse per send_message an die Session, die sie gestartet hat, und warten nie selbst auf ${MENSCH}. Jeder Brief nennt diese Regel und die ID der Mutter-Session.
- Jetzt statt später: nichts verschieben, was jetzt sicher geht; wartet ein Schritt auf eine Bedingung, führe sie aktiv herbei. Geht es nicht sofort: in einem Satz, was fehlt und was ${MENSCH} tun kann. Fristen in Stunden denken.
REGELN
exit 0
