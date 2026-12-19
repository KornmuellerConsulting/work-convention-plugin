#!/usr/bin/env bash
# guards.sh bash|edit|session|lesen — PreToolUse-Wachen (v3.0; session = Modell-Wache, lesen = Lese-Wache für Read/Grep/Glob, v4 P3). Blocken mit exit 2, schweigen sonst.
# hooks.json setzt onFailure "block": Absturz oder Timeout lässt nichts durch.
set -uo pipefail
MODUS="${1:-bash}"; IN=$(cat 2>/dev/null)
P="${CLAUDE_PROJECT_DIR:-$PWD}"; S="$P/.claude/state"
SL=""; { [ -L "$P/.claude" ] || [ -L "$S" ] || [ -L "$S/eskalation" ]; } && SL=1   # Zustand über Symlink: nie schreiben
block() { printf '🚫 BLOCKED: %s\n' "$*" >&2; exit 2; }
envwert() { [ -f "$P/.env" ] && sed -n "s/^$1=//p" "$P/.env" 2>/dev/null | head -1 | tr -d "\"'"; }
command -v jq >/dev/null 2>&1 || block "jq fehlt – die work-convention-Wachen können nicht prüfen (brew install jq)."
j() { jq -r "$1 // empty" <<<"$IN" 2>/dev/null; }
# Modell-Wache (MIGRATE-042, Justin 19.12.): Unter-Sessions bauen auf Sonnet. start_session ohne model erbt das Opus der
# HQ. Frei: sonnet/haiku; Titel „HQ …“ (neue HQ); Aufrufe ohne Brief (Angebots-Karte, Start eines Vorschlags per proposal_id).
if [ "$MODUS" = session ]; then
  M=$(j .tool_input.model | tr '[:upper:]' '[:lower:]')
  case "$(j .tool_input.title)" in "HQ "*) exit 0 ;; esac
  [ -n "$(j .tool_input.proposal_id)" ] && exit 0   # Start eines Vorschlags: model wurde beim Vorschlag geprüft bzw. ist hier nicht setzbar
  [ "$(j .tool_input.context)" = fork ] && block "start_session mit context \"fork\" ignoriert model und erbt Opus – context \"fresh\" mit model: \"sonnet\" nehmen (Justin, 19.12.)."
  case "$M" in *sonnet*|*haiku*) exit 0 ;; esac
  [ -z "$(j .tool_input.prompt)" ] && exit 0
  block "start_session mit model \"${M:-(fehlt: erbt Opus)}\" – Unter-Sessions laufen auf Sonnet (Justin, 19.12.). model: \"sonnet\" angeben; Opus nur für die HQ und die Prüfer."
fi
GEHEIM='sk-[A-Za-z0-9_-]{20,}|xoxb-[0-9]{10,}-[A-Za-z0-9]{20,}|xox[aprs]-[0-9A-Za-z-]{20,}|xapp-[0-9]-[A-Za-z0-9-]{20,}|gh[pousr]_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{50,}|AIza[0-9A-Za-z_-]{35}|AKIA[0-9A-Z]{16}|[rs]k_(live|test)_[A-Za-z0-9]{24,}|pk_[0-9]{6,}_[A-Z0-9]{30,}|glpat-[A-Za-z0-9_-]{20}'
geheim() { local m; m=$(grep -oE -m1 -e "$1" <<<"$2") || return 0
  [ -n "$m" ] && block "Geheimnis im $3 (${m:0:6}…). Geheimnisse gehören in die .env und werden per \$VAR gelesen."; }

