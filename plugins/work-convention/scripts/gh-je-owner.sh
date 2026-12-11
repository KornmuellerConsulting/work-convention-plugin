#!/usr/bin/env bash
# gh-je-owner.sh — fein granulares Session-Token je Repo-Besitzer, für gh und git (MIGRATE-026, docs/MERGE_TOR.md).
#   als gh:   install -m 755 <plugin>/scripts/gh-je-owner.sh ~/.local/bin/gh   (Kopie; ~/.local/bin vor Homebrew im PATH)
#   für git:  git config --global credential."https://github.com/<owner>/".helper ""   (Liste für den Owner leeren)
#             git config --global --add credential."https://github.com/<owner>/".helper "!$HOME/.local/bin/gh git-credential <owner>"
#             git config --global credential."https://github.com/<owner>/".useHttpPath true
# Token je Owner: macOS-Schlüsselbund  security add-generic-password -U -s wc-gh -a <owner> -w
#                 (sonst Datei ${WC_GH_DIR:-~/.config/wc-gh}/<owner>, Rechte 600). Ohne Eintrag: das normale gh-Login.
token() { security find-generic-password -s wc-gh -a "$1" -w 2>/dev/null || cat "${WC_GH_DIR:-$HOME/.config/wc-gh}/$1" 2>/dev/null; }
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
R="${R:-${GH_REPO:-$(git remote get-url origin 2>/dev/null | sed -E 's#^(https://|git@)github\.com[:/]##')}}"
O="${R%%/*}"; T=""; [[ "$O" =~ ^[A-Za-z0-9-]+$ ]] && T=$(token "$O")
if [ -n "$T" ]; then GH_TOKEN="$T" exec "$ECHT" "$@"; else exec "$ECHT" "$@"; fi
