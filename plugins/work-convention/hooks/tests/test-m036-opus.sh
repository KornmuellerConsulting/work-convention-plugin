#!/usr/bin/env bash
# Opus-Tests MIGRATE-036 (#52 gemeinsame Regeln ins Plugin, Operator saskia), geschrieben von der HQ (Opus) VOR dem Bau.
# Die Bau-Session implementiert dagegen und ändert diese Datei NICHT
# (Hash in .opus-tests/MIGRATE-036.sha256; `sha256sum -c .opus-tests/MIGRATE-036.sha256` muss grün sein).
# Lauf: bash plugins/work-convention/hooks/tests/test-m036-opus.sh   (Exit ≠ 0 bei einem Fehler; ohne Netz, bash 3.2 + BSD)
#
# Was diese Tests festlegen (verbindlich für den Bau):
# A) Tabelle Regel → Ort aus #52: jede Regel steht am Ort (alle genannten Orte) oder vollständig am Ausweich-Ort.
#    Suche: alle Muster in einem Fenster von 3 aufeinanderfolgenden Zeilen, Groß/klein egal.
#    Regelblock = Ausgabe des echten session-start.sh (Operator justin) in einem leeren Projekt, nicht der Quelltext.
#    Regel 6: jeder Rebase-Befehl in skills/fertig (git [-C <pfad>] rebase) steht höchstens 2 Zeilen neben „DIRTY“.
#    Regel 2: Ausweich-Ort nur fertig (security-reviewer bleibt laut test-p3-opus.sh K unverändert; HQ-Festlegung).
# B) Regelblock unter 1000 Zeichen für justin, patrick, saskia und ohne Operator (gemeinsames Budget mit #47).
# C) Operator saskia: plugin.json kennt ihn; Regelblock ohne Warnung und ohne Menschennamen/Platzhalter, nennt die HQ
#    über PR und Ticket und dass sie nie mergt; Healthcheck meldet „Operator gesetzt“ ohne Warnung (Option, Plugin-
#    Einstellung, .env); notify.sh sendet bei saskia weder ntfy noch Slack; /gelernt meldet bei saskia an die HQ.
# D) docs/EINRICHTEN.md hält die gemeinsamen Werte fest (Modell, Denkstufe, Modus, Rechte).
# E) context7 nur bedingt (K3): ohne dependencies in plugin.json übersprungen, sonst genau ein context7-Eintrag.
# F) Keine persönlichen Werte (Pfade mit Benutzernamen, E-Mails außer *.invalid/example, Session-IDs).
# G) Nicht dabei: keine Soll-Profil-/Angleich-Skripte; Healthcheck meldet Modell-Abweichungen weiter.
# shellcheck disable=SC2016  # Muster und Attrappen stehen absichtlich als Text in einfachen Anführungszeichen
set -uo pipefail
H="$(cd "$(dirname "$0")/.." && pwd)"; ROOT="$(cd "$H/.." && pwd)"; REPO="$(cd "$ROOT/../.." && pwd)"
F=0; T=0; U=0; TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
erwarte() { T=$((T + 1)); if [ "$2" = "$3" ]; then echo "✔ $1"; else echo "✘ $1 (erwartet $2, bekommen $3)"; F=$((F + 1)); fi; }
uebersprungen() { U=$((U + 1)); echo "⊘ $1 (übersprungen: $2)"; }
janein() { if "$@"; then echo ja; else echo nein; fi; }
command -v jq >/dev/null || { echo "✘ jq fehlt"; exit 1; }
# nah <datei> <ERE in Kleinbuchstaben> …: alle Muster in einem Fenster von 3 aufeinanderfolgenden Zeilen
nah() { local f="$1"; shift; [ -f "$f" ] || return 1
  NAH_MUSTER=$(printf '%s\n' "$@") awk 'BEGIN { m = split(ENVIRON["NAH_MUSTER"], p, "\n"); while (m > 0 && p[m] == "") m-- }
    { z[NR] = tolower($0) }
    END { for (i = 1; i <= NR; i++) { t = z[i]; for (k = 1; k < 3 && i + k <= NR; k++) t = t " " z[i + k]
            ok = 1; for (j = 1; j <= m; j++) if (t !~ p[j]) { ok = 0; break }; if (ok) exit 0 }
          exit 1 }' "$f"; }
zeile() { local f="$1"; shift; [ -f "$f" ] || return 1   # alle Muster in derselben Zeile
  NAH_MUSTER=$(printf '%s\n' "$@") awk 'BEGIN { m = split(ENVIRON["NAH_MUSTER"], p, "\n"); while (m > 0 && p[m] == "") m-- }
    { t = tolower($0); ok = 1; for (j = 1; j <= m; j++) if (t !~ p[j]) { ok = 0; break }; if (ok) { f = 1; exit } }
    END { exit !f }' "$f"; }

S="$ROOT/skills"; AG="$ROOT/agents"; PJ="$ROOT/.claude-plugin/plugin.json"
# regelblock <operator> [env-Datei-Inhalt]: echter Hook-Lauf in einem leeren Projekt; stdout → Ausgabe, stderr → $TMP/rb.err
regelblock() { local d="$TMP/rb"; rm -rf "$d"; mkdir -p "$d/p" "$d/h" "$d/daten"; git -C "$d/p" init -q
  [ -n "${2:-}" ] && printf '%s\n' "$2" > "$d/p/.env"
  printf '{"cwd":"%s","source":"startup","session_id":"s-rb"}' "$d/p" \
    | (cd "$d/p" && env -i HOME="$d/h" PATH="$PATH" CLAUDE_PROJECT_DIR="$d/p" CLAUDE_PLUGIN_ROOT="$ROOT" CLAUDE_PLUGIN_DATA="$d/daten" \
         CLAUDE_PLUGIN_OPTION_OPERATOR="$1" bash "$H/session-start.sh") 2>"$TMP/rb.err"; }
RB="$TMP/rb-justin.txt"; regelblock justin > "$RB"

# ---------- A) Tabelle Regel → Ort ----------
ort() { case "$1" in RB) echo "$RB" ;; HQ) echo "$S/hq/SKILL.md" ;; FE) echo "$S/fertig/SKILL.md" ;; AU) echo "$S/aufraeumen/SKILL.md" ;;
  LB) echo "$S/lagebild/SKILL.md" ;; TI) echo "$S/ticket/SKILL.md" ;; GE) echo "$S/gelernt/SKILL.md" ;; BU) echo "$AG/builder.md" ;;
  DE) echo "$AG/debugger.md" ;; AB) echo "$AG/abnahme.md" ;; SR) echo "$AG/security-reviewer.md" ;; esac; }