# --- Rollen-Register und Pfad-Wache (v3.2.0, MIGRATE-028) --------------------------------------------------
# .claude/state/rolle (key=value je Zeile: rolle, modell, klasse, ticket) schreibt /hq bzw. der Bau-Brief.
# Rollen-Wache: Ist-Modell (letzte Assistenten-Antwort im Transkript) gegen modell= der Rolle-Datei. rollen_wache aus|warn|block (Standard warn).
# Pfad-Wache (nur rolle=bau): kritische Pfade brauchen die Opus-Tests der HQ (.opus-tests/<ticket>.sha256); die Tests bleiben unveränderlich.
# Ohne Rolle-Datei (Bestands-Sessions) tut nichts davon etwas. Details: docs/MODEL_ROUTING.md.
RW="${CLAUDE_PLUGIN_OPTION_ROLLEN_WACHE:-warn}"; case "$RW" in aus|warn|block) ;; *) RW=warn ;; esac
RROOT=""; ROLLE=""; RMODELL=""; RTICKET=""
rollenwerk() { sed -n "s/^$1=//p" "$RROOT/.claude/state/rolle" 2>/dev/null | head -1 | tr -cd '[:alnum:]_.-'; }
rolle_laden() {
  [ "$RW" = aus ] && return 0
  local d n=0 cw; cw=$(j .cwd); { [ -n "$cw" ] && [ -d "$cw" ]; } || cw="$P"; d="$cw"
  while [ -n "$d" ] && [ "$d" != / ] && [ "$n" -lt 12 ]; do   # bis zur Wurzel des Arbeitsbaums (.git), nie darüber hinaus
    if [ -f "$d/.claude/state/rolle" ] && [ ! -L "$d/.claude" ] && [ ! -L "$d/.claude/state" ] && [ ! -L "$d/.claude/state/rolle" ]; then RROOT="$d"; break; fi
    [ -e "$d/.git" ] && break; d=$(dirname "$d"); n=$((n + 1))
  done
  [ -n "$RROOT" ] || return 0
  ROLLE=$(rollenwerk rolle); RMODELL=$(rollenwerk modell); RTICKET=$(rollenwerk ticket)
}
ist_modell() {
  local t; t=$(j .transcript_path); { [ -n "$t" ] && [ -f "$t" ]; } || return 0
  tail -n 120 "$t" 2>/dev/null | jq -Rr 'fromjson? | select(.type=="assistant") | .message.model // empty' 2>/dev/null | grep -E '^claude' | tail -1
}
rollen_wache() {   # nur den Aufruf der Rollen-Wache; Rückkehr 0 = frei
  [ -n "$RROOT" ] && [ -n "$RMODELL" ] || return 0
  local ist; ist=$(ist_modell | tr '[:upper:]' '[:lower:]'); [ -n "$ist" ] || return 0
  case "$ist" in *"$RMODELL"*) return 0 ;; esac
  local m="Rolle ${ROLLE:-?} soll auf $RMODELL laufen, die Session läuft auf $ist. Mit set_session_model(\"$RMODELL\") angleichen; /model ist in HQs und Bau-Sessions verboten (stellt den globalen Standard zurück)."
  [ "$RW" = block ] && block "$m (rollen_wache=block; ausnahmsweise: Rolle-Datei $RROOT/.claude/state/rolle per Write korrigieren)"
  local sid mk; sid=$(j .session_id); case "$sid" in ''|*[!A-Za-z0-9_-]*) sid=ohne-id ;; esac
  mk="$RROOT/.claude/state/rollen-warnung-$sid"
  [ "$(cat "$mk" 2>/dev/null)" = "$RMODELL|$ist" ] && return 0   # je Session nur einmal je Abweichung melden
  [ -n "$SL" ] || [ -L "$mk" ] || printf '%s' "$RMODELL|$ist" > "$mk" 2>/dev/null
  jq -nc --arg c "⚠️ $m" '{hookSpecificOutput:{hookEventName:"PreToolUse",additionalContext:$c}}'
}
# Opus-Tests: alle Manifeste .opus-tests/*.sha256 (sha256sum-Format, Pfade relativ zur Wurzel)
sha_von() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" 2>/dev/null | cut -d' ' -f1; else shasum -a 256 "$1" 2>/dev/null | cut -d' ' -f1; fi; }
manifest_gueltig() {   # 0 = Datei da, nicht leer, jeder Hash stimmt
  local mf="$1" h f n=0; [ -f "$mf" ] && [ ! -L "$mf" ] || return 1
  while read -r h f; do
    [ -n "$h" ] || continue; f="${f#\*}"
    case "$f" in ''|/*|*..*) return 1 ;; esac
    [ -f "$RROOT/$f" ] && [ ! -L "$RROOT/$f" ] && [ "$(sha_von "$RROOT/$f")" = "$h" ] || return 1
    n=$((n + 1))
  done < "$mf"
  [ "$n" -gt 0 ]
}
manifest_dateien() { local mf; for mf in "$RROOT"/.opus-tests/*.sha256; do [ -f "$mf" ] && awk 'NF>=2 {f=$2; sub(/^\*/,"",f); print f}' "$mf"; done; }
rel_pfad() {   # Pfad relativ zur Wurzel; leer, wenn außerhalb
  local f="$1" rp; case "$f" in /*) ;; *) printf '%s' "${f#./}"; return 0 ;; esac
  [ "${f#"$RROOT"/}" != "$f" ] && { printf '%s' "${f#"$RROOT"/}"; return 0; }
  rp=$(cd "$RROOT" 2>/dev/null && pwd -P); [ -n "$rp" ] && [ "${f#"$rp"/}" != "$f" ] && printf '%s' "${f#"$rp"/}"; return 0
}
KRIT_STANDARD='\.sql$
(^|/)migrations?/
^\.github/
^plugins/work-convention/hooks/
^plugins/work-convention/agents/(abnahme|security-reviewer|solver|deployer)\.md$'
ist_kritisch() {
  local pat; while IFS= read -r pat; do [ -n "$pat" ] || continue; grep -qE -- "$pat" <<<"$1" && return 0; done \
    <<<"$KRIT_STANDARD"$'\n'"$(printf '%s' "${CLAUDE_PLUGIN_OPTION_KRITISCHE_PFADE:-}" | tr ',' '\n')"
  return 1
}
pfad_wache_edit() {   # $1 = Datei; nur rolle=bau
  [ "$ROLLE" = bau ] || return 0
  local rel t; rel=$(rel_pfad "$1"); [ -n "$rel" ] || return 0
  case "$rel" in .opus-tests/*) block "Opus-Tests und ihr Manifest ($rel) ändert nur die HQ (Opus) – melde der HQ, was am Test nicht stimmt, statt ihn anzupassen." ;; esac
  while IFS= read -r t; do [ "$t" = "$rel" ] && block "$rel ist ein Opus-Test der HQ und bleibt unverändert – melde der HQ, was daran nicht stimmt."; done < <(manifest_dateien)
  ist_kritisch "$rel" || return 0
  if [ -n "$RTICKET" ] && manifest_gueltig "$RROOT/.opus-tests/$RTICKET.sha256"; then return 0; fi
  block "Kritischer Pfad ($rel) ohne gültige Opus-Tests: Die HQ legt die Tests vorab fest (.opus-tests/${RTICKET:-<ticket>}.sha256, Hashes müssen stimmen). Melde das der HQ, bevor du hier baust."
}
pfad_wache_bash() {   # Leitplanke, keine Garantie: schreibender Zugriff auf Opus-Tests oder .opus-tests/
  [ "$ROLLE" = bau ] || return 0
  local t r tok verb='(^|[^[:alnum:]_-])(sed[[:space:]]+-[A-Za-z]*i|tee|mv|cp|rm|truncate)([^[:alnum:]_-]|$)'
  local ziele; ziele=$(manifest_dateien; echo ".opus-tests/")
  tok=$(grep -oE '>>?[[:space:]]*[^[:space:];&|<>]+' <<<"$CMD" | sed -E "s/^>>?[[:space:]]*//; s/[\"']//g")
  while IFS= read -r t; do [ -n "$t" ] || continue
    if grep -qE "$verb" <<<"$CMD" && [[ "$CMD" == *"$t"* ]]; then block "Schreibender Zugriff auf $t – Opus-Tests der HQ bleiben unverändert (nur lesen)."; fi
    while IFS= read -r r; do [ -n "$r" ] || continue
      case "$r" in "$t"|"./$t"|"$RROOT/$t"|*"/$t") block "Umleitung auf $t – Opus-Tests der HQ bleiben unverändert (nur lesen)." ;; esac
      [ "$t" = ".opus-tests/" ] && case "$r" in *".opus-tests/"*) block "Umleitung nach .opus-tests/ – nur die HQ legt Opus-Tests an." ;; esac
    done <<<"$tok"
  done <<<"$ziele"
  return 0
}

