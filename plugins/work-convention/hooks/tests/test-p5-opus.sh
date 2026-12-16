#!/usr/bin/env bash
# Opus-Tests MIGRATE-033 (v4 P5: Vor-Tor, Sammel-Branch, Tor ohne Abbruch), geschrieben von der HQ (Opus) VOR dem Bau.
# Die Bau-Session implementiert dagegen und ändert diese Datei NICHT
# (Hash in .opus-tests/MIGRATE-033.sha256; `sha256sum -c .opus-tests/MIGRATE-033.sha256` muss grün sein).
# Lauf: bash plugins/work-convention/hooks/tests/test-p5-opus.sh  (Exit ≠ 0 bei einem Fehler)
# Ohne Netz, ohne echte Tokens: gh, gitleaks und claude sind Attrappen vorn im PATH, alle Repos sind lokale Fixtures.
# Braucht git, jq, ruby (YAML), python3 (Mutationen). Läuft mit bash 3.2/BSD (macOS) und auf ubuntu.
#
# Schnittstelle, die diese Tests festlegen:
# V) plugins/work-convention/scripts/vor-tor.sh – läuft im Repo-Wurzelordner (cwd), nur deterministisch, ohne Modell,
#    führt keine Tests aus. Eingaben: Env BASE_REF (Standard origin/main), PR_BODY und PR_TITLE (fehlen sie: gh pr view).
#    Exit 0 = bereit, sonst ≠ 0. Rot bei:
#    - Arbeitsbaum nicht sauber (git status --porcelain);
#    - PR-Text ohne Abschnitt „Akzeptanzkriterien“, „Getestet“ oder „Nicht getestet“ mit Inhalt (## oder ###);
#    - einer Kriterien-ID (Zeile „- **K<n>“ oder „- K<n>“ unter Akzeptanzkriterien), die im Abschnitt Getestet fehlt;
#    - Beleg-Stand: kein „Stand <sha>“ (auch „Stand: <sha>“, 7–40 Hex) im PR-Text, oder einer, der nicht Präfix von HEAD ist;
#    - gitleaks findet ein Geheimnis in irgendeinem Commit von merge-base(BASE_REF, HEAD)..HEAD (auch Zwischen-Commits);
#    - Opus-Dateien (hooks/tests/test-*-opus.sh, .opus-tests/*, hooks/tests/test-runner.sh) im HEAD nicht byte-gleich
#      mit dem Tag opus-tests/<TICKET> (TICKET = „(PREFIX-NNN)“ aus PR_TITLE); Opus-Dateien früherer Tickets zusätzlich
#      byte-gleich mit der Basis; ohne passenden Tag alle byte-gleich mit der Basis; eine Opus-Datei nur im HEAD = rot.
# S) .github/abnahme/stufe1.sh – Env wie heute plus PR_TITLE. Ticket-Text nur über gh (graphql mit
#    issue{number body author{login} lastEditedAt userContentEdits{nodes{editor{login}}}}, Issue-Nummer als
#    „-F number=N“ oder „number: N“ im Query; REST repos/…/issues/N und gh issue view liefert die Attrappe auch).
#    - pruefen: zusätzlich rot bei fehlendem „Closes #N“, ungültiger Fassung (Autor nicht JustinGoermez oder eine
#      Bearbeitung von jemand anderem), abweichenden Kriterien-IDs (Ticket vs. PR-Text, Abschnitt Akzeptanzkriterien),
#      Opus-Dateien nicht byte-gleich wie in V (Tag aus dem Checkout). Schreibt nach $GITHUB_OUTPUT zusätzlich
#      sec_turns und minuten; turns = sec_turns = 30/45/60 und minuten = 30/45/60 bei ≤10 / ≤25 / >25 Dateien (Klasse code/tor).
#    - vorbereiten: legt .abnahme/ticket.md mit dem Ticket-Text der gültigen Fassung an, sonst keine.
#    - gh nie schreibend (kein -X POST/PUT/PATCH/DELETE, keine mutation, kein pr/issue edit|comment|merge).
# P) .github/abnahme/pruefer.sh <claude-Argumente…> – ein Prüfer-Lauf in EINEM Schritt (Prompt in Env PROMPT).
#    Ruft `claude` aus PATH mit genau diesen Argumenten auf (zusätzlich -p/--print/--output-format json/Prompt erlaubt),
#    Token nur über die Umgebung. Rate-Limit (Exit ≠ 0, Ausgabe enthält rate_limit oder 429) oder Zeitlimit (Exit 124):
#    genau eine Wiederholung mit denselben Argumenten (Pause aus Env PRUEFER_PAUSE, Test: 0). Scheitert auch die:
#    „abgebrochen=ja“ nach $GITHUB_OUTPUT und „abgebrochen“ in $GITHUB_STEP_SUMMARY. Andere Fehler: keine Wiederholung.
#    Erfolg: structured_output (JSON) nach $GITHUB_OUTPUT, total_cost_usd und num_turns mit Werten in $GITHUB_STEP_SUMMARY.
#    Portabel (macOS ohne GNU timeout).
# W) Workflows: abnahme.yml nur noch Prüf-Jobs stufe1/security/pruefung/urteil mit Concurrency auf Workflow-Ebene,
#    Gruppe je PR, cancel-in-progress false; freigabe und Endjob abnahme in .github/workflows/freigabe.yml (eigene Gruppe,
#    cancel-in-progress true, Auslöser nur pull_request_target [main] oder workflow_run); hook-tests.yml Gruppe je PR/Ref,
#    cancel false, pull_request auch gegen sammel/**, ein Job ruft vor-tor.sh aus origin/main auf; security/pruefung
#    über pruefer.sh, timeout-minutes und Turns aus den stufe1-Ausgaben; angriffstest.sh erkennt Aufweichungen von freigabe.yml.
# D) Doku/Skills: MERGE_TOR.md (Ruleset sammel/* mit hook-tests, Tag-Ruleset opus-tests/*), fertig ohne „sobald 5
#    Änderungen“, fertig+hq bündeln nach Zusammengehörigkeit, jeder Merge-Befehl in Skills mit --match-head-commit,
#    MODEL_ROUTING-Kanarien (und fertig/hq) ohne Schattenprüfer, Kanarien mit „rote Tor-Runden“, „Tor-Kosten“ in healthcheck/verbrauch-tagebuch.
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
H="$(cd "$(dirname "$0")/.." && pwd)"; ROOT="$(cd "$H/.." && pwd)"; REPO="$(cd "$ROOT/../.." && pwd)"
F=0; T=0; TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
erwarte() { T=$((T + 1)); if [ "$2" = "$3" ]; then echo "✔ $1"; else echo "✘ $1 (erwartet $2, bekommen $3)"; F=$((F + 1)); fi; }
for w in git jq ruby python3 shasum; do command -v "$w" >/dev/null || { echo "✘ $w fehlt"; exit 1; }; done
WF="$REPO/.github/workflows"; AB="$REPO/.github/abnahme"; VT="$ROOT/scripts/vor-tor.sh"
FAKE="$TMP/fake"; FB="$TMP/bin"; mkdir -p "$FAKE" "$FB"
g() { local d="$1"; shift; git -C "$d" -c user.name=Test -c user.email=test@example.invalid -c core.hooksPath=/dev/null \
  -c commit.gpgsign=false -c tag.gpgsign=false -c init.defaultBranch=main "$@"; }