alle_orte() { local o="$1" x; shift; for x in $o; do nah "$(ort "$x")" "$@" || return 1; done; return 0; }
# am_ort <nr> "<Orte>" "<Ausweich-Orte>|-" <Muster …>: alle Orte, sonst alle Ausweich-Orte
am_ort() { local nr="$1" o="$2" a="$3"; shift 3
  if alle_orte "$o" "$@" || { [ "$a" != - ] && alle_orte "$a" "$@"; }; then erwarte "A Regel $nr am Ort ($o${a#-}${a:+ })" ja ja
  else erwarte "A Regel $nr am Ort ($o; Ausweich: $a)" ja nein; fi; }
am_ort 1 RB "HQ BU" 'live' 'zugang|zustand'
am_ort 2 RB FE 'geheimnis' 'chat'
am_ort 3 RB "BU FE" '(^|[^a-z])git([^a-z]|$)' '(^|[ `(])-c[ `<]' 'push' 'branch'
am_ort 4 RB HQ '(^|[^a-z])enge?([^a-z]|$)' 'frage' 'option'
am_ort 5 FE - 'zeile für zeile' 'auftrag'
FE="$S/fertig/SKILL.md"
rebase_dirty() { awk '{ z[NR] = tolower($0) } END { n = 0
    for (i = 1; i <= NR; i++) if (z[i] ~ /git([[:space:]]+-c[[:space:]]+[^[:space:]]+)?[[:space:]]+rebase([[:space:]]|$)/) { n++; ok = 0
        for (k = i - 2; k <= i + 2; k++) if (k >= 1 && k <= NR && z[k] ~ /dirty/) ok = 1
        if (!ok) exit 1 }
    exit (n > 0 ? 0 : 2) }' "$FE"; }