# --- Sleep-Wache (v4 P3, MIGRATE-031) ------------------------------------------------------------------------
# sleep ab 30 s und Warteschleifen mit sleep im Vordergrund hängen die Session und füllen den Kontext. run_in_background ist frei.
# Schalter sleep_wache = aus|warn|block (Standard warn). Die Meldung verweist auf scripts/warte.sh.
SW="${CLAUDE_PLUGIN_OPTION_SLEEP_WACHE:-warn}"; case "$SW" in aus|warn|block) ;; *) SW=warn ;; esac
hinweis() {   # $1 = Text; Schalter $2: block → Exit 2, warn → JSON-Hinweis an Claude
  if [ "$2" = block ]; then block "$1"; fi
  jq -nc --arg c "⚠️ $1" '{hookSpecificOutput:{hookEventName:"PreToolUse",additionalContext:$c}}'
}
sleep_wache() {
  [ "$SW" = aus ] && return 0
  [ "$(j .tool_input.run_in_background)" = true ] && return 0
  local sl='(^|[^[:alnum:]_./-])sleep[[:space:]]+' max schleife=0 variabel=0 warum=""
  grep -qE "$sl" <<<"$CMD" || return 0
  max=$(grep -oE "${sl}[0-9]+(\.[0-9]+)?[smhd]?" <<<"$CMD" | awk '{ z = $NF; n = z + 0; u = substr(z, length(z)); if (u == "m") n *= 60; else if (u == "h") n *= 3600; else if (u == "d") n *= 86400; if (n > m) m = n } END { print m + 0 }')
  grep -qE "${sl}[^0-9[:space:]]" <<<"$CMD" && variabel=1
  grep -qE '(^|[^[:alnum:]_./-])(while|until|for)[[:space:]]' <<<"$CMD" && schleife=1
  if [ "${max%.*}" -ge 30 ]; then warum="sleep ${max%.*} s im Vordergrund"
  elif [ "$schleife" = 1 ] && { [ "${max%.*}" -ge 2 ] || [ "$variabel" = 1 ]; }; then warum="Warteschleife mit sleep im Vordergrund"
  else return 0; fi
  hinweis "$warum: die Session hängt, bis der Befehl endet, und jede Runde kostet Kontext. Auf CI warten: bash \"\${CLAUDE_PLUGIN_ROOT:-<plugin>}/scripts/warte.sh\" pr <nr> | run <id> [--timeout <s>] (kein Modell dazwischen, Timeout ist nie Erfolg); sonst den Befehl mit run_in_background starten. (sleep_wache=$SW)" "$SW"
}

