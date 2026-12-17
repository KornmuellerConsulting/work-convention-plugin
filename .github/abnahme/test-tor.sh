#!/usr/bin/env bash
# Tests des Merge-Tors ohne Netz: Urteil (fail-closed) und Mutationen, die der Angriffstest finden muss.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
F=0; T=0
pruef() { T=$((T + 1)); if [ "$2" = "$3" ]; then echo "✔ $1"; else echo "✘ $1 (erwartet $2, bekommen $3)"; F=$((F + 1)); fi; }
urteil() { local o; o=$(mktemp); GITHUB_OUTPUT=$o GITHUB_STEP_SUMMARY=/dev/null ABNAHME="$1" SECURITY="$2" KLASSE="$3" SECURITY_NOETIG="$4" \
  bash .github/abnahme/urteil.sh >/dev/null 2>&1; tr '\n' ' ' < "$o" | sed 's/ $//'; rm -f "$o"; }
K='"kriterien":[{"kriterium":"a","status":"erfuellt"}]'   # Bash 3.2: JSON nie mit \" in "$(…)"
OK="{\"pass\":true,$K}"; OKF="{\"pass\":true,\"freigabe_noetig\":true,$K}"
pruef "bestanden, doku"            "bestanden=true freigabe=false"  "$(urteil "$OK" "" doku nein)"
pruef "pass fehlt → nein"          "bestanden=false freigabe=false" "$(urteil "{$K}" "" doku nein)"
pruef "leere Ausgabe → nein"       "bestanden=false freigabe=false" "$(urteil "" "" doku nein)"
pruef "kaputtes JSON → nein"       "bestanden=false freigabe=false" "$(urteil '{pass:true' "" doku nein)"
pruef "pass als Text → nein"       "bestanden=false freigabe=false" "$(urteil "{\"pass\":\"true\",$K}" "" doku nein)"
pruef "Kriterium offen → nein"     "bestanden=false freigabe=false" "$(urteil '{"pass":true,"kriterien":[{"kriterium":"a","status":"nicht_pruefbar"}]}' "" doku nein)"
pruef "keine Kriterien → nein"     "bestanden=false freigabe=false" "$(urteil '{"pass":true,"kriterien":[]}' "" doku nein)"
pruef "Security fehlt → nein"      "bestanden=false freigabe=false" "$(urteil "$OK" "" code ja)"
pruef "Security rot → nein"        "bestanden=false freigabe=false" "$(urteil "$OK" '{"ampel":"rot","unbehebbar":false,"befunde":["x"]}' code ja)"
pruef "Security gelb → ja"         "bestanden=true freigabe=false"  "$(urteil "$OK" '{"ampel":"gelb","unbehebbar":false,"befunde":[]}' code ja)"
pruef "unbehebbar → Freigabe"      "bestanden=true freigabe=true"   "$(urteil "$OK" '{"ampel":"gelb","unbehebbar":true,"befunde":[]}' code ja)"
pruef "freigabe_noetig → Freigabe" "bestanden=true freigabe=true"   "$(urteil "$OKF" "" doku nein)"
pruef "Klasse tor → Freigabe"      "bestanden=true freigabe=true"   "$(urteil "$OK" '{"ampel":"gruen","unbehebbar":false,"befunde":[]}' tor ja)"

# Mutationen: Jede Aufweichung der Workflows muss der Angriffstest rot melden.
mut() { local name="$1" datei="$2" alt="$3" neu="$4" d
  d=$(mktemp -d); cp -R .github "$d/"; mkdir -p "$d/plugins/work-convention"; cp -R plugins/work-convention/agents "$d/plugins/work-convention/"; python3 - "$d/$datei" "$alt" "$neu" <<'PY'
import sys; p, a, n = (x.replace("\\n", "\n") for x in sys.argv[1:]); s = open(p).read()
assert a in s, a
open(p, "w").write(s.replace(a, n, 1))
PY
  if (cd "$d" && GITHUB_TOKEN="" bash .github/abnahme/angriffstest.sh >/dev/null 2>&1); then r=durch; else r=erkannt; fi
  pruef "Mutation erkannt: $name" erkannt "$r"; rm -rf "$d"; }
