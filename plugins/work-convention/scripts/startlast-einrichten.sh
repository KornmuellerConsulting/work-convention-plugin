#!/usr/bin/env bash
# startlast-einrichten.sh — Startlast eines Projekts senken (v4 P2, MIGRATE-030). Aufruf im Projekt-Wurzelordner:
#   bash <plugin>/scripts/startlast-einrichten.sh              Trockenlauf: zeigt nur, was sich ändern würde (Standard)
#   bash <plugin>/scripts/startlast-einrichten.sh --anwenden   ändert das Projekt (Sicherung vorher, idempotent)
#   bash <plugin>/scripts/startlast-einrichten.sh --zurueck    stellt den Stand vor dem ersten --anwenden wieder her
# Optionen: --behalte <Teil-der-Plugin-ID>   dieses Plugin zusätzlich an lassen (mehrfach möglich)
#
# Was --anwenden tut (nur Dateien des Projekts, nie den Nutzerbereich ~/.claude/settings.json):
#   1. Plugins: jedes aktive Plugin außer work-convention, LSP-Plugins und eingebauten (@builtin) wird mit `claude plugin disable <id> --scope project`
#      für dieses Projekt abgeschaltet (schreibt .claude/settings.json). `--scope local`-Einstellungen bleiben unberührt.
#   2. Büro-Connectoren (Mail, Kalender, Drive, Slack, ClickUp, Microsoft 365) kommen über `deniedMcpServers` in
#      .claude/settings.local.json heraus (belegt: docs/belege/MIGRATE-027-p0.md, Frage 5).
# Die Sicherung liegt außerhalb des Projekts: ${CLAUDE_PLUGIN_DATA:-$HOME/.claude/work-convention}/startlast/<Hash des Projektpfads>/
set -uo pipefail

MODUS=trocken; BEHALTE=()
while [ $# -gt 0 ]; do
  case "$1" in
    --anwenden) MODUS=anwenden ;;
    --zurueck) MODUS=zurueck ;;
    --trocken) MODUS=trocken ;;
    --behalte) shift; [ $# -gt 0 ] || { echo "❌ --behalte braucht einen Wert" >&2; exit 2; }; BEHALTE+=("$1") ;;
    -h|--help) sed -n '2,13p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "❌ unbekannte Option: $1 (erlaubt: --anwenden, --zurueck, --trocken, --behalte <id>)" >&2; exit 2 ;;
  esac
  shift
done

command -v jq >/dev/null || { echo "❌ jq fehlt" >&2; exit 1; }
P=$(git rev-parse --show-toplevel 2>/dev/null) || P="$PWD"
S_PROJ="$P/.claude/settings.json"; S_LOKAL="$P/.claude/settings.local.json"
DATEN="${CLAUDE_PLUGIN_DATA:-$HOME/.claude/work-convention}/startlast"
hash256() { if command -v shasum >/dev/null; then shasum -a 256; elif command -v sha256sum >/dev/null; then sha256sum; else cksum; fi | cut -c1-16; }
SICH="$DATEN/$(printf '%s' "$P" | hash256)"
NUTZER="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"   # Nutzerbereich: wird nie geschrieben, nur zur Absicherung verglichen
summe() { if [ -f "$1" ]; then hash256 < "$1"; else echo fehlt; fi; }
# Büro-Connectoren (Namen der claude.ai-Connectoren); weitere Einträge für nicht vorhandene Server sind wirkungslos
BUERO=("claude.ai Gmail" "claude.ai Google Calendar" "claude.ai Google Drive" "claude.ai Slack" "claude.ai ClickUp" "claude.ai Microsoft 365")

gueltig() { [ ! -e "$1" ] || jq -e 'type == "object"' "$1" >/dev/null 2>&1; }
for f in "$S_PROJ" "$S_LOKAL"; do
  gueltig "$f" || { echo "❌ $f ist kein gültiges JSON-Objekt – nichts geändert" >&2; exit 1; }
done

if [ "$MODUS" = zurueck ]; then
  [ -d "$SICH" ] || { echo "ℹ️  Keine Sicherung für $P – nichts zurückzustellen."; exit 0; }
  for n in settings.json settings.local.json; do
    if [ -f "$SICH/$n" ]; then mkdir -p "$P/.claude" && cp "$SICH/$n" "$P/.claude/$n"
    elif [ -f "$SICH/$n.fehlt" ]; then rm -f "$P/.claude/$n"; fi
  done
  rm -rf "$SICH"
  echo "✅ Projekt zurückgestellt (Stand vor dem ersten --anwenden)."
  exit 0
fi