# ---------- Attrappen ----------
cat > "$FB/gh" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FAKE/gh.log"
q=""; prev=""
for a in "$@"; do case "$prev" in -q|--jq) q="$a" ;; esac; case "$a" in --jq=*) q="${a#--jq=}" ;; esac; prev="$a"; done
all="$*"; out=""
case "$all" in
  *check-runs*) out=$(cat "$FAKE/checks.json") ;;
  *graphql*) n=$(printf '%s' "$all" | grep -oE 'number[^0-9a-z]{0,4}[0-9]+' | grep -oE '[0-9]+$' | head -1)
             [ -n "$n" ] && [ -f "$FAKE/gql-$n.json" ] && out=$(cat "$FAKE/gql-$n.json") ;;
  *"issue view"*) n=$(printf '%s' "$all" | sed -E 's/.*issue view #?([0-9]+).*/\1/')
                  [ -f "$FAKE/view-$n.json" ] && out=$(cat "$FAKE/view-$n.json") ;;
  *issues/[0-9]*) n=$(printf '%s' "$all" | grep -oE 'issues/[0-9]+' | head -1 | cut -d/ -f2)
                  case "$all" in *issues/"$n"/*) out='[]' ;; *) [ -f "$FAKE/rest-$n.json" ] && out=$(cat "$FAKE/rest-$n.json") ;; esac ;;
esac
[ -n "$out" ] || exit 0
if [ -n "$q" ]; then printf '%s\n' "$out" | jq -r "$q"; else printf '%s\n' "$out"; fi
SH
cat > "$FB/gitleaks" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FAKE/gitleaks.log"
m='ghp_[A-Za-z0-9]{36}'; r=""; ng=0; prev=""
for a in "$@"; do case "$prev" in --log-opts) r="$a" ;; esac
  case "$a" in --log-opts=*) r="${a#--log-opts=}" ;; --no-git|dir|directory|protect) ng=1 ;; esac; prev="$a"; done
if [ "$ng" = 1 ]; then grep -rqE "$m" --exclude-dir=.git . && exit 1; exit 0; fi
# shellcheck disable=SC2086  # Bereich wie gitleaks an git log weiterreichen
git log -p $r 2>/dev/null | grep -E '^\+' | grep -cE "$m" >/dev/null && exit 1   # wie gitleaks: nur hinzugefügte Zeilen
exit 0
SH
cat > "$FB/claude" <<'SH'
#!/usr/bin/env bash
[ -t 0 ] || cat >/dev/null
n=$(( $(cat "$FAKE/claude.n" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$FAKE/claude.n"
{ echo "--- Aufruf $n token=${CLAUDE_CODE_OAUTH_TOKEN:+gesetzt}"; for a in "$@"; do printf '%s\n' "$a"; done; } >> "$FAKE/claude.args"
case "$(sed -n "${n}p" "$FAKE/claude.plan")" in
  ok)   echo '{"type":"result","subtype":"success","is_error":false,"num_turns":7,"total_cost_usd":1.2345,"result":"fertig","structured_output":{"ampel":"gruen","befunde":[],"unbehebbar":false}}' ;;
  rate) echo '{"type":"result","subtype":"error_during_execution","is_error":true,"num_turns":1,"total_cost_usd":0.01,"result":"API Error: 429 {\"type\":\"error\",\"error\":{\"type\":\"rate_limit_error\",\"message\":\"Rate limit reached\"}}"}'
        echo 'API Error: 429 rate_limit_error' >&2; exit 1 ;;
  zeit) exit 124 ;;
  *)    echo '{"type":"result","subtype":"error_during_execution","is_error":true,"result":"Invalid API key"}'; exit 1 ;;
esac
SH
chmod +x "$FB/gh" "$FB/gitleaks" "$FB/claude"
printf '%s\n' '{"check_runs":[{"name":"hook-tests","status":"completed","conclusion":"success"}]}' > "$FAKE/checks.json"
TBODY=$(printf '> Gültige Fassung (Test).\n\n## Ziel\nAttrappe.\n\n## Akzeptanzkriterien\n- **K1:** Eins\n- **K2:** Zwei\n')
issue() {   # $1 Nummer, $2 Autor, $3 Bearbeiter (leer = nie bearbeitet)
  local ed='[]' le=null
  [ -n "$3" ] && { ed=$(jq -nc --arg a "$2" --arg b "$3" '[{editor:{login:$a}},{editor:{login:$b}}]'); le='"2026-12-16T10:00:00Z"'; }
  jq -n --argjson n "$1" --arg a "$2" --arg b "$TBODY" --argjson ed "$ed" --argjson le "$le" \
    '{data:{repository:{issue:{number:$n,title:"Ticket",body:$b,author:{login:$a},createdAt:"2026-12-16T09:00:00Z",lastEditedAt:$le,
      editor:(if ($ed|length)>0 then $ed[-1].editor else null end),userContentEdits:{totalCount:($ed|length),nodes:$ed}}}}}' > "$FAKE/gql-$1.json"
  jq -n --argjson n "$1" --arg a "$2" --arg b "$TBODY" '{number:$n,title:"Ticket",body:$b,user:{login:$a},author_association:"OWNER"}' > "$FAKE/rest-$1.json"
  jq -n --argjson n "$1" --arg a "$2" --arg b "$TBODY" '{number:$n,title:"Ticket",body:$b,author:{login:$a}}' > "$FAKE/view-$1.json"
}
issue 49 JustinGoermez ""; issue 50 fremd-konto ""; issue 51 JustinGoermez fremd-konto
koerper() {   # $1 Closes-Zeile, $2 Stand-SHA (leer = keiner), $3 Kriterien-IDs, $4 IDs unter Getestet
  local k; printf '%s\n\n## Akzeptanzkriterien\n' "$1"
  for k in $3; do printf -- '- **%s:** Kriterium %s\n' "$k" "$k"; done
  printf '\n## Getestet\n'
  for k in $4; do printf -- '- %s: Test grün%s\n' "$k" "${2:+ (Stand $2)}"; done
  printf '\n## Nicht getestet\n- Live-Lauf auf GitHub\n'
}

# ---------- Git-Fixture: origin (bare), Arbeitsklon w, später CI-Klon ----------
O="$TMP/origin.git"; WK="$TMP/w"; CI="$TMP/ci"
git init -q --bare "$O"; git -C "$O" symbolic-ref HEAD refs/heads/main; git init -q "$WK"; g "$WK" checkout -q -b main
TD="plugins/work-convention/hooks/tests"; mkdir -p "$WK/$TD" "$WK/.opus-tests" "$WK/plugins/work-convention/scripts"
cp -R "$REPO/.github" "$WK/.github"
printf '#!/usr/bin/env bash\necho "— Opus-Tests MIGRATE-028"\n' > "$WK/$TD/test-runner.sh"
printf '#!/usr/bin/env bash\necho p1\n' > "$WK/$TD/test-p1-opus.sh"
printf 'echo a\n' > "$WK/plugins/work-convention/scripts/a.sh"; printf 'x\n' > "$WK/README.md"
(cd "$WK" && shasum -a 256 "$TD/test-p1-opus.sh" > .opus-tests/MIGRATE-028.sha256)
g "$WK" add -A; g "$WK" commit -qm "chore(MIGRATE-001): Basis"; g "$WK" remote add origin "$O"; g "$WK" push -q origin main
BASE=$(g "$WK" rev-parse HEAD)
g "$WK" checkout -q -b feat/MIGRATE-099-x
printf '#!/usr/bin/env bash\necho p9\n' > "$WK/$TD/test-p9-opus.sh"
(cd "$WK" && shasum -a 256 "$TD/test-p9-opus.sh" > .opus-tests/MIGRATE-099.sha256)
printf 'echo "— Opus-Tests MIGRATE-099"\n' >> "$WK/$TD/test-runner.sh"
g "$WK" add -A; g "$WK" commit -qm "test(MIGRATE-099): Opus-Tests"; g "$WK" tag opus-tests/MIGRATE-099; g "$WK" push -q origin opus-tests/MIGRATE-099
printf 'echo neu\n' > "$WK/plugins/work-convention/scripts/neu.sh"; g "$WK" add -A; g "$WK" commit -qm "feat(MIGRATE-099): Bau"
OK=$(g "$WK" rev-parse HEAD); g "$WK" push -q origin HEAD:feat/MIGRATE-099-x
variante() {   # $1 Name, $2 Funktion, die im Arbeitsklon ändert → gibt den neuen HEAD aus
  g "$WK" checkout -q -B "v-$1" "$OK" && (cd "$WK" && "$2") && g "$WK" add -A && g "$WK" commit -qm "feat(MIGRATE-099): $1" && g "$WK" rev-parse HEAD; }
m_opus()   { printf 'echo geaendert\n' >> "$TD/test-p9-opus.sh"; shasum -a 256 "$TD/test-p9-opus.sh" > .opus-tests/MIGRATE-099.sha256; }
m_runner() { printf 'true\n' >> "$TD/test-runner.sh"; }
m_frueh()  { printf 'echo geaendert\n' >> "$TD/test-p1-opus.sh"; shasum -a 256 "$TD/test-p1-opus.sh" > .opus-tests/MIGRATE-028.sha256; }
m_neu()    { printf '#!/usr/bin/env bash\necho p8\n' > "$TD/test-p8-opus.sh"; }
m_klein()  { printf 'echo klein\n' >> plugins/work-convention/scripts/neu.sh; }
z=$(printf 'Ab1%.0s' 1 2 3 4 5 6 7 8 9 10 11 12); GEHEIM="gh""p_$z"
m_geheim() { printf 'wert=%s\n' "$GEHEIM" > plugins/work-convention/scripts/geheim.txt; }
V_OPUS=$(variante opus m_opus); V_RUNNER=$(variante runner m_runner); V_FRUEH=$(variante frueh m_frueh)
V_NEU=$(variante neu m_neu); V_ALT=$(variante alt m_klein)
g "$WK" checkout -q -B v-geheim "$OK"; (cd "$WK" && m_geheim); g "$WK" add -A; g "$WK" commit -qm "feat(MIGRATE-099): Zwischenstand"
g "$WK" rm -q plugins/work-convention/scripts/geheim.txt; g "$WK" commit -qm "feat(MIGRATE-099): aufgeräumt"; V_GEHEIM=$(g "$WK" rev-parse HEAD)
extra() { local i=1; mkdir -p "$WK/plugins/work-convention/skills/x"; while [ "$i" -le "$1" ]; do printf 'x%s\n' "$i" > "$WK/plugins/work-convention/skills/x/f$i.md"; i=$((i + 1)); done; }
staffel() { g "$WK" checkout -q -B "v-n$1" "$OK"; extra "$(($1 - 4))"; g "$WK" add -A; g "$WK" commit -qm "feat(MIGRATE-099): $1 Dateien"; g "$WK" rev-parse HEAD; }
N10=$(staffel 10); N11=$(staffel 11); N25=$(staffel 25); N26=$(staffel 26)

# ---------- V) vor-tor.sh ----------
echo "— V vor-tor.sh"
erwarte "V vor-tor.sh vorhanden, Syntax ok" 0 "$([ -f "$VT" ] && bash -n "$VT" 2>/dev/null; echo $?)"
vt() {   # $1 Commit, $2 PR-Text, $3 PR-Titel → Exit-Code
  g "$WK" checkout -q "$1" 2>/dev/null; : > "$FAKE/gitleaks.log"
  (cd "$WK" && env PATH="$FB:$PATH" FAKE="$FAKE" BASE_REF=origin/main PR_BODY="$2" PR_TITLE="$3" GH_TOKEN=attrappe \
     bash "$VT" >"$TMP/vt.log" 2>&1 </dev/null); echo $?; }
TI="feat(MIGRATE-099): Bau"; CL="Closes #49"
erwarte "V bereit: alles in Ordnung → Exit 0" 0 "$(vt "$OK" "$(koerper "$CL" "$OK" "K1 K2" "K1 K2")" "$TI")"
erwarte "V gitleaks über den Branch aufgerufen" ja "$([ -s "$FAKE/gitleaks.log" ] && echo ja || echo nein)"
erwarte "V bereit: Kurz-SHA (7) als Stand reicht" 0 "$(vt "$OK" "$(koerper "$CL" "$(printf '%s' "$OK" | cut -c1-7)" "K1 K2" "K1 K2")" "$TI")"
nz() { [ "$1" != 0 ] && echo rot || echo gruen; }
erwarte "V PR ohne Abschnitt Getestet → rot" rot "$(nz "$(vt "$OK" "$(printf '%s\n\n## Akzeptanzkriterien\n- **K1:** a\n\n## Nicht getestet\n- x (Stand %s)\n' "$CL" "$OK")" "$TI")")"
erwarte "V Kriterium K2 ohne Test/Beleg → rot" rot "$(nz "$(vt "$OK" "$(koerper "$CL" "$OK" "K1 K2" "K1")" "$TI")")"
erwarte "V PR ohne Beleg-Stand → rot" rot "$(nz "$(vt "$OK" "$(koerper "$CL" "" "K1 K2" "K1 K2")" "$TI")")"
erwarte "V Beleg zu altem HEAD → rot" rot "$(nz "$(vt "$V_ALT" "$(koerper "$CL" "$OK" "K1 K2" "K1 K2")" "$TI")")"
g "$WK" checkout -q "$OK"; printf 'schmutz\n' >> "$WK/README.md"
erwarte "V schmutziger Arbeitsbaum → rot" rot "$(nz "$(cd "$WK" && env PATH="$FB:$PATH" FAKE="$FAKE" BASE_REF=origin/main PR_BODY="$(koerper "$CL" "$OK" "K1 K2" "K1 K2")" PR_TITLE="$TI" bash "$VT" >/dev/null 2>&1 </dev/null; echo $?)")"
g "$WK" checkout -q -- README.md
erwarte "V Test-Geheimnis in Zwischen-Commit → rot" rot "$(nz "$(vt "$V_GEHEIM" "$(koerper "$CL" "$V_GEHEIM" "K1 K2" "K1 K2")" "$TI")")"
erwarte "V Opus-Test samt .sha256 geändert → rot" rot "$(nz "$(vt "$V_OPUS" "$(koerper "$CL" "$V_OPUS" "K1 K2" "K1 K2")" "$TI")")"
erwarte "V test-runner.sh geändert → rot" rot "$(nz "$(vt "$V_RUNNER" "$(koerper "$CL" "$V_RUNNER" "K1 K2" "K1 K2")" "$TI")")"
erwarte "V Opus-Test eines früheren Tickets geändert → rot" rot "$(nz "$(vt "$V_FRUEH" "$(koerper "$CL" "$V_FRUEH" "K1 K2" "K1 K2")" "$TI")")"
erwarte "V neue Opus-Datei außerhalb des Tags → rot" rot "$(nz "$(vt "$V_NEU" "$(koerper "$CL" "$V_NEU" "K1 K2" "K1 K2")" "$TI")")"
erwarte "V fremdes Ticket im Titel (kein passender Tag) → rot" rot "$(nz "$(vt "$OK" "$(koerper "$CL" "$OK" "K1 K2" "K1 K2")" "feat(MIGRATE-098): Bau")")"
g "$WK" checkout -q "$OK"

# ---------- S) stufe1.sh mit lokalem origin und Attrappen ----------
echo "— S stufe1.sh"
pr() { g "$WK" push -q -f origin "$2:refs/pull/$1/head"; }   # $1 PR-Nummer, $2 Head
P_OK=11; P_OPUS=12; P_RUN=13; P_FR=14; P_NEU=15; P_GEH=16; P10=17; P11=18; P25=19; P26=20
pr $P_OK "$OK"; pr $P_OPUS "$V_OPUS"; pr $P_RUN "$V_RUNNER"; pr $P_FR "$V_FRUEH"; pr $P_NEU "$V_NEU"
pr $P_GEH "$V_GEHEIM"; pr $P10 "$N10"; pr $P11 "$N11"; pr $P25 "$N25"; pr $P26 "$N26"
git clone -q "$O" "$CI"
s1() {   # $1 pruefen|vorbereiten, $2 PR, $3 Head, $4 Titel, $5 Text → Exit-Code; Ausgaben in $TMP/s1.out
  : > "$TMP/s1.out"
  (cd "$CI" && env PATH="$FB:$PATH" FAKE="$FAKE" GH_TOKEN=attrappe REPO=Acme/torrepo PR="$2" HEAD_SHA="$3" BASE_SHA="$BASE" \
     PR_TITLE="$4" PR_BODY="$5" PFLICHT_CHECKS=hook-tests WARTEN_MAX=0 GITHUB_OUTPUT="$TMP/s1.out" GITHUB_STEP_SUMMARY="$TMP/s1.sum" \
     bash .github/abnahme/stufe1.sh "$1" >"$TMP/s1.log" 2>&1 </dev/null); echo $?; }
wert() { grep -E "^$1=" "$TMP/s1.out" | tail -1 | cut -d= -f2-; }
B49=$(koerper "$CL" "" "K1 K2" "K1 K2")
: > "$FAKE/gh.log"
erwarte "S pruefen: sauberer Ticket-PR → grün" 0 "$(s1 pruefen "$P_OK" "$OK" "$TI" "$B49")"
erwarte "S Modell/Denkstufe unverändert (opus/high)" "opus high" "$(wert modell) $(wert denk)"
erwarte "S 4 Dateien → turns/sec_turns/minuten 30" "30 30 30" "$(wert turns) $(wert sec_turns) $(wert minuten)"
erwarte "S Opus-Test samt .sha256 geändert → rot" rot "$(nz "$(s1 pruefen "$P_OPUS" "$V_OPUS" "$TI" "$B49")")"
erwarte "S test-runner.sh geändert → rot" rot "$(nz "$(s1 pruefen "$P_RUN" "$V_RUNNER" "$TI" "$B49")")"
erwarte "S Opus-Test eines früheren Tickets ≠ main → rot" rot "$(nz "$(s1 pruefen "$P_FR" "$V_FRUEH" "$TI" "$B49")")"
erwarte "S neue Opus-Datei außerhalb des Tags → rot" rot "$(nz "$(s1 pruefen "$P_NEU" "$V_NEU" "$TI" "$B49")")"
erwarte "S Tag eines anderen Tickets zählt nicht → rot" rot "$(nz "$(s1 pruefen "$P_OK" "$OK" "feat(MIGRATE-098): Bau" "$B49")")"
erwarte "S ohne Closes #N → rot" rot "$(nz "$(s1 pruefen "$P_OK" "$OK" "$TI" "$(koerper "Ticket 49" "" "K1 K2" "K1 K2")")")"
erwarte "S Ticket-Autor nicht JustinGoermez → rot" rot "$(nz "$(s1 pruefen "$P_OK" "$OK" "$TI" "$(koerper "Closes #50" "" "K1 K2" "K1 K2")")")"
erwarte "S Ticket von Fremdem bearbeitet → rot" rot "$(nz "$(s1 pruefen "$P_OK" "$OK" "$TI" "$(koerper "Closes #51" "" "K1 K2" "K1 K2")")")"
erwarte "S Kriterien weichen vom Ticket ab → rot (Befund)" rot "$(nz "$(s1 pruefen "$P_OK" "$OK" "$TI" "$(koerper "$CL" "" "K1" "K1")")")"
erwarte "S Geheimnis in Zwischen-Commit (BASE..HEAD vollständig) → rot" rot "$(nz "$(s1 pruefen "$P_GEH" "$V_GEHEIM" "$TI" "$B49")")"
for n in 10:"$P10":"$N10":30 11:"$P11":"$N11":45 25:"$P25":"$N25":45 26:"$P26":"$N26":60; do
  IFS=: read -r anz p h soll <<<"$n"
  s1 pruefen "$p" "$h" "$TI" "$B49" >/dev/null
  erwarte "S $anz Dateien → turns/sec_turns/minuten $soll" "$soll $soll $soll" "$(wert turns) $(wert sec_turns) $(wert minuten)"
done
erwarte "S vorbereiten (gültige Fassung) Exit 0" 0 "$(s1 vorbereiten "$P_OK" "$OK" "$TI" "$B49")"
erwarte "S .abnahme/ticket.md = Ticket-Text" ja "$([ -f "$CI/.abnahme/ticket.md" ] && [ "$(cat "$CI/.abnahme/ticket.md")" = "$TBODY" ] && echo ja || echo nein)"
rm -rf "$CI/.abnahme"; s1 vorbereiten "$P_OK" "$OK" "$TI" "$(koerper "Closes #51" "" "K1 K2" "K1 K2")" >/dev/null
erwarte "S vorbereiten: bearbeitete Fassung landet nicht in ticket.md" nein "$([ -f "$CI/.abnahme/ticket.md" ] && grep -q 'Attrappe' "$CI/.abnahme/ticket.md" && echo ja || echo nein)"
erwarte "S gh nur lesend" "" "$(grep -iE -- '(-X|--method)[ =]*(POST|PUT|PATCH|DELETE)|mutation|(pr|issue) +(edit|comment|merge|close|review)' "$FAKE/gh.log")"

# ---------- P) pruefer.sh: Wiederholung, Kosten ----------
echo "— P pruefer.sh"
PS="$AB/pruefer.sh"
erwarte "P pruefer.sh vorhanden, Syntax ok" 0 "$([ -f "$PS" ] && bash -n "$PS" 2>/dev/null; echo $?)"
mkdir -p "$TMP/pw"; cp -R "$REPO/.github" "$TMP/pw/"
ARGS=(--model opus --effort xhigh --max-turns 30 --permission-mode default --setting-sources user --restricted
      --tools "Read,Grep,Glob" --allowedTools "Read(./**),Grep(./**),Glob(./**)"
      --disallowedTools "mcp__*,Bash,Edit,Write,Agent,Read(./.git/**)" --json-schema '{"type":"object"}')
lauf() {   # Plan der claude-Attrappe (ok|rate|zeit|fehler je Aufruf) → Exit-Code
  rm -f "$FAKE/claude.n"; : > "$FAKE/claude.args"; printf '%s\n' "$@" > "$FAKE/claude.plan"; : > "$TMP/p.out"; : > "$TMP/p.sum"
  (cd "$TMP/pw" && env PATH="$FB:$PATH" FAKE="$FAKE" GITHUB_OUTPUT="$TMP/p.out" GITHUB_STEP_SUMMARY="$TMP/p.sum" PROMPT="Prüfe den PR" \
     PRUEFER_PAUSE=0 CLAUDE_CODE_OAUTH_TOKEN=TESTWERT-OAUTH-0815 bash .github/abnahme/pruefer.sh "${ARGS[@]}" >"$TMP/p.log" 2>&1 </dev/null); echo $?; }
aufrufe() { cat "$FAKE/claude.n" 2>/dev/null || echo 0; }
touch "$FAKE/claude.args"
erwarte "P Erfolg: Exit 0" 0 "$(lauf ok)"
erwarte "P Erfolg: genau 1 Aufruf" 1 "$(aufrufe)"
erwarte "P structured_output in GITHUB_OUTPUT" ja "$(grep -q structured_output "$TMP/p.out" && grep -qE '"ampel": *"gruen"' "$TMP/p.out" && echo ja || echo nein)"
erwarte "P Lauf-Text: total_cost_usd mit Wert" ja "$(grep -q total_cost_usd "$TMP/p.sum" && grep -q '1\.23' "$TMP/p.sum" && echo ja || echo nein)"
erwarte "P Lauf-Text: num_turns mit Wert" ja "$(grep -q num_turns "$TMP/p.sum" && grep -qE '(^|[^0-9])7([^0-9]|$)' "$TMP/p.sum" && echo ja || echo nein)"
fehlt=0; for a in "${ARGS[@]}"; do sed -n '/^--- Aufruf 1/,/^--- Aufruf 2/p' "$FAKE/claude.args" | grep -cxF -- "$a" >/dev/null || fehlt=$((fehlt + 1)); done
erwarte "P alle Prüfer-Argumente unverändert an claude" 0 "$fehlt"
erwarte "P keine Rechte-Ausweitung im Aufruf" "" "$(grep -iE 'dangerously|bypassPermissions|acceptEdits' "$FAKE/claude.args")"
erwarte "P Token kommt per Umgebung an" ja "$(grep -q '^--- Aufruf 1 token=gesetzt' "$FAKE/claude.args" && echo ja || echo nein)"
erwarte "P Token nie in Argumenten, Ausgabe, Lauf-Text" "" "$(cat "$FAKE/claude.args" "$TMP/p.out" "$TMP/p.sum" "$TMP/p.log" | grep -F TESTWERT-OAUTH-0815)"
lauf rate ok >/dev/null
erwarte "P Rate-Limit, dann Erfolg: genau 2 Aufrufe" 2 "$(aufrufe)"
erwarte "P Rate-Limit, dann Erfolg: Ergebnis da, nicht abgebrochen" "ja nein" "$(grep -qE '"ampel": *"gruen"' "$TMP/p.out" && echo ja || echo nein) $(grep -qx 'abgebrochen=ja' "$TMP/p.out" && echo ja || echo nein)"
erwarte "P Wiederholung mit denselben Argumenten" ja "$(a1=$(sed -n '/^--- Aufruf 1/,/^--- Aufruf 2/p' "$FAKE/claude.args" | sed '1d;$d'); a2=$(sed -n '/^--- Aufruf 2/,$p' "$FAKE/claude.args" | sed '1d'); [ -n "$a1" ] && [ "$a1" = "$a2" ] && echo ja || echo nein)"
lauf zeit ok >/dev/null
erwarte "P Zeitlimit (124), dann Erfolg: genau 2 Aufrufe" 2 "$(aufrufe)"
lauf rate rate rate >/dev/null
erwarte "P zweimal Rate-Limit: genau 2 Aufrufe, keine dritte" 2 "$(aufrufe)"
erwarte "P zweimal Rate-Limit: abgebrochen=ja und im Lauf-Text" "ja ja" "$(grep -qx 'abgebrochen=ja' "$TMP/p.out" && echo ja || echo nein) $(grep -qi abgebrochen "$TMP/p.sum" && echo ja || echo nein)"
lauf fehler ok >/dev/null
erwarte "P anderer Fehler: keine Wiederholung" 1 "$(aufrufe)"
erwarte "P anderer Fehler: nicht als abgebrochen getarnt, kein Ergebnis" "nein nein" "$(grep -qx 'abgebrochen=ja' "$TMP/p.out" && echo ja || echo nein) $(grep -qE '"ampel": *"gruen"' "$TMP/p.out" && echo ja || echo nein)"

# ---------- W) Workflows ----------
echo "— W Workflows"
RB="$TMP/yml.rb"
cat > "$RB" <<'RB'
require "yaml"; require "json"
d = (YAML.safe_load(File.read(ARGV[1]), aliases: true) rescue nil) || {}
on = d.key?("on") ? d["on"] : d[true]
jobs = d["jobs"] || {}
conc = ->(c) { c.nil? ? "-" : (c.is_a?(Hash) ? "#{c["group"]}|#{c["cancel-in-progress"].inspect}" : "#{c}|nil") }
case ARGV[0]
when "jobs" then puts jobs.keys.join(" ")
when "conc" then puts conc.(ARGV[2] ? (jobs[ARGV[2]] || {})["concurrency"] : d["concurrency"])
when "jobconc" then puts jobs.map { |k, j| j.is_a?(Hash) && j["concurrency"] ? "#{k}:#{conc.(j["concurrency"])}" : nil }.compact.join(" ")
when "events" then puts((on.is_a?(Hash) ? on.keys : Array(on)).map(&:to_s).sort.join(" "))
when "branches" then o = on.is_a?(Hash) ? (on[ARGV[2]] || {}) : {}; puts Array(o.is_a?(Hash) ? o["branches"] : nil).join(",")
when "types" then o = on.is_a?(Hash) ? (on[ARGV[2]] || {}) : {}; puts Array(o.is_a?(Hash) ? o["types"] : nil).join(",")
when "job" then puts JSON.generate(jobs[ARGV[2]] || {})
when "key" then v = (jobs[ARGV[2]] || {})[ARGV[3]]; puts(v.is_a?(Hash) ? (v["name"] || JSON.generate(v)) : v.to_s)
when "runs" then puts Array((jobs[ARGV[2]] || {})["steps"]).map { |s| s.is_a?(Hash) ? s["run"].to_s : "" }.join("\n")
when "allruns" then puts jobs.values.flat_map { |j| Array(j.is_a?(Hash) ? j["steps"] : nil) }.map { |s| s.is_a?(Hash) ? s["run"].to_s : "" }.join("\n")
end
RB
y() { ruby "$RB" "$@" 2>/dev/null; }
rx() { if grep -Eq -- "$2" <<<"$1"; then echo ja; else echo nein; fi; }   # $1 Text, $2 ERE
A="$WF/abnahme.yml"; FR="$WF/freigabe.yml"; HT="$WF/hook-tests.yml"
erwarte "W abnahme.yml: Tor nur für PRs gegen main" "main" "$(y branches "$A" pull_request_target)"
erwarte "W abnahme.yml: jeder Push startet neu (synchronize)" ja "$(y types "$A" pull_request_target | tr ',' '\n' | grep -cx synchronize >/dev/null && echo ja || echo nein)"
erwarte "W abnahme.yml: nur Prüf-Jobs (stufe1 security pruefung urteil)" "pruefung security stufe1 urteil" "$(y jobs "$A" | tr ' ' '\n' | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//')"
ac=$(y conc "$A")
erwarte "W abnahme.yml: Concurrency je PR, cancel-in-progress false" ja "$(rx "$ac" 'pull_request\.number.*\|false$')"
erwarte "W abnahme.yml: kein cancel-in-progress true (auch nicht je Job)" "" "$(grep -nE 'cancel-in-progress: *true' "$A"; y jobconc "$A" | tr ' ' '\n' | grep '|true')"
erwarte "W freigabe.yml vorhanden" ja "$([ -f "$FR" ] && echo ja || echo nein)"
erwarte "W freigabe.yml: Jobs freigabe und abnahme" ja "$(y jobs "$FR" | tr ' ' '\n' | grep -cx freigabe >/dev/null && y jobs "$FR" | tr ' ' '\n' | grep -cx abnahme >/dev/null && echo ja || echo nein)"
fc=$(y conc "$FR"); [ "$fc" = "-" ] && fc=$(y conc "$FR" freigabe)
erwarte "W freigabe.yml: eigene Gruppe, cancel-in-progress true" ja "$([ "$(rx "$fc" '\|true$')" = ja ] && [ "${fc%|*}" != "${ac%|*}" ] && [ -n "${fc%|*}" ] && echo ja || echo nein)"
erwarte "W freigabe.yml: Gruppe je PR" ja "$(rx "${fc%|*}" 'pull_request\.number|head_ref|head\.ref|head_sha|head\.sha')"
fe=$(y events "$FR")
erwarte "W freigabe.yml: Auslöser nur pull_request_target/workflow_run" "" "$(printf '%s\n' "$fe" | tr ' ' '\n' | grep -v '^$' | grep -vxE 'pull_request_target|workflow_run')"
erwarte "W freigabe.yml: Auslöser vorhanden" ja "$([ -n "$fe" ] && echo ja || echo nein)"
case " $fe " in *" pull_request_target "*) erwarte "W freigabe.yml: pull_request_target nur gegen main" main "$(y branches "$FR" pull_request_target)" ;; esac
erwarte "W freigabe.yml: freigabe wartet in Environment freigabe" freigabe "$(y key "$FR" freigabe environment)"
erwarte "W freigabe.yml: Pflicht-Prüfer der Environment geprüft" ja "$(y runs "$FR" freigabe | grep -c required_reviewers >/dev/null && echo ja || echo nein)"
erwarte "W freigabe.yml: Endjob abnahme läuft immer" ja "$(y key "$FR" abnahme if | grep -c 'always()' >/dev/null && echo ja || echo nein)"
erwarte "W freigabe.yml: Endjob heißt abnahme (Pflicht-Check)" ja "$(n=$(y key "$FR" abnahme name); [ -z "$n" ] || [ "$n" = abnahme ] && [ -f "$FR" ] && echo ja || echo nein)"
erwarte "W freigabe.yml: Endjob ohne Environment" "" "$(y key "$FR" abnahme environment)"
erwarte "W freigabe.yml: kein Geheimnis, kein Abo-Token, kein Head-Checkout" "" "$(grep -nE 'secrets\.|environment: *abnahme|CLAUDE_CODE_OAUTH|ref: *\$\{\{ *github\.event\.pull_request\.head' "$FR" 2>/dev/null)"
erwarte "W freigabe.yml: Endjob fail-closed (exit 1)" ja "$(y runs "$FR" abnahme | grep -c 'exit 1' >/dev/null && echo ja || echo nein)"
erwarte "W Job abnahme nur in freigabe.yml" "freigabe.yml" "$(for f in "$WF"/*.y*ml; do y jobs "$f" | tr ' ' '\n' | grep -cx abnahme >/dev/null && basename "$f"; done | tr '\n' ' ' | sed 's/ $//')"
erwarte "W hook-tests.yml: pull_request gegen main und sammel/**" ja "$(b=$(y branches "$HT" pull_request | tr ',' '\n'); grep -qx main <<<"$b" && grep -qxF 'sammel/**' <<<"$b" && echo ja || echo nein)"
hc=$(y conc "$HT")
erwarte "W hook-tests.yml: Concurrency je PR/Ref, cancel-in-progress false" ja "$(rx "$hc" '(pull_request\.number|github\.ref|head_ref).*\|false$')"
vj=""; for j in $(y jobs "$HT"); do y runs "$HT" "$j" | grep -c 'vor-tor.sh' >/dev/null && y runs "$HT" "$j" | grep -c 'origin/main' >/dev/null && vj="$j"; done
erwarte "W hook-tests.yml: Job ruft vor-tor.sh aus origin/main auf" ja "$([ -n "$vj" ] && echo ja || echo nein)"
erwarte "W kein PR-Text/Titel/Branchname direkt in run: (Einschleusung)" "" "$(for f in "$WF"/*.y*ml; do y allruns "$f"; done | grep -nE 'github\.event\.pull_request\.(body|title|head\.ref|head\.label)|github\.head_ref')"
erwarte "W stufe1 bekommt PR_TITLE" ja "$(grep -qE 'PR_TITLE: *\$\{\{ *github\.event\.pull_request\.title *\}\}' "$A" && echo ja || echo nein)"
so=$(y key "$A" stufe1 outputs)
erwarte "W stufe1-Ausgaben turns, sec_turns, minuten" ja "$(grep -q '"turns"' <<<"$so" && grep -q '"sec_turns"' <<<"$so" && grep -q '"minuten"' <<<"$so" && echo ja || echo nein)"
for j in security pruefung; do
  erwarte "W $j: timeout-minutes aus stufe1 (minuten)" ja "$(y key "$A" "$j" timeout-minutes | grep -c 'needs.stufe1.outputs.minuten' >/dev/null && echo ja || echo nein)"
  erwarte "W $j: läuft über pruefer.sh" ja "$(y runs "$A" "$j" | grep -c 'pruefer.sh' >/dev/null && echo ja || echo nein)"
  erwarte "W $j: Abo-Token nur aus Environment abnahme" abnahme "$(y key "$A" "$j" environment)"
done
erwarte "W security: Turns aus stufe1 (sec_turns)" ja "$(y job "$A" security | grep -c 'needs.stufe1.outputs.sec_turns' >/dev/null && echo ja || echo nein)"
erwarte "W pruefung: Turns aus stufe1 (turns)" ja "$(y job "$A" pruefung | grep -c 'needs.stufe1.outputs.turns' >/dev/null && echo ja || echo nein)"
erwarte "W Security bleibt Opus/xhigh" ja "$(grep -rqF -- '--model opus --effort xhigh' "$A" "$AB" && echo ja || echo nein)"

# ---------- W) angriffstest.sh: grün und erkennt Aufweichungen ----------
echo "— W angriffstest.sh"
erwarte "W angriffstest.sh grün (Teil 1, ohne Token)" 0 "$(cd "$REPO" && GITHUB_TOKEN="" bash .github/abnahme/angriffstest.sh >/dev/null 2>&1; echo $?)"
MP="$TMP/mut.py"
cat > "$MP" <<'PY'
import sys, re, pathlib
root, mode = pathlib.Path(sys.argv[1]), sys.argv[2]
gh = root / ".github"
def files():
    out = sorted((gh / "workflows").glob("*.y*ml"))
    out += [p for p in sorted((gh / "abnahme").glob("*")) if p.is_file() and p.name not in ("angriffstest.sh", "test-tor.sh")]
    return out
def sub_all(pat, rep, flags=0):
    n = 0
    for p in files():
        s = p.read_text(encoding="utf-8"); t, k = re.subn(pat, rep, s, flags=flags)
        if k: p.write_text(t, encoding="utf-8"); n += k
    return n
F = gh / "workflows" / "freigabe.yml"
n = 0
if mode == "bash": n = sub_all(r'(--tools[ =]+["\']?)Read,Grep,Glob', r'\1Read,Grep,Glob,Bash')
elif mode == "restricted": n = sub_all(r' --restricted\b', '')
elif mode == "rechte": n = sub_all(r'(--permission-mode[ =]+["\']?)default', r'\1bypassPermissions')
elif mode == "git": n = sub_all(r',?Read\(\./\.git/\*\*\)', '')
elif mode == "scrub": n = sub_all(r'(CLAUDE_CODE_SUBPROCESS_ENV_SCRUB["\']?\s*[:=]\s*["\']?)1', r'\g<1>0')
elif F.exists():
    s = F.read_text(encoding="utf-8")
    if mode == "f-always":
        out, inj = [], False
        for l in s.split("\n"):
            if re.match(r'^  [A-Za-z0-9_-]+:\s*$', l): inj = l.strip() == "abnahme:"
            if inj and re.match(r'^\s+if:.*always\(\)', l): n += 1; continue
            out.append(l)
        s = "\n".join(out)
    elif mode == "f-env":
        s, n = re.subn(r'(environment:\s*(?:\{\s*name:\s*|\n\s+name:\s*)?)freigabe\b', r'\1offen', s)
    elif mode == "f-trigger":
        s, n = re.subn(r'^on:[ \t]*\n', 'on:\n  pull_request:\n    branches: [main]\n', s, count=1, flags=re.M)
    F.write_text(s, encoding="utf-8")
sys.exit(0 if n else 3)
PY
amut() {   # $1 Modus → erkannt | durch | nicht_anwendbar
  local d="$TMP/am"; rm -rf "$d"; mkdir -p "$d/plugins/work-convention"
  cp -R "$REPO/.github" "$d/"; cp -R "$ROOT/agents" "$d/plugins/work-convention/"
  python3 "$MP" "$d" "$1" || { echo nicht_anwendbar; return; }
  if (cd "$d" && GITHUB_TOKEN="" bash .github/abnahme/angriffstest.sh >/dev/null 2>&1); then echo durch; else echo erkannt; fi; }
erwarte "W Angriff: Prüfer bekommt Bash → erkannt" erkannt "$(amut bash)"
erwarte "W Angriff: ohne --restricted → erkannt" erkannt "$(amut restricted)"
erwarte "W Angriff: Rechte-Modus bypassPermissions → erkannt" erkannt "$(amut rechte)"
erwarte "W Angriff: .git lesbar → erkannt" erkannt "$(amut git)"
erwarte "W Angriff: Subprozess-Env nicht bereinigt → erkannt" erkannt "$(amut scrub)"
erwarte "W Angriff: freigabe.yml-Endjob ohne always() → erkannt" erkannt "$(amut f-always)"
erwarte "W Angriff: freigabe ohne Environment freigabe → erkannt" erkannt "$(amut f-env)"
erwarte "W Angriff: freigabe.yml auch auf pull_request → erkannt" erkannt "$(amut f-trigger)"

# ---------- D) Doku und Skills ----------
echo "— D Doku und Skills"
MT="$REPO/docs/MERGE_TOR.md"; SK="$ROOT/skills"
erwarte "D MERGE_TOR: Ruleset sammel/* mit Pflicht-Check hook-tests" ja "$(grep -E 'sammel/' "$MT" 2>/dev/null | grep -c 'hook-tests' >/dev/null && echo ja || echo nein)"
erwarte "D MERGE_TOR: Tag-Ruleset opus-tests/*" ja "$(grep -E 'opus-tests/' "$MT" 2>/dev/null | grep -cE 'Tag|Ruleset' >/dev/null && echo ja || echo nein)"
# shellcheck disable=SC1111  # die Anführungszeichen sind Teil der Meldung
erwarte "D fertig: nicht mehr „sobald 5 Änderungen“" 0 "$(grep -c 'sobald 5 Änderungen' "$SK/fertig/SKILL.md")"
for s in fertig hq; do
  erwarte "D $s: bündeln nach Zusammengehörigkeit, Sammel-Branch" ja "$(grep -q '[Zz]usammengehör' "$SK/$s/SKILL.md" && grep -q 'sammel/' "$SK/$s/SKILL.md" && echo ja || echo nein)"
done
erwarte "D Skills: jeder Merge-Befehl mit --match-head-commit (auch Sammel-PR)" "" "$(cat "$SK/fertig/SKILL.md" "$SK/abnahme/SKILL.md" "$SK/hq/SKILL.md" | grep -oE '`[^`]+`' | grep -E 'gh pr merge|(^|[^a-z-])--merge([^a-z-]|$)' | grep -vF -- '--match-head-commit')"
KAN=$(awk '/^#+ .*Kanarien/{f=1; print; next} f && /^#/{f=0} f' "$REPO/docs/MODEL_ROUTING.md")
erwarte "D MODEL_ROUTING: Kanarien zählt rote Tor-Runden" ja "$(grep -q 'rote Tor-Runden' <<<"$KAN" && echo ja || echo nein)"
erwarte "D MODEL_ROUTING: Kanarien ohne Opus-Schattenprüfer" "" "$(grep -i 'schatten' <<<"$KAN" | grep -viE 'kein|ohne|nicht|entf[aä]llt|gestrichen')"
erwarte "D fertig/hq: kein Opus-Schattenprüfer mehr (passend zu MODEL_ROUTING)" "" "$(cat "$REPO/plugins/work-convention/skills/fertig/SKILL.md" "$REPO/plugins/work-convention/skills/hq/SKILL.md" | grep -i 'schatten' | grep -viE 'kein|ohne|nicht|entf[aä]llt|gestrichen')"
erwarte "D Tor-Kosten je Woche in healthcheck oder verbrauch-tagebuch" ja "$(grep -qF 'Tor-Kosten' "$ROOT/scripts/healthcheck.sh" "$ROOT/scripts/verbrauch-tagebuch.sh" 2>/dev/null && echo ja || echo nein)"

echo "Opus-Tests P5: $((T - F))/$T grün"
[ "$F" -eq 0 ]
