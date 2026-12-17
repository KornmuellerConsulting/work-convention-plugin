#!/usr/bin/env bash
# herzschlag.sh --id <session-id> --name <name> --stand <text> [--wartet <text>] — MIGRATE-032 (v4 P4).
# Eine Unter-Session schreibt ihren Stand in eine Herzschlag-Datei; die HQ liest sie mit hq-stand.sh, statt in jedem Turn
# list_sessions aufzurufen. Ablage: ${HERZSCHLAG_DIR:-$HOME/.claude/work-convention/herzschlag}/<Repo-Schlüssel>/<id>.json
# (Repo-Schlüssel = Prüfsumme des gemeinsamen git-Ordners: HQ und Unter-Sessions desselben Repos teilen ihn, auch über Worktrees).
# Die ID darf nur [A-Za-z0-9_-] enthalten (nie ../). Text wird auf eine Zeile gekürzt; geschrieben wird atomar (mv).
set -uo pipefail
ID=""; NAME=""; STAND=""; WARTET=""
while [ $# -gt 0 ]; do
  case "$1" in
    --id) ID="${2-}"; shift 2 || break ;;
    --name) NAME="${2-}"; shift 2 || break ;;
    --stand) STAND="${2-}"; shift 2 || break ;;
    --wartet) WARTET="${2-}"; shift 2 || break ;;
    *) echo "Aufruf: herzschlag.sh --id <session-id> --name <name> --stand <text> [--wartet <text>]" >&2; exit 2 ;;
  esac
done
fehler() { echo "herzschlag.sh: $*" >&2; exit "${2:-1}"; }
case "$ID" in ''|*[!A-Za-z0-9_-]*) fehler "ungültige --id (nur A-Za-z0-9_-)" 2 ;; esac
[ -n "$NAME" ] && [ -n "$STAND" ] || fehler "--name und --stand fehlen" 2
command -v jq >/dev/null 2>&1 || fehler "jq fehlt"
GC=$(git rev-parse --git-common-dir 2>/dev/null) && GC=$(cd "$GC" 2>/dev/null && pwd -P) || fehler "kein git-Repo"
KEY=$(printf '%s' "$GC" | cksum | cut -d' ' -f1)
BASIS="${HERZSCHLAG_DIR:-$HOME/.claude/work-convention/herzschlag}"
D="$BASIS/$KEY"
[ ! -L "$BASIS" ] && [ ! -L "$D" ] || fehler "Ablage ist ein Symlink"
mkdir -p "$D" || fehler "Ablage nicht anlegbar"
Z="$D/$ID.json"
[ ! -L "$Z" ] || fehler "Zieldatei ist ein Symlink"
TMPF=$(mktemp "$D/.$ID.XXXXXX") || fehler "keine Temp-Datei"
trap 'rm -f "$TMPF"' EXIT
jq -n --arg id "$ID" --arg name "$NAME" --arg stand "$STAND" --arg wartet "$WARTET" --argjson zeit "$(date +%s)" \
  'def zeile($n): gsub("[[:cntrl:]]"; " ") | .[0:$n];
   {id: $id, name: ($name | zeile(60)), stand: ($stand | zeile(200)), wartet: ($wartet | zeile(200)), zeit: $zeit}' > "$TMPF" || fehler "jq scheiterte"
mv -f "$TMPF" "$Z" || fehler "Schreiben scheiterte"
exit 0