erwarte "A Regel 6 fertig: jeder Rebase-Befehl nur bei DIRTY (bisher Z. 19 git rebase origin/main)" ja "$(janein rebase_dirty)"
erwarte "A Regel 6 fertig: Rebase nur, wenn GitHub DIRTY meldet" ja "$(janein nah "$FE" 'rebase' 'nur' 'dirty')"
am_ort 7 FE - 'gh pr edit' 'push'
am_ort 8 FE - 'merge-tree' 'no-commit' 'worktree'
am_ort 9 FE - 'feature' 'bedien'
am_ort 10 HQ - 'haupt-?checkout' 'branch' 'detach'
am_ort 11 HQ - '5 ?min' 'freigabe' 'meld'
am_ort 12 HQ - 'sichtbar' 'session' 'strang|stränge'
am_ort 13 HQ - 'rechner' 'meldeweg'
am_ort 14 "HQ BU" - 'uhrzeit' '(^|[^a-z])date([^a-z]|$)' 'schätz'
am_ort 15 AU - 'eigene' 'worktree' 'entfern|lösch'
am_ort 16 LB - 'origin/main' '48 ?(h|stunden)' 'kommentar'
am_ort 17 TI - 'git log --grep' 'gemergt|merge'
am_ort 18 BU - 'umbenenn' 'ordner|pfad' 'präfix'

# ---------- B) Regelblock-Budget (gemeinsam mit #47) ----------
for op in justin patrick saskia ""; do
  n=$(regelblock "$op" | jq -Rs length)
  erwarte "B Regelblock (Operator ${op:-ohne}) unter 1000 Zeichen" ja "$(janein [ "$n" -lt 1000 ])"
  [ "$n" -lt 1000 ] || echo "   gemessen: $n Zeichen"
  erwarte "B Regelblock (Operator ${op:-ohne}) geladen (> 300 Zeichen)" ja "$(janein [ "$n" -gt 300 ])"
done

# ---------- C) Operator saskia ----------
op_optionen() { jq -e '.userConfig.operator.options as $o | ["justin", "patrick", "saskia"] | all(. as $x | $o | index($x) != null)' "$PJ" >/dev/null 2>&1; }
erwarte "C plugin.json: operator kennt justin, patrick, saskia" ja "$(janein op_optionen)"
RBS="$TMP/rb-saskia.txt"; regelblock saskia > "$RBS"
erwarte "C Regelblock saskia: keine Warnung auf stderr" "" "$(cat "$TMP/rb.err")"
erwarte "C Regelblock saskia: kein ⚠/❌" 0 "$(grep -cE '⚠|❌' "$RBS")"
erwarte "C Regelblock saskia: kein Mensch, kein Platzhalter" 0 "$(grep -ciE 'justin|patrick|<mensch>|<partner>' "$RBS")"
erwarte "C Regelblock saskia: Ansprechpartner HQ über PR und Ticket" ja "$(janein nah "$RBS" '(^|[^a-z])hq([^a-z]|$)' '(^|[^a-z])pr([^a-z]|$)' 'ticket')"
erwarte "C Regelblock saskia: sie mergt nie (in einer Zeile)" ja "$(janein zeile "$RBS" 'merg' '(^|[^a-z])(nie|nicht|kein)([^a-z]|$)')"
regelblock "" 'CURRENT_OPERATOR="saskia"' > "$TMP/rb-env.txt"
erwarte "C Regelblock saskia über .env: kein Mensch, kein Platzhalter" 0 "$(grep -ciE 'justin|patrick|<mensch>|<partner>' "$TMP/rb-env.txt")"
erwarte "C Kontrolle: Regelblock justin nennt Justin" ja "$(janein grep -q 'Justin' "$RB")"
erwarte "C Kontrolle: Regelblock ohne Operator bleibt bei <Mensch>" ja "$(janein grep -qF '<Mensch>' <(regelblock ""))"