# --- Lese-Wache (v4 P3, MIGRATE-031): Read, Grep, Glob ------------------------------------------------------
# Sperrt .env*, *.pem, id_*, *.key und die Pfade aus kundendaten_pfade (kommagetrennt, relativ zum Projekt oder absolut; ein
# Pfad deckt sich selbst und alles darunter). Geprüft: file_path (Read), path und glob (Grep), path und pattern (Glob).
# Das pattern von Grep ist die Such-Regex und wird nie geprüft (Runde 9: Grep nach »id_token« oder ».env« ist erlaubt).
# Ausdrücklich eine Leitplanke: Bash kann sie umgehen. Schalter lese_wache = aus|warn|block (Standard warn).
# Schlüssel- und Zugangsdateien (.env*, *.pem, id_*, *.key) blockt sie bei warn und block (Exit 2); warn gilt nur noch für Kundendaten.
LW="${CLAUDE_PLUGIN_OPTION_LESE_WACHE:-warn}"; case "$LW" in aus|warn|block) ;; *) LW=warn ;; esac
pfad_norm() {   # absolut machen (relativ zu $2), ./ ../ // auflösen, Backslashes zu /
  local p="${1//\\//}"; case "$p" in /*|[A-Za-z]:/*) ;; *) p="${2%/}/$p" ;; esac
  command -v cygpath >/dev/null 2>&1 && p=$(cygpath -m -- "$p" 2>/dev/null || printf '%s' "$p")   # Windows: C:\… und /tmp/… auf eine Form bringen
  printf '%s' "$p" | awk -F/ '{ n = 0; for (i = 1; i <= NF; i++) { if ($i == "" || $i == ".") continue; if ($i == "..") { if (n > 0) n--; continue } s[++n] = $i }
    r = ""; for (i = 1; i <= n; i++) r = r "/" s[i]; print (r == "" ? "/" : r) }'
}
pfad_phys() {   # wie pfad_norm, aber mit aufgelösten Symlinks des vorhandenen Ordnerteils (sonst unverändert)
  local d; d=$(cd "$(dirname "$1")" 2>/dev/null && pwd -P) && [ -n "$d" ] && { printf '%s/%s' "${d%/}" "$(basename "$1")"; return 0; }
  printf '%s' "$1"
}
lese_geheimname() {   # $1 = Pfad oder Muster, $2 = muster|pfad
  local b="${1##*/}"
  case "$b" in .env*|*.pem|*.key|id_*) return 0 ;; esac
  [ "$2" = muster ] && grep -qE '^\.env|(\.|[{,])(pem|key)([^[:alnum:]_]|$)|^id_' <<<"$b" && return 0
  return 1
}
lese_kundendaten() {   # $1 = absoluter, normierter Pfad
  local c="$1" cp k kp; cp=$(pfad_phys "$c")
  while IFS= read -r k; do
    k=$(printf '%s' "$k" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'); [ -n "$k" ] || continue
    k=$(pfad_norm "$k" "$P"); [ "$k" != / ] || continue; kp=$(pfad_phys "$k")
    case "$c" in "$k"|"$k"/*|"$kp"|"$kp"/*) return 0 ;; esac
    case "$cp" in "$k"|"$k"/*|"$kp"|"$kp"/*) return 0 ;; esac
  done <<<"$(printf '%s' "${CLAUDE_PLUGIN_OPTION_KUNDENDATEN_PFADE:-}" | tr ',' '\n')"
  return 1
}
lese_wache() {
  [ "$LW" = aus ] && return 0
  local cw base v f treffer="" pre geh=0
  cw=$(j .cwd); [ -n "$cw" ] || cw="$P"
  base=$(j .tool_input.path); if [ -n "$base" ]; then base=$(pfad_norm "$base" "$cw"); else base=$(pfad_norm "$cw" "$cw"); fi
  for f in file_path path; do
    v=$(j ".tool_input.$f"); [ -n "$v" ] || continue
    if lese_geheimname "$v" pfad; then treffer="$v"; geh=1; break; fi
    if lese_kundendaten "$(pfad_norm "$v" "$cw")"; then treffer="$v"; break; fi
  done
  if [ -z "$treffer" ]; then
    for f in pattern glob; do
      # Bei Grep ist pattern die Such-Regex (kein Dateiname): nie als Geheimname prüfen. Dateimuster sind nur glob (Grep)
      # und pattern (Glob).
      [ "$f" = pattern ] && [ "$(j .tool_name)" != Glob ] && continue
      v=$(j ".tool_input.$f"); [ -n "$v" ] || continue
      if lese_geheimname "$v" muster; then treffer="$v"; geh=1; break; fi
      [ "$f" = pattern ] && [ "$(j .tool_name)" = Glob ] || continue
      pre="${v%%[*?[{]*}"   # fester Ordnerteil vor dem ersten Platzhalter
      case "$pre" in */*) pre="${pre%/*}" ;; *) pre="" ;; esac
      if [ -n "$pre" ] && lese_kundendaten "$(pfad_norm "$pre" "$base")"; then treffer="$v"; break; fi
    done
  fi
  [ -n "$treffer" ] || return 0
  # Schlüssel- und Zugangsdateien sperrt die Wache immer (Exit 2), auch bei warn; nur aus schaltet sie ab.
  # warn gilt höchstens noch für die übrigen Pfade (Kundendaten).
  if [ "$geh" = 1 ]; then
    block "Lese-Wache: »$treffer« ist eine Zugangs-/Schlüsseldatei (.env*, *.pem, id_*, *.key) und wird nicht gelesen. Geheimnisse nie in den Kontext holen; Werte per \$VAR nutzen, nur Namen und Aufbau besprechen. (lese_wache=$LW, abschaltbar mit »aus«; Leitplanke, Bash kann sie umgehen)"
  fi
  hinweis "Lese-Wache: »$treffer« liegt in den Kundendaten-Pfaden. Kundendaten nicht in den Kontext lesen; nur Namen und Aufbau besprechen. (lese_wache=$LW; Leitplanke, Bash kann sie umgehen)" "$LW"
}

