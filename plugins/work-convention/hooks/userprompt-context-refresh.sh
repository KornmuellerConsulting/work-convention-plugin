#!/usr/bin/env bash
# =============================================================================
# userprompt-context-refresh.sh — UserPromptSubmit
# Injiziert Hard-Trigger-Hint, Reviewer-Findings, Status-Snippets.
# v2.8: Erkennt ein Plugin-Update in einer laufenden Session (über starter.sh läuft
#       dieser Hook schon aus der neuen Version) und gibt einmal die neuen Regeln
#       samt Hinweis auf die neuen Skill-Pfade aus – ohne /reload-plugins.
# =============================================================================
set -uo pipefail

INPUT="$(cat 2>/dev/null || true)"
SID="$(printf '%s' "$INPUT" | jq -r '.session_id // empty' 2>/dev/null || true)"
WURZEL="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
VER="$(jq -r '.version // empty' "$WURZEL/.claude-plugin/plugin.json" 2>/dev/null || true)"
case "$SID" in ""|*[!A-Za-z0-9_-]*) SID="" ;; esac
grep -qE '^[0-9]+(\.[0-9]+){1,3}$' <<<"$VER" || VER=""
if [ -n "$SID" ] && [ -n "$VER" ]; then
  F="${HOME}/.claude/work-convention/sitzungen/$SID"
  ALT="$(head -c 32 "$F" 2>/dev/null | tr -d '[:space:]' || true)"
  grep -qE '^[0-9]+(\.[0-9]+){1,3}$' <<<"$ALT" || ALT=""
  if [ -z "$ALT" ]; then
    mkdir -p "$(dirname "$F")" 2>/dev/null && printf '%s\n' "$VER" > "$F" 2>/dev/null
  elif [ "$ALT" != "$VER" ]; then
    REGELN="$(printf '%s' "$INPUT" | bash "$WURZEL/hooks/session-start-regeln.sh" 2>/dev/null || true)"
    if [ -n "$REGELN" ]; then
      echo "🔄 Work-Plugin in dieser Session von $ALT auf $VER aktualisiert. Wachen und Hooks laufen schon in $VER. Ab jetzt gelten diese Regeln statt der vom Sessionstart:"
      printf '%s\n' "$REGELN"
    else
      echo "🔄 Work-Plugin in dieser Session von $ALT auf $VER aktualisiert. Wachen und Hooks laufen schon in $VER."
    fi
    echo "Work-Skills und -Agents: Anleitung aus $WURZEL/skills/<name>/SKILL.md bzw. $WURZEL/agents/<name>.md lesen, nicht die beim Sessionstart geladene Fassung."
    printf '%s\n' "$VER" > "$F" 2>/dev/null || true
  fi
fi

STATE_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}/.claude/state"

# v2.8.1: Claude Code löscht alte Versionsordner 14 Tage nach .orphaned_at. Läuft diese
# Session noch auf so einem Pfad, fallen danach ihre Hooks (auch die Wachen) still
# aus. Ab Tag 10 einmal täglich ein Hinweis zum Neustart.
START="${WORK_CONVENTION_START_ROOT:-}"
if [ -n "$SID" ] && [ -n "$START" ] && [ -f "$START/.orphaned_at" ]; then
  MS="$(head -c 20 "$START/.orphaned_at" 2>/dev/null | tr -cd '0-9')"
  if [ -n "$MS" ]; then
    TAGE=$(( ( $(date +%s) - 10#$MS / 1000 ) / 86400 ))
    H="${HOME}/.claude/work-convention/sitzungen/$SID.hinweis"
    if [ "$TAGE" -ge 10 ] && [ "$(cat "$H" 2>/dev/null)" != "$(date +%F)" ]; then
      echo "⚠️ Diese Session läuft auf dem Plugin-Pfad von $(basename "$START"), den Claude Code in $(( 14 - TAGE > 0 ? 14 - TAGE : 0 )) Tag(en) löscht – danach fallen ihre Hooks und Wachen still aus. Bitte die Session neu starten bzw. die Claude-App neu öffnen."
      date +%F > "$H" 2>/dev/null || true
    fi
  fi
fi

if [ -f "$STATE_DIR/escalation-3fail.flag" ]; then
  echo ""
  echo "🚨 [Reminder] Hard-Trigger aktiv — Solver-Subagent erforderlich."
fi

if [ -f "$STATE_DIR/reviewer-finding.md" ]; then
  echo ""
  echo "📋 [Reviewer-Finding offen — siehe state/reviewer-finding.md]"
fi
exit 0