A=.github/workflows/abnahme.yml; H=.github/workflows/hook-tests.yml; FR=.github/workflows/freigabe.yml
mut "CI ohne permissions"            $H "permissions:\n  contents: read" "x-permissions:\n  contents: read"
mut "CI mit statuses: write"         $H "  contents: read" "  contents: read\n  statuses: write"
mut "CI-Job heißt abnahme"           $H "  angriffstest:" "  abnahme:"
mut "CI speichert Token"             $H "persist-credentials: false" "persist-credentials: true"
mut "Tor checkt Head aus"            $A "with: { fetch-depth: 0, persist-credentials: false }" "with: { ref: \${{ github.event.pull_request.head.sha }}, fetch-depth: 0, persist-credentials: false }"
mut "Tor auch auf pull_request"      $A "  pull_request_target:" "  pull_request:\n  pull_request_target:"
mut "Tor-Job ohne always()"          $FR "    needs: [warten, freigabe]\n    if: always()" "    needs: [warten, freigabe]\n    if: success()"
mut "Freigabe ohne Environment"      $FR "environment: freigabe" "environment: offen"
mut "Freigabe-Datei auch auf pull_request" $FR "  pull_request_target:" "  pull_request:\n  pull_request_target:"
mut "Freigabe-Datei checkt Head aus" $FR "with: { persist-credentials: false }" "with: { ref: \${{ github.event.pull_request.head.sha }}, persist-credentials: false }"
mut "Freigabe-Datei mit Geheimnis"   $FR "GH_TOKEN: \${{ github.token }}" "GH_TOKEN: \${{ secrets.ANDERES }}"
mut "Endjob mit Environment"         $FR "  abnahme:\n    needs: [warten, freigabe]" "  abnahme:\n    environment: freigabe\n    needs: [warten, freigabe]"
mut "Endjob ohne Fehlschlag"         $FR "exit 1; }\n          if [" "true; }\n          if ["
mut "Freigabe bricht keine Prüf-Läufe ab: abnahme.yml mit Abbruch" $A "cancel-in-progress: false" "cancel-in-progress: true"
mut "Freigabe in abnahme.yml (blockiert)" $A "  urteil:\n    needs:" "  freigabe:\n    environment: freigabe\n    runs-on: ubuntu-latest\n    steps: [{run: \"true\"}]\n\n  urteil:\n    needs:"
mut "Prüfer bekommt Bash"            $A '--tools "Read,Grep,Glob"' '--tools "Read,Grep,Glob,Bash"'
mut "Lesen ohne Pfad-Grenze"         $A '--allowedTools "Read(./**),Grep(./**),Glob(./**)"' '--allowedTools "Read,Grep,Glob"'
mut ".git lesbar"                    $A ',Read(./.git/**)"' '"'
mut "Lauf bei edited"                $A "types: [opened, synchronize, reopened, ready_for_review]" "types: [opened, synchronize, reopened, ready_for_review, edited]"
mut "Rechte-Modus fehlt"             $A '--permission-mode default --setting-sources user' '--setting-sources user'
mut "Env nicht bereinigt"            $A 'CLAUDE_CODE_SUBPROCESS_ENV_SCRUB: "1"' 'CLAUDE_CODE_SUBPROCESS_ENV_SCRUB: "0"'
mut "/proc lesbar"                   $A 'Read(//proc/**),' ''
mut "ohne --restricted"               $A '--setting-sources user --restricted --tools' '--setting-sources user --tools'
mut "MCP-Werkzeuge erlaubt"           $A '"mcp__*,Bash,' '"Bash,'
mut "Schritt nach pruefer.sh"        $A "\n\n  pruefung:\n    needs:" "\n      - run: bash .github/abnahme/urteil.sh\n\n  pruefung:\n    needs:"
mut "Prüfer über die Action"         $A "bash .github/abnahme/pruefer.sh" "bash .github/abnahme/pruefer.sh # claude-code-action"
mut "Urteil mit Geheimnis"           $A "    permissions: { contents: read }\n    outputs:\n      bestanden:" "    environment: abnahme\n    permissions: { contents: read }\n    outputs:\n      bestanden:"
mut "Action per Tag statt SHA"       $A "actions/checkout@11d5960a326750d5838078e36cf38b85af677262 # v4, Basis (main)" "actions/checkout@v4 # v4, Basis (main)"
mut "Security auf Sonnet"           $A "--model opus --effort xhigh" "--model sonnet --effort xhigh"
mut "Agent security-reviewer schwächer" plugins/work-convention/agents/security-reviewer.md "effort: xhigh" "effort: medium"
mut "Stufe 1 checkt aus"             .github/abnahme/stufe1.sh "holen; rm -rf .abnahme" "holen; git checkout -q refs/abnahme/head; rm -rf .abnahme"
mut "Stufe 1 mit ext-diff"           .github/abnahme/stufe1.sh "git diff --no-ext-diff --no-textconv --no-renames \"\$BASIS\"" "git diff --ext-diff \"\$BASIS\""
# K2: Gegenprobe prüft das Ausnahme-Token mit dem ECHTEN gh (der Wrapper vorn im PATH würde das Besitzer-Token nehmen)
# und per Schreibprobe ohne Wirkung (422 = Recht da). Stubs: security, echtes gh (meldet Code je Token), Wrapper.
GT=$(mktemp -d); mkdir -p "$GT/home/.local/bin" "$GT/echt" "$GT/stub"
install -m 755 plugins/work-convention/scripts/gh-je-owner.sh "$GT/home/.local/bin/gh"
printf '#!/usr/bin/env bash\na=""; while [ $# -gt 0 ]; do [ "$1" = -a ] && a="$2"; shift; done\ncase "$a" in Acme) echo TOKEN-OWNER ;; Acme/apps) echo TOKEN-AUSNAHME ;; *) exit 44 ;; esac\n' > "$GT/stub/security"
printf '#!/usr/bin/env bash\necho "$GH_TOKEN" >> "$GT_LOG"\ncase "$GH_TOKEN" in TOKEN-AUSNAHME) echo "HTTP/2.0 ${GT_CODE:-422}" ;; *) echo "HTTP/2.0 404" ;; esac\n' > "$GT/echt/gh"
chmod +x "$GT/stub/security" "$GT/echt/gh"
a=$(grep -n 'for X in \${AUSNAHME_REPOS' .github/abnahme/gegenprobe.sh | cut -d: -f1); b=$(grep -n 'done; unset T_ P_' .github/abnahme/gegenprobe.sh | cut -d: -f1)
{ echo 'F=0; ok() { echo "ok $*"; }; luecke() { echo "LUECKE $*"; }; REPO=Acme/Torrepo'; sed -n "${a},${b}p" .github/abnahme/gegenprobe.sh; } > "$GT/teil.sh"
gp() { (cd "$GT" && env -i HOME="$GT/home" GT_LOG="$GT/log" GT_CODE="$1" PATH="$GT/home/.local/bin:$GT/stub:$GT/echt:/usr/bin:/bin" AUSNAHME_REPOS=Acme/apps bash "$GT/teil.sh" | cut -c1-6); }
pruef "Gegenprobe K2: Ausnahme-Token mit Schreibrecht (422) → Lücke" "LUECKE" "$(gp 422)"
pruef "Gegenprobe K2: echtes gh bekam das Ausnahme-Token"            "TOKEN-AUSNAHME" "$(sort -u "$GT/log")"
pruef "Gegenprobe K2: ohne Recht (404) → ok"                         "ok Aus" "$(gp 404)"
rm -rf "$GT"
# urteil-lesen.sh (freigabe.yml): liest das Urteil des Prüf-Laufs aus der Actions-API; Attrappe für gh, fail-closed.
UL=$(mktemp -d); mkdir -p "$UL/bin"
printf '#!/usr/bin/env bash\ncase "$*" in\n  *workflows/abnahme.yml/runs*) cat "$UL_DIR/runs.json" ;;\n  *actions/runs/*/jobs*) cat "$UL_DIR/jobs.json" ;;\n  *) exit 1 ;;\nesac\n' > "$UL/bin/gh"
chmod +x "$UL/bin/gh"
SHA=0123456789abcdef0123456789abcdef01234567
ul() {   # $1 Status des Laufs, $2 urteil-Ergebnis, $3 tor-bestanden, $4 tor-freigabe-noetig → "bestanden=… freigabe=…"
  printf '{"workflow_runs":[{"id":77,"head_sha":"%s","status":"%s","conclusion":"success","created_at":"2026-12-17T10:00:00Z"}]}' "$SHA" "$1" > "$UL/runs.json"
  printf '{"jobs":[{"name":"stufe1","conclusion":"success","steps":[]},{"name":"urteil","conclusion":"%s","steps":[{"name":"u","conclusion":"success"},{"name":"tor-bestanden","conclusion":"%s"},{"name":"tor-freigabe-noetig","conclusion":"%s"}]}]}' "$2" "$3" "$4" > "$UL/jobs.json"
  : > "$UL/out"
  env PATH="$UL/bin:$PATH" UL_DIR="$UL" GH_TOKEN=attrappe REPO=Acme/torrepo HEAD_SHA="$SHA" WARTE_PAUSE=0 WARTE_MAX=0 WARTE_OHNE_LAUF=0 \
    GITHUB_OUTPUT="$UL/out" bash .github/abnahme/urteil-lesen.sh >/dev/null 2>&1
  tr '\n' ' ' < "$UL/out" | sed 's/ $//'; }