if [ "$MODUS" = lesen ]; then lese_wache; exit 0; fi

if [ "$MODUS" = edit ]; then
  F=$(j .tool_input.file_path); [ -n "$F" ] || exit 0
  rolle_laden
  case "$F" in */.claude/state/rolle) ;; *) rollen_wache; pfad_wache_edit "$F" ;; esac   # die Rolle-Datei selbst bleibt schreibbar (/hq setzt sie)
  case "$F" in
    *.claude/state/eskalation/*) block "Eskalationszustand nicht von Hand schreiben – /escalate 2 bzw. /escalate reset." ;;
    *.claude/settings.local.json|*.claude/state/*|*.claude/app.json|*.claude/hooks/diag-*) ;;
    *.claude/settings.json)   # Plugin-Verdrahtung nur über `claude plugin …`
      for k in enabledPlugins extraKnownMarketplaces; do
        if [ "$(j .tool_name)" = Write ]; then
          alt=$(jq -c ".$k // null" "$F" 2>/dev/null || echo null)
          neu=$(j .tool_input.content | jq -c ".$k // null" 2>/dev/null || echo null)
          [ "${alt:-null}" = "${neu:-null}" ] || block "Write ändert '$k' in $F – über claude plugin install/enable pflegen."
        else
          grep -q "\"$k\"" <<<"$(j .tool_input.old_string)$(j .tool_input.new_string)" && block "Edit berührt '$k' in $F – über claude plugin install/enable pflegen."
        fi
      done ;;
    *.claude/hooks/*|*.claude/agents/*|*.claude/skills/*|*.claude/commands/*|*.claude/scripts/*)
      block "Plugin-Datei $F nicht in der App ändern – im Plugin-Repo work-convention-plugin per PR." ;;
  esac
  APP=$(envwert APP_NAME)
  if [ -n "$APP" ] && [[ "$F" =~ /apps/([^/]+)/ ]] && [ "${BASH_REMATCH[1]}" != "$APP" ]; then
    block "Cross-App-Edit: du arbeitest in $APP, die Datei gehört zu ${BASH_REMATCH[1]}. Geteiltes nach packages/."
  fi
  geheim "$GEHEIM" "$(j '.tool_input.new_string // .tool_input.content')" "Datei-Inhalt"
  exit 0
fi

CMD=$(j .tool_input.command); [ -n "$CMD" ] || exit 0
rolle_laden; rollen_wache; pfad_wache_bash; sleep_wache
# 1. Eskalation: ab 4 Fehlern in Folge erst den Solver-Subagent
SID=$(j .session_id); case "$SID" in ''|*[!A-Za-z0-9_-]*) SID=ohne-id ;; esac   # Zähler je Session, nicht je Projekt
N=$(cat "$S/eskalation/$SID.zaehler" 2>/dev/null); case "$N" in ''|*[!0-9]*) N=0 ;; esac
# Solver-Flag trägt die Session-ID: Nur der Aktivierungsbefehl DIESER Session (/escalate 2, solver.md) legt
# eskalation/<sid>.solver an; ein Flag ohne Session-Bezug zählt nicht. Erfolg der Session löscht es (post-tool-state.sh).
# Nur ein einzeiliger Befehl zählt; danach laufen alle übrigen Wachen normal weiter (kein exit).
# Einzige erlaubte Expansion: genau ${CLAUDE_PROJECT_DIR} bzw. $CLAUDE_PROJECT_DIR ohne folgendes Namenszeichen.
# Danach darf nichts mehr expandieren: kein Steuerzeichen, kein $ { } \ ` und keine Tilde/Pfadnamen-Expansion ~ * ? [
R_=$(printf '%s' "$CMD" | sed -E 's/\$\{CLAUDE_PROJECT_DIR\}/P/g; s/\$CLAUDE_PROJECT_DIR([^A-Za-z0-9_]|$)/P\1/g')
VERB='[]$`{}\~*?[]'
if [[ "$CMD" != *[[:cntrl:]]* ]] && ! [[ "$R_" =~ $VERB ]] && grep -qE '^[[:space:]]*touch[[:space:]]+[^;&|<>`()]*/\.claude/state/solver-activated\.flag"?[[:space:]]*$' <<<"$CMD"; then
  [ -z "$SL" ] && mkdir -p "$S/eskalation" && [ ! -L "$S/eskalation/$SID.solver" ] && echo "$SID" > "$S/eskalation/$SID.solver"
