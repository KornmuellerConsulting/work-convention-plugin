#!/usr/bin/env bash
# usage-meldung.sh — UserPromptSubmit (PLUGIN-042): stellt Verbrauchsberichte aus dem Postausgang genau einmal der
# HQ Work-Plugin zu (Kopfzeile „# HQ Work-Plugin“ in HQ.md). In jeder anderen Session sofort still, keine Tokens.
U="${USAGE_DATEN:-${CLAUDE_PLUGIN_DATA:-${USAGE_HOME:-$HOME/.claude}/work-convention}}/usage"
[ -n "$(ls "$U/postausgang/"*.md 2>/dev/null)" ] || exit 0
P=$(jq -r '.cwd // empty' 2>/dev/null); [ -d "$P" ] || P="${CLAUDE_PROJECT_DIR:-$PWD}"
P=$(git -C "$P" rev-parse --show-toplevel 2>/dev/null || echo "$P")
head -1 "$P/HQ.md" 2>/dev/null | grep -qi '^# *HQ Work-Plugin' || exit 0
for f in "$U/postausgang/"*.md; do echo "📊 $(head -c 4000 "$f")"; echo; mv "$f" "$U/zugestellt/"; done
echo "(Berichte: $U – auswerten und entscheiden, was ins Plugin kommt.)"
