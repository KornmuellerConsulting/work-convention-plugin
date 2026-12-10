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
# Sicherheitsrahmen (Security-Review PR #23):
# - Nur, wenn dieser Starter selbst aus dem Plugin-Cache läuft (installierte
#   Kopie). Aus einem Checkout (--plugin-dir, Tests) läuft immer das eigene Skript.
# - Nur der Eintrag mit scope "user" zählt (kein Projekt-Eintrag eines anderen Repos).
# - Ziel muss nach Auflösen von Symlinks (cd -P) im Cache-Ordner liegen, der
#   Ordnername eine Versionsnummer sein und die Version MINDESTENS so neu wie die
#   eigene: keine Rückstufung auf alte Wachen über eine geänderte installed_plugins.json.
# - Skriptname nur aus [A-Za-z0-9_.-].
# - Fehlt ein Wach-Skript (pre-bash-guards.sh, pre-edit-guards.sh), blockt der
#   Starter laut (exit 2) statt still durchzulassen.
# Neue Hook-Ereignisse (neue Einträge in hooks.json) greifen erst nach einem
# Neustart bzw. /reload-plugins – bestehende Ereignisse sofort.
# =============================================================================
NAME="${1:-}"
case "$NAME" in ""|*[!A-Za-z0-9_.-]*|.*) echo "work-convention starter: unsicherer Skriptname ignoriert" >&2; exit 0 ;; esac
shift
WACHE=0; case "$NAME" in pre-bash-guards.sh|pre-edit-guards.sh) WACHE=1 ;; esac

EIGEN="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CACHE_ROH="${HOME}/.claude/plugins/cache/kornmueller-empire/work-convention"
CACHE="$(cd -P "$CACHE_ROH" 2>/dev/null && pwd)"

# Versionsvergleich a >= b (nur Ziffern und Punkte)
ver_ge() { awk -v a="$1" -v b="$2" 'BEGIN{ na=split(a,x,"."); nb=split(b,y,"."); n=(na>nb)?na:nb
  for(i=1;i<=n;i++){ p=x[i]+0; q=y[i]+0; if(p>q){exit 0} if(p<q){exit 1} } exit 0 }'; }

ZIEL="$EIGEN"
GRUND=""          # v2.8.1: warum nicht umgeschaltet wurde (nur im Cache relevant)
INST_V="?"
if [ -n "$CACHE" ]; then
  case "$EIGEN/" in
    "$CACHE/"*)
      IP="${HOME}/.claude/plugins/installed_plugins.json"
      EIGEN_V="$(basename "$EIGEN")"
      if ! command -v jq >/dev/null 2>&1; then GRUND="jq fehlt"
      elif [ ! -f "$IP" ]; then GRUND="installed_plugins.json fehlt"
      elif ! jq -e . "$IP" >/dev/null 2>&1; then GRUND="installed_plugins.json unlesbar"
      else
        P="$(jq -r '[.plugins["work-convention@kornmueller-empire"][]? | select(.scope == "user")][0].installPath // empty' "$IP" 2>/dev/null)"
        if [ -z "$P" ]; then GRUND="kein user-Eintrag (Format geändert?)"
        elif [ ! -d "$P" ]; then GRUND="installPath fehlt"
        else
          P="$(cd -P "$P" 2>/dev/null && pwd)"
          V="$(basename "$P")"; INST_V="$V"
          if [ "$P" = "$EIGEN" ]; then :
          elif [ "$(dirname "$P")" != "$CACHE" ]; then GRUND="installPath außerhalb des Caches"
          elif ! [[ "$V" =~ ^[0-9]+(\.[0-9]+){1,3}$ ]] || ! [[ "$EIGEN_V" =~ ^[0-9]+(\.[0-9]+){1,3}$ ]]; then GRUND="kein Versionsordner"
          elif ! ver_ge "$V" "$EIGEN_V"; then GRUND="installiert ist älter (keine Rückstufung)"
          elif [ ! -f "$P/hooks/$NAME" ]; then GRUND="$NAME fehlt in $V"
          else ZIEL="$P"
          fi
        fi
      fi
      ;;
  esac
fi
# Stillen Rückfall protokollieren (eine Zeile je neuer Lage, Datei bleibt klein);
# der Healthcheck zeigt den letzten Eintrag an.
if [ -n "$GRUND" ]; then
  LOG="${HOME}/.claude/work-convention/starter.log"
  # Felder säubern: Ordnernamen könnten Zeilenumbrüche oder Fremdtext enthalten.
  ZEILE="eigen=$(basename "$EIGEN" | tr -cd 'A-Za-z0-9._-' | head -c 40) installiert=$(printf '%s' "$INST_V" | tr -cd 'A-Za-z0-9._?-' | head -c 40) grund=$GRUND"
  if [ "$(tail -n 1 "$LOG" 2>/dev/null | cut -d' ' -f2-)" != "$ZEILE" ]; then
    mkdir -p "$(dirname "$LOG")" 2>/dev/null \
      && printf '%s %s\n' "$(date -u +%FT%TZ)" "$ZEILE" >> "$LOG" 2>/dev/null \
      && tail -n 200 "$LOG" > "$LOG.neu" 2>/dev/null && mv "$LOG.neu" "$LOG" 2>/dev/null
  fi
fi
if [ ! -f "$ZIEL/hooks/$NAME" ]; then
  if [ "$WACHE" = 1 ]; then
    echo "🚫 BLOCKED: work-convention-Wache $NAME fehlt ($ZIEL). Plugin neu installieren: claude plugin update work-convention@kornmueller-empire" >&2
    exit 2
  fi
  echo "work-convention starter: $NAME fehlt in $ZIEL" >&2
  exit 0
fi
export CLAUDE_PLUGIN_ROOT="$ZIEL"
export WORK_CONVENTION_START_ROOT="$EIGEN"   # Pfad, den Claude Code für diese Session kennt
exec bash "$ZIEL/hooks/$NAME" "$@"