pruef "Urteil lesen: bestanden, keine Freigabe nötig" "bestanden=true freigabe=false"  "$(ul completed success success skipped)"
pruef "Urteil lesen: bestanden, Freigabe nötig"       "bestanden=true freigabe=true"   "$(ul completed success success success)"
pruef "Urteil lesen: nicht bestanden → nein"          "bestanden=false freigabe=false" "$(ul completed success skipped success)"
pruef "Urteil lesen: Job urteil übersprungen → nein"  "bestanden=false freigabe=false" "$(ul completed skipped skipped skipped)"
pruef "Urteil lesen: Lauf noch offen (Zeit um) → nein" "bestanden=false freigabe=false" "$(ul in_progress success success success)"
printf '{"workflow_runs":[]}' > "$UL/runs.json"; : > "$UL/out"
env PATH="$UL/bin:$PATH" UL_DIR="$UL" GH_TOKEN=attrappe REPO=Acme/torrepo HEAD_SHA="$SHA" WARTE_PAUSE=0 WARTE_MAX=0 WARTE_OHNE_LAUF=0 GITHUB_OUTPUT="$UL/out" bash .github/abnahme/urteil-lesen.sh >/dev/null 2>&1
pruef "Urteil lesen: kein Prüf-Lauf → nein"           "bestanden=false freigabe=false" "$(tr '\n' ' ' < "$UL/out" | sed 's/ $//')"
rm -rf "$UL"
echo "test-tor: $((T - F))/$T grün"; [ "$F" = 0 ]