# Healthcheck mit Attrappen (kein Netz, kein Schlüsselbund)
BIN="$TMP/bin"; HH="$TMP/hhome"; APP="$TMP/app"; mkdir -p "$BIN" "$HH/.claude" "$APP"
REALGIT=$(command -v git)
printf '#!/usr/bin/env bash\n[ "${1:-}" = --exec-path ] && { echo "%s/kein-git-exec"; exit 0; }\nexec "%s" "$@"\n' "$TMP" "$REALGIT" > "$BIN/git"
printf '#!/usr/bin/env bash\nexit 1\n' > "$BIN/gh"
printf '#!/usr/bin/env bash\nexit 0\n' > "$BIN/security"
printf '#!/usr/bin/env bash\n[ "${1:-}" = --version ] && echo "2.1.400 (Claude Code)"\nexit 0\n' > "$BIN/claude"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "%s/curl.log"\necho 200\nexit 0\n' "$TMP" > "$BIN/curl"
chmod +x "$BIN"/*
git -C "$APP" init -q
hc() { # hc <settings.json-Inhalt> <.env-Inhalt|-> [VAR=wert …] → Ausgabe in $TMP/hc.out
  local s="$1" e="$2"; shift 2; printf '%s' "$s" > "$HH/.claude/settings.json"; rm -f "$APP/.env"; [ "$e" = - ] || printf '%s\n' "$e" > "$APP/.env"
  (cd "$APP" && env -i HOME="$HH" PATH="$BIN:$PATH" CLAUDE_PLUGIN_DATA="$TMP/hdaten" "$@" bash "$ROOT/scripts/healthcheck.sh") > "$TMP/hc.out" 2>&1 </dev/null; }
op_warnung() { grep -E '⚠|❌' "$TMP/hc.out" | grep -ciE 'operator|saskia'; }
op_ok() { if grep -qi 'operator' <<<"$(grep -E '✅' "$TMP/hc.out")"; then echo ja; else echo nein; fi; }
hc '{"model":"sonnet","pluginConfigs":{"work-convention@kornmueller-empire":{"options":{"operator":"saskia"}}}}' -
erwarte "C Healthcheck saskia (Plugin-Einstellung): Operator ok, keine Warnung" "ja 0" "$(op_ok) $(op_warnung)"
hc '{"model":"sonnet"}' - CLAUDE_PLUGIN_OPTION_OPERATOR=saskia
erwarte "C Healthcheck saskia (Option): Operator ok, keine Warnung" "ja 0" "$(op_ok) $(op_warnung)"
hc '{"model":"sonnet"}' 'CURRENT_OPERATOR="saskia"'
erwarte "C Healthcheck saskia (.env): Operator ok, keine Warnung" "ja 0" "$(op_ok) $(op_warnung)"
hc '{"model":"sonnet"}' 'CURRENT_OPERATOR="niemand"'
erwarte "C Kontrolle: Healthcheck ohne gültigen Operator warnt" ja "$(janein [ "$(op_warnung)" -ge 1 ])"
hc '{"model":"opus"}' -
erwarte "G Healthcheck meldet Modell-Abweichung weiter (model opus)" ja "$(janein grep -qE '⚠.*(Modell|model)' "$TMP/hc.out")"

# notify.sh: bei saskia weder ntfy noch Slack (curl-Attrappe zählt Aufrufe)
SBT="xox""b-1234567890-$(printf 'e%.0s' $(seq 24))"
notify() { # notify <severity> [VAR=wert …] → Zahl der curl-Aufrufe
  local sev="$1"; shift; rm -f "$TMP/curl.log"; rm -rf "$APP/.claude"
  (cd "$APP" && env -i HOME="$HH" PATH="$BIN:$PATH" CLAUDE_PROJECT_DIR="$APP" CLAUDE_PLUGIN_ROOT="$ROOT" CLAUDE_PLUGIN_DATA="$TMP/ndaten" \
     CLAUDE_PLUGIN_OPTION_NTFY_TOPIC_JUSTIN=topic-test-j CLAUDE_PLUGIN_OPTION_NTFY_TOPIC_PATRICK=topic-test-p \
     CLAUDE_PLUGIN_OPTION_SLACK_BOT_TOKEN="$SBT" CLAUDE_PLUGIN_OPTION_SLACK_KANAL=C0TEST \
     "$@" bash "$ROOT/scripts/notify.sh" "$sev" "Betreff-Test" "Text" --no-rate-limit) >/dev/null 2>&1 </dev/null
  if [ -f "$TMP/curl.log" ]; then grep -c . "$TMP/curl.log"; else echo 0; fi; }
rm -f "$APP/.env"
for sev in blocker warten; do
  erwarte "C notify $sev bei saskia (Option): kein ntfy, kein Slack" 0 "$(notify "$sev" CLAUDE_PLUGIN_OPTION_OPERATOR=saskia)"
done
printf 'CURRENT_OPERATOR="saskia"\n' > "$APP/.env"
erwarte "C notify blocker bei saskia (.env): kein ntfy, kein Slack" 0 "$(notify blocker)"
erwarte "C notify warten bei saskia (.env): kein ntfy, kein Slack" 0 "$(notify warten)"
rm -f "$APP/.env"
erwarte "C Kontrolle: notify blocker bei justin sendet" ja "$(janein [ "$(notify blocker CLAUDE_PLUGIN_OPTION_OPERATOR=justin)" -ge 1 ])"
erwarte "C /gelernt: bei saskia Meldung an die HQ statt eigenem Plugin-PR" ja "$(janein nah "$S/gelernt/SKILL.md" 'saskia' '(^|[^a-z])hq([^a-z]|$)')"

# ---------- D) docs/EINRICHTEN.md ----------
EI="$REPO/docs/EINRICHTEN.md"
erwarte "D docs/EINRICHTEN.md vorhanden" ja "$(janein [ -f "$EI" ])"
for w in 'modell|model' 'denkstufe|effort' 'modus|permission' 'rechte|permission'; do
  erwarte "D EINRICHTEN.md nennt ${w%%|*}" ja "$(janein grep -qsiE "$w" "$EI")"
done

# ---------- E) context7 nur bedingt (K3) ----------
if jq -e '.dependencies' "$PJ" >/dev/null 2>&1; then
  erwarte "E dependencies: genau ein context7-Eintrag" 1 "$(jq '[.dependencies | .. | strings | select(test("context7"))] | length' "$PJ")"
  erwarte "E plugin.json gültig" 0 "$(jq -e . "$PJ" >/dev/null 2>&1; echo $?)"
else
  uebersprungen "E context7 über dependencies" "bedingt (#46 K5): plugin.json ohne dependencies"
fi

# ---------- F) keine persönlichen Werte ----------
PERS=$(grep -rnIE '/(Users|home)/[A-Za-z0-9._-]+|[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}|local_[0-9a-f]{8}-[0-9a-f]{4}-' \
  "$REPO/plugins" "$REPO/docs" "$REPO/templates" "$REPO/.claude-plugin" "$REPO"/*.md 2>/dev/null \
  | grep -v '/hooks/tests/' \
  | grep -vE '/Users/beispiel|/home/\.claude|/home/runner|@example\.(invalid|com|org)|@[A-Za-z0-9.-]+\.invalid|git@github\.com|%s@github\.com|noreply@|@anthropic\.com|users\.noreply\.github\.com' \
  | grep -vE '@(types|anthropic-ai|playwright|supabase|vercel|tanstack|testing-library)/' )
erwarte "F keine persönlichen Werte (Pfade mit Benutzernamen, E-Mails, Session-IDs)" "" "$PERS"

# ---------- G) Nicht dabei ----------
erwarte "G kein Soll-Profil- oder Angleich-Skript" "" "$(find "$REPO/plugins" "$REPO/scripts" -type f \( -iname '*angleich*' -o -iname '*soll*profil*' \) 2>/dev/null)"

echo "Opus-Tests #52: $((T - F))/$T grün$([ "$U" -gt 0 ] && echo ", $U übersprungen")"
[ "$F" -eq 0 ]