fi
[ "$N" -ge 4 ] && { [ ! -f "$S/eskalation/$SID.solver" ] || [ -L "$S/eskalation/$SID.solver" ] || [ -n "$SL" ]; } \
  && block "$N Fehler in Folge – erst den Solver aktivieren: /escalate 2 (Reset nur bewusst: /escalate reset)."
# 2. Geheimnisse im Befehl (dazu Schlüsseldateien, Twilio-SID, Stripe pk_; gitleaks als zweite Stufe)
geheim "$GEHEIM|pk_(live|test)_[A-Za-z0-9]{24,}|-----BEGIN ([A-Z]+ )?PRIVATE KEY-----|AC[a-f0-9]{32}" "$CMD" "Bash-Befehl"
# gitleaks (~0,1 s) nur bei Kandidaten: Lauf ab 16 Zeichen mit Ziffer und Buchstabe oder ein Schlüsselwort
KAND=""; awk '/[0-9]/ && /[A-Za-z]/ {f=1} END {exit !f}' <<<"$(grep -oE '[A-Za-z0-9+/=_.-]{16,}' <<<"$CMD")" && KAND=1
grep -qiE 'key|token|secret|passw|pwd|auth|bearer|credential|private' <<<"$CMD" && KAND=1
if [ -n "$KAND" ] && command -v gitleaks >/dev/null 2>&1 \
   && ! printf '%s' "$CMD" | gitleaks stdin --no-banner --redact --log-level error >/dev/null 2>&1; then
  block "gitleaks erkennt ein Geheimnis im Bash-Befehl – per \$VAR aus der .env lesen."