# Zu deaktivierende Plugins ermitteln: aktiv, nicht work-convention, kein LSP, nicht mit --behalte genannt, noch nicht im Projekt aus
PLUGINS=()
if command -v claude >/dev/null; then
  while IFS= read -r id; do
    id=${id%$'\r'}; [ -n "$id" ] || continue   # CRLF-Ausgabe (jq unter Windows) abschneiden
    case "$id" in work-convention@*|*@builtin) continue ;; esac   # @builtin nie anfassen: `disable --scope project` schreibt dort in den Nutzerbereich
    [[ "$id" =~ (^|-)lsp(@|-) ]] && continue
    b=""; for k in "${BEHALTE[@]+"${BEHALTE[@]}"}"; do case "$id" in *"$k"*) b=1 ;; esac; done
    [ -z "$b" ] || continue
    [ "$(jq -r --arg i "$id" '.enabledPlugins[$i] // empty | tostring' "$S_PROJ" 2>/dev/null)" = false ] && continue
    PLUGINS+=("$id")
  done < <(claude plugin list --json 2>/dev/null | jq -r '.[]? | select(.enabled == true) | .id' 2>/dev/null)
else echo "⚠️  claude nicht im PATH – Plugin-Teil übersprungen"; fi

NAMEN=$(printf '%s\n' "${BUERO[@]}" | jq -R . | jq -sc .)
FEHLEN=$(jq -r --argjson n "$NAMEN" '(.deniedMcpServers // [] | map(.serverName?)) as $a | [$n[] | select(. as $x | $a | index($x) | not)] | length' "${S_LOKAL}" 2>/dev/null)
[ -f "$S_LOKAL" ] || FEHLEN=${#BUERO[@]}

if [ "$MODUS" = trocken ]; then
  echo "═══ Startlast – Trockenlauf für $P (nichts wird geändert) ═══"
  for id in "${PLUGINS[@]+"${PLUGINS[@]}"}"; do echo "  würde: claude plugin disable $id --scope project"; done
  [ "${#PLUGINS[@]}" -gt 0 ] || echo "  Plugins: nichts abzuschalten (work-convention und LSP bleiben an)"
  if [ "${FEHLEN:-0}" -gt 0 ]; then echo "  würde: $FEHLEN Büro-Connector(en) in .claude/settings.local.json unter deniedMcpServers eintragen"
  else echo "  Büro-Connectoren: schon gesperrt"; fi
  echo "  Sicherung (außerhalb des Projekts): $SICH"
  echo "  Mit --anwenden ausführen, mit --zurueck rückgängig machen."
  exit 0
fi

# --anwenden: erst sichern (nur beim ersten Mal, damit --zurueck den Ausgangsstand hat), dann ändern
if [ ! -d "$SICH" ]; then
  mkdir -p "$SICH" || { echo "❌ Sicherungsordner nicht anlegbar: $SICH" >&2; exit 1; }
  for n in settings.json settings.local.json; do
    if [ -f "$P/.claude/$n" ]; then cp "$P/.claude/$n" "$SICH/$n"; else : > "$SICH/$n.fehlt"; fi
  done
  echo "💾 Sicherung: $SICH"
fi
NUTZER_KOPIE=$(mktemp "${TMPDIR:-/tmp}/startlast-nutzer.XXXXXX") || { echo "❌ keine Temp-Datei für die Absicherung des Nutzerbereichs" >&2; exit 1; }
trap 'rm -f "$NUTZER_KOPIE"' EXIT
for id in "${PLUGINS[@]+"${PLUGINS[@]}"}"; do
  # Absicherung: `claude plugin disable … --scope project` darf den Nutzerbereich nie ändern (belegt: bei @builtin-Plugins tut es das,
  # CLI 2.1.332). Prüfsumme vorher/nachher; geändert → alten Inhalt zurückschreiben und das Plugin überspringen.
  vorher=$(summe "$NUTZER"); [ -f "$NUTZER" ] && cp "$NUTZER" "$NUTZER_KOPIE"
  rc=0; claude plugin disable "$id" --scope project >/dev/null 2>&1 || rc=$?
  if [ "$(summe "$NUTZER")" != "$vorher" ]; then
    if [ "$vorher" = fehlt ]; then rm -f "$NUTZER"; else cp "$NUTZER_KOPIE" "$NUTZER"; fi
    echo "  ⚠️  $id: schreibt in den Nutzerbereich, übersprungen" >&2
  elif [ "$rc" -eq 0 ]; then echo "  ✅ $id für dieses Projekt abgeschaltet"
  else echo "  ⚠️  $id: claude plugin disable fehlgeschlagen" >&2; fi
done
if [ "${FEHLEN:-0}" -gt 0 ]; then
  mkdir -p "$P/.claude"; [ -f "$S_LOKAL" ] || echo '{}' > "$S_LOKAL"
  T=$(mktemp "$S_LOKAL.XXXXXX") && jq --argjson n "$NAMEN" '.deniedMcpServers = ((.deniedMcpServers // []) as $a
      | $a + [$n[] | select(. as $x | $a | map(.serverName?) | index($x) | not) | {serverName: .}])' "$S_LOKAL" > "$T" && mv "$T" "$S_LOKAL" \
    && echo "  ✅ $FEHLEN Büro-Connector(en) gesperrt (.claude/settings.local.json)" || { rm -f "$T"; echo "❌ settings.local.json nicht schreibbar" >&2; exit 1; }
else echo "  Büro-Connectoren: schon gesperrt"; fi
echo "Fertig. Neue Session starten, mit /context messen (docs/STARTLAST.md)."
