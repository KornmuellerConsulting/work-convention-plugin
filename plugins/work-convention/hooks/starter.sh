#!/usr/bin/env bash
# =============================================================================
# starter.sh <hook-skript.sh> — startet ein Hook-Skript der INSTALLIERTEN Version (v2.8)
#
# Claude Code merkt sich beim Sessionstart den Plugin-Pfad (${CLAUDE_PLUGIN_ROOT}
# = Cache-Ordner der damaligen Version). Nach einem Plugin-Update laufen die Hooks
# einer offenen Session sonst weiter aus dem alten Ordner, bis jemand
# /reload-plugins tippt. Der Starter liest die gerade installierte Version aus
# ~/.claude/plugins/installed_plugins.json und führt deren Skript aus. Damit
# gelten neue Wachen und Regeln sofort in allen laufenden Sessions.
#
# Sicherheitsrahmen:
# - Nur, wenn dieser Starter selbst aus dem Plugin-Cache läuft (installierte
#   Kopie). Aus einem Checkout (--plugin-dir, Tests) läuft immer das eigene Skript.
# - Ziel nur unterhalb des Cache-Ordners von work-convention@kornmueller-empire.
# - Skriptname nur aus [A-Za-z0-9_.-], sonst nichts ausführen.
# - Fehlt etwas (jq, Datei, Skript in der neuen Version): eigenes Skript.
# Neue Hook-Ereignisse (neue Einträge in hooks.json) greifen erst nach einem
# Neustart bzw. /reload-plugins – bestehende Ereignisse sofort.
# =============================================================================
NAME="${1:-}"
case "$NAME" in ""|*[!A-Za-z0-9_.-]*|.*) exit 0 ;; esac
shift
EIGEN="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CACHE="${HOME}/.claude/plugins/cache/kornmueller-empire/work-convention"
ZIEL="$EIGEN"
case "$EIGEN/" in
  "$CACHE/"*)
    IP="${HOME}/.claude/plugins/installed_plugins.json"
    if command -v jq >/dev/null 2>&1 && [ -f "$IP" ]; then
      P="$(jq -r '[.plugins["work-convention@kornmueller-empire"][]? | select(.scope == "user")][0].installPath
                  // .plugins["work-convention@kornmueller-empire"][0].installPath // empty' "$IP" 2>/dev/null)"
      case "$P" in
        "$CACHE/"*) case "$P" in *..*) ;; *) [ -f "$P/hooks/$NAME" ] && ZIEL="$P" ;; esac ;;
      esac
    fi
    ;;
esac
[ -f "$ZIEL/hooks/$NAME" ] || exit 0
export CLAUDE_PLUGIN_ROOT="$ZIEL"
exec bash "$ZIEL/hooks/$NAME" "$@"