fi
# 3. Destruktiv mit Prod-Bezug (Wort prod/production/live oder eine Kennung aus prod_kennungen/WORK_CONVENTION_PROD_IDS)
PROD=0; grep -qiE '\b(prod|production|live)\b' <<<"$CMD" && PROD=1
for id in $(printf '%s,%s' "${CLAUDE_PLUGIN_OPTION_PROD_KENNUNGEN:-}" "$(envwert WORK_CONVENTION_PROD_IDS)" | tr ',' ' '); do
  case "$CMD" in *"$id"*) PROD=1 ;; esac
done
[ "$PROD" = 1 ] && grep -qiE 'DROP[[:space:]]+(TABLE|DATABASE)|TRUNCATE[[:space:]]+TABLE|DELETE[[:space:]]+FROM|rm[[:space:]]+-rf|sudo[[:space:]]+rm|mkfs\.|dd[[:space:]]+if=|shutdown|reboot' <<<"$CMD" \
  && block "Destruktiver Befehl mit Prod-Bezug. Backup prüfen, in DECISIONS.md festhalten, außerhalb von Claude Code ausführen."
# 4. Migrations-Slot zwischen den Operatoren (läuft 30 Min. nach dem letzten Migrationsbefehl ab)
if grep -qE 'supabase\s+(db|migration)|prisma\s+migrate|drizzle.*migrate' <<<"$CMD"; then
  OP=$(envwert CURRENT_OPERATOR); OP="${OP:-${CLAUDE_PLUGIN_OPTION_OPERATOR:-unknown}}"; L="$S/migration.lock"
  [ -n "$SL" ] && block ".claude, .claude/state oder .claude/state/eskalation ist ein Symlink – Migrations-Slot nicht nutzbar, Ordner prüfen."
  [ -L "$L" ] && block "migration.lock ist ein Symlink – entfernen: rm $L"
  [ "$(find "$L" -mmin +30 -print 2>/dev/null)" = "$L" ] && rm -f "$L"
  H=$(head -c 40 "$L" 2>/dev/null | LC_ALL=C tr -cd '[:alnum:]_.-'); [ -n "$H" ] && [ "$H" != "$OP" ] && block "Migrations-Slot belegt von $H. Nur wenn er sicher nicht migriert: rm $L"
  mkdir -p "$S" && T_=$(mktemp "$S/.migration.XXXXXX") && echo "$OP" > "$T_" && mv -f "$T_" "$L"
