#!/usr/bin/env bash
# gh-je-owner.sh — fein granulares Session-Token je Repo-Besitzer, für gh und git (MIGRATE-026, docs/MERGE_TOR.md).
#   als gh:   install -m 755 <plugin>/scripts/gh-je-owner.sh ~/.local/bin/gh   (Kopie; ~/.local/bin vor Homebrew im PATH)
#   für git:  eigene Kopie, nie über den gh-Wrapper: install -m 755 <plugin>/scripts/gh-je-owner.sh ~/.local/bin/wc-git-credential
#             git config --global credential."https://github.com/<owner>/".helper ""   (Liste für den Owner leeren;
#             für ein Repo mit eigenem Token dasselbe für …/<owner>/<repo> und …/<owner>/<repo>.git mit "<owner>/<repo>")
#             git config --global --add credential."https://github.com/<owner>/".helper "!$HOME/.local/bin/wc-git-credential git-credential <owner>"
#             git config --global credential."https://github.com/<owner>/".useHttpPath true
# Token je Repo oder Owner (das Repo gewinnt): Schlüsselbund  security add-generic-password -U -s wc-gh -a <owner>[/<repo>] -w
#   (sonst Datei ${WC_GH_DIR:-~/.config/wc-gh}/<owner>[__<repo>], nur mit Rechten 600). Ohne Eintrag: das normale gh-Login.
# Ein Token zählt nur, wenn es plausibel ist (github_pat_/ghp_ + mind. 20 Zeichen). Sonst Warnung ohne Wert und Rückfall
# aufs normale gh-Login bzw. keine Antwort an git – nie ein ungültiges Token durchreichen (Vorfall 13.12.2026).
# stat: GNU zuerst, denn unter Linux ist stat -f die Dateisystem-Abfrage und scheitert nicht
roh() { local f; security find-generic-password -s wc-gh -a "$1" -w 2>/dev/null && return
  f="${WC_GH_DIR:-$HOME/.config/wc-gh}/${1//\//__}"; [ -f "$f" ] || return 1
  [ "$(stat -c %a "$f" 2>/dev/null || stat -f %Lp "$f" 2>/dev/null)" = 600 ] || { echo "gh-je-owner: $f muss Rechte 600 haben" >&2; return 1; }
  cat "$f"; }
token() { local t; t=$(roh "$1") || return 1
  [[ "$t" =~ ^(github_pat_|ghp_)[A-Za-z0-9_]{20,}$ ]] && { printf '%s' "$t"; return 0; }
  echo "gh-je-owner: Eintrag wc-gh/$1 ist kein gültiges Token (${#t} Zeichen) – ignoriert, normales Login. Neu ablegen: docs/MERGE_TOR.md B5" >&2
  return 1; }
if [ "${1:-}" = git-credential ]; then
  [ "${3:-}" = get ] || exit 0; T=$(token "$2") || exit 0; [ -n "$T" ] || exit 0
  printf 'username=x-access-token\npassword=%s\n' "$T"; exit 0
fi
ECHT="${WC_GH_ECHT:-}"; SELBST=$(cd "$(dirname "$0")" && pwd -P)
if [ -z "$ECHT" ]; then IFS=: read -ra D <<<"$PATH"; for d in "${D[@]}"; do
  [ -x "$d/gh" ] && [ "$(cd "$d" && pwd -P)/gh" != "$SELBST/gh" ] && [ "$(readlink "$d/gh")" != "$0" ] && { ECHT="$d/gh"; break; }
done; fi
[ -n "$ECHT" ] || { echo "gh-je-owner: echtes gh nicht gefunden" >&2; exit 127; }
R=""; prev=""; for a in "$@"; do
  case "$prev" in -R|--repo) R="$a" ;; esac; case "$a" in --repo=*) R="${a#--repo=}" ;; esac; prev="$a"
done
R="${R:-${GH_REPO:-$(git remote get-url origin 2>/dev/null | sed -E 's#^(https://|git@)github\.com[:/]##')}}"; R="${R%.git}"
O="${R%%/*}"; T=""
[[ "$R" =~ ^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$ ]] && T=$(token "$R")
[ -z "$T" ] && [[ "$O" =~ ^[A-Za-z0-9-]+$ ]] && T=$(token "$O")
if [ -n "$T" ]; then GH_TOKEN="$T" exec "$ECHT" "$@"; else exec "$ECHT" "$@"; fi