fi
# 5. Rate-Limit-Wache (PLUGIN-047, Justin 19.12.): Alle Sessions teilen 5000 GitHub-Abfragen/h. `gh run watch` ohne -i fragt alle 3 s
#    (~1200/h je Beobachter) – mit 3–4 Beobachtern ist das Limit nach ~20 Min leer und jede gh-Abfrage aller Sessions scheitert.
#    Geblockt: gh run watch / gh pr checks --watch ohne -i >= 60, Schleifen mit gh und sleep < 60. Text in Anführungszeichen,
#    Heredocs und Kommentare zählen nicht (gh-wache/bereinigen.awk). Leitplanke wie die Merge-Wache, keine Garantie.
if grep -qE '(^|[^[:alnum:]_.-])gh([^[:alnum:]_.-]|$)' <<<"$CMD" && grep -qE 'watch|checks|sleep' <<<"$CMD"; then
  GW="$(dirname "${BASH_SOURCE[0]}")/gh-wache"
  RL=$(printf '%s\n' "$CMD" | awk -f "$GW/bereinigen.awk" 2>/dev/null | awk -f "$GW/analyse.awk" 2>/dev/null)
  case "$RL" in
    "WATCH "*) IV="${RL#WATCH }"; IV="${IV%%|*}"; AR="${RL#*|}"
      if [ "$IV" = - ]; then W="ohne -i/--interval (Standard: alle 3 s)"; else W="mit Intervall $IV s (unter 60)"; fi
      block "$AR $W = ~1200 Abfragen/h je Beobachter; das gemeinsame GitHub-Limit (5000/h für alle Sessions) ist mit 3–4 Beobachtern nach ~20 Min leer. Richtig: gh run watch <id> -i 60 --exit-status (bzw. gh pr checks <nr> --watch -i 60)." ;;
    "LOOP "*) block "Polling-Schleife mit gh und sleep ${RL#LOOP } (unter 60 s): zu viele Abfragen auf das gemeinsame GitHub-Limit (5000/h für alle Sessions). Mit sleep 60 oder mehr pollen, besser gh run watch <id> -i 60 --exit-status." ;;
  esac
fi
# 6. Merge-Wache aus v2.10.4 als Übergangsmodul (hooks/uebergang/, fällt weg, sobald alle Repos ein Tor haben).
#    Gleicher Vorfilter wie v2.10.4: Text ohne Zitate/Maskierung, jedes „merge“ und jedes gh.
NACKT=$(printf '%s' "$CMD" | tr -d "\"'\\\\")
grep -qiE 'merge|(^|[^[:alnum:]_.-])gh([^[:alnum:]_.-]|$)' <<<"$NACKT" && { printf '%s' "$IN" | bash "$(dirname "${BASH_SOURCE[0]}")/uebergang/merge-wache.sh"; exit $?; }
exit 0
