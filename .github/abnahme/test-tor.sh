#!/usr/bin/env bash
# Tests des Merge-Tors ohne Netz: Urteil (fail-closed) und Mutationen, die der Angriffstest finden muss.
#
# Übergang (MIGRATE-033): Der Job tests-main führt dieses Skript aus main gegen die Workflows des PR-Heads aus. Es kennt
# darum beide Formate des Tors und wählt nach dem Head (wie angriffstest.sh): freigabe.yml vorhanden = neu, sonst alt.
#   alt = Prüfer über claude-code-action, Freigabe und Endjob in abnahme.yml
#   neu = Prüfer über pruefer.sh (Sperren als CLI-Argumente), Freigabe und Endjob in freigabe.yml, urteil-lesen.sh
# Jede Mutation (Aufweichung einer Sperre) muss in BEIDEN Formen vom Angriffstest erkannt werden. Passt der Text einer
# Mutation nicht (mehr) auf die Workflows, ist das ein ✘ ("Mutation anwendbar"), nie ein stilles ✔.
# Nach dem Merge von v4 Teil A entfällt der Zweig "alt" (eigenes Ticket).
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
# Prüfer abgebrochen (Rate-Limit/Zeitlimit, ABGEBROCHEN=ja): nie bestanden, aber „abgebrochen“ statt „nicht bestanden“; die Ausgabe
# trägt abgebrochen=true nur in diesem Fall (die Zeilen oben bleiben wörtlich wie vor v4, tests-main vergleicht sie so).
urteil_abg() { local o s; o=$(mktemp); s=$(mktemp); GITHUB_OUTPUT=$o GITHUB_STEP_SUMMARY=$s ABGEBROCHEN="$5" ABNAHME="$1" SECURITY="$2" KLASSE="$3" SECURITY_NOETIG="$4" \
  bash .github/abnahme/urteil.sh >/dev/null 2>&1; printf '%s |%s|%s' "$(tr '\n' ' ' < "$o" | sed 's/ $//')" "$(grep -c 'ABGEBROCHEN' "$s")" "$(grep -c 'NICHT BESTANDEN' "$s")"; rm -f "$o" "$s"; }
pruef "abgebrochen (Abnahme ohne Ausgabe) → abgebrochen statt NICHT BESTANDEN" "bestanden=false freigabe=false abgebrochen=true |1|0" "$(urteil_abg "" "" doku nein ja)"
pruef "abgebrochen trotz grüner Abnahme-Ausgabe → nie bestanden"                  "bestanden=false freigabe=false abgebrochen=true |1|0" "$(urteil_abg "$OK" "" doku nein ja)"
pruef "Security abgebrochen (nötig, keine Ampel) → abgebrochen"                   "bestanden=false freigabe=false abgebrochen=true |1|0" "$(urteil_abg "$OK" "" code ja ja)"
pruef "abgebrochen mit Klasse tor → nie bestanden, keine Freigabe"                "bestanden=false freigabe=false abgebrochen=true |1|0" "$(urteil_abg "$OK" '{"ampel":"gruen","unbehebbar":false,"befunde":[]}' tor ja ja)"
pruef "ABGEBROCHEN=nein: Urteil wie bisher, Ausgabe ohne abgebrochen"             "bestanden=true freigabe=false |0|0" "$(urteil_abg "$OK" "" doku nein nein)"
pruef "ABGEBROCHEN leer, keine Ausgabe: nicht bestanden ohne Abbruch-Marke"       "bestanden=false freigabe=false |0|1" "$(urteil_abg "" "" doku nein "")"

# Security-Ergebnis als base64 (MIGRATE-038): urteil.sh dekodiert SECURITY_B64 selbst. Ergebnis: Ausgabe |Zahl der Zeilen mit dem Tor-Fehler-Satz.
SATZ='Security-Ergebnis ging auf dem Weg verloren (Job-Output leer) – Tor-Fehler, nicht PR-Fehler'
urteil_b64() { local o s; o=$(mktemp); s=$(mktemp); GITHUB_OUTPUT=$o GITHUB_STEP_SUMMARY=$s SECURITY_B64="$1" SECURITY_JOB="${5:-}" ABNAHME="$2" KLASSE="$3" SECURITY_NOETIG="$4" \
  bash .github/abnahme/urteil.sh >/dev/null 2>&1; printf '%s |%s' "$(tr '\n' ' ' < "$o" | sed 's/ $//')" "$(grep -cF -- "$SATZ" "$s")"; rm -f "$o" "$s"; }
b64() { printf '%s' "$1" | base64 | tr -d '\n'; }
B64GRUEN=$(b64 '{"ampel":"gruen","unbehebbar":false,"befunde":[]}')
B64ROT=$(b64 '{"ampel":"rot","unbehebbar":false,"befunde":["x"]}')
B64UNBEH=$(b64 '{"ampel":"gelb","unbehebbar":true,"befunde":[]}')
pruef "Security base64 (d): grün → bestanden wie bisher"                          "bestanden=true freigabe=false |0"  "$(urteil_b64 "$B64GRUEN" "$OK" code ja success)"
pruef "Security base64: rot → nicht bestanden, kein Tor-Fehler"                   "bestanden=false freigabe=false |0" "$(urteil_b64 "$B64ROT" "$OK" code ja success)"
pruef "Security base64: unbehebbar → Freigabe"                                    "bestanden=true freigabe=true |0"   "$(urteil_b64 "$B64UNBEH" "$OK" code ja success)"
pruef "Security base64: Klasse tor + grün → Freigabe, bestanden"                  "bestanden=true freigabe=true |0"   "$(urteil_b64 "$B64GRUEN" "$OK" tor ja success)"
pruef "Security base64 (c): leer bei SECURITY_NOETIG=ja → nicht bestanden + Tor-Fehler-Satz" "bestanden=false freigabe=false |1" "$(urteil_b64 "" "$OK" code ja success)"
pruef "Security base64 (c): leer, SECURITY_JOB unbekannt → ebenfalls Tor-Fehler-Satz" "bestanden=false freigabe=false |1" "$(urteil_b64 "" "$OK" code ja "")"
pruef "Security base64: nicht dekodierbar → nicht bestanden + Tor-Fehler-Satz"     "bestanden=false freigabe=false |1" "$(urteil_b64 '%%%kein-base64%%%' "$OK" code ja success)"
pruef "Security base64: dekodiert zu Text statt JSON → nicht bestanden + Satz"     "bestanden=false freigabe=false |1" "$(urteil_b64 "$(b64 'hallo')" "$OK" code ja success)"
pruef "Security base64: dekodiert zu JSON ohne Objekt → nicht bestanden + Satz"    "bestanden=false freigabe=false |1" "$(urteil_b64 "$(b64 '"gruen"')" "$OK" code ja success)"
pruef "Security base64: Job security fehlgeschlagen (kein Verlust) → nicht bestanden ohne Tor-Fehler-Satz" "bestanden=false freigabe=false |0" "$(urteil_b64 "" "$OK" code ja failure)"
pruef "Security base64: nicht nötig (doku), leer → bestanden, kein Satz"            "bestanden=true freigabe=false |0"  "$(urteil_b64 "" "$OK" doku nein skipped)"
pruef "Security base64: B64 gültig rot gewinnt gegen Klartext-SECURITY grün"       "bestanden=false freigabe=false |0" \
  "$(o=$(mktemp); GITHUB_OUTPUT=$o GITHUB_STEP_SUMMARY=/dev/null SECURITY_B64="$B64ROT" SECURITY='{"ampel":"gruen"}' ABNAHME="$OK" KLASSE=code SECURITY_NOETIG=ja bash .github/abnahme/urteil.sh >/dev/null 2>&1; printf '%s |0' "$(tr '\n' ' ' < "$o" | sed 's/ $//')"; rm -f "$o")"

# Abnahme-Ergebnis als base64 (MIGRATE-039): urteil.sh dekodiert ABNAHME_B64 selbst. Ergebnis: Ausgabe |Zahl der Zeilen mit dem Tor-Fehler-Satz.
ASATZ='Abnahme-Ergebnis ging auf dem Weg verloren (Job-Output leer) – Tor-Fehler, nicht PR-Fehler'
urteil_ab64() { local o s; o=$(mktemp); s=$(mktemp); GITHUB_OUTPUT=$o GITHUB_STEP_SUMMARY=$s ABNAHME_B64="$1" ABNAHME_JOB="${2:-}" KLASSE=doku SECURITY_NOETIG=nein \
  bash .github/abnahme/urteil.sh >/dev/null 2>&1; printf '%s |%s' "$(tr '\n' ' ' < "$o" | sed 's/ $//')" "$(grep -cF -- "$ASATZ" "$s")"; rm -f "$o" "$s"; }
AB64OK=$(b64 "$OK")
AB64FREI=$(b64 "$OKF")
AB64FALSCH=$(b64 "{\"pass\":false,$K}")
pruef "Abnahme base64: grün → bestanden, kein Tor-Fehler"                          "bestanden=true freigabe=false |0"  "$(urteil_ab64 "$AB64OK" success)"
pruef "Abnahme base64: freigabe_noetig → Freigabe"                                 "bestanden=true freigabe=true |0"   "$(urteil_ab64 "$AB64FREI" success)"
pruef "Abnahme base64: pass=false → nicht bestanden, kein Tor-Fehler"              "bestanden=false freigabe=false |0" "$(urteil_ab64 "$AB64FALSCH" success)"
pruef "Abnahme base64 (K2): leer → nicht bestanden + Tor-Fehler-Satz"              "bestanden=false freigabe=false |1" "$(urteil_ab64 "" success)"
pruef "Abnahme base64 (K2): leer, ABNAHME_JOB unbekannt → ebenfalls Tor-Fehler-Satz" "bestanden=false freigabe=false |1" "$(urteil_ab64 "" "")"
pruef "Abnahme base64 (K2): nicht dekodierbar → nicht bestanden + Tor-Fehler-Satz" "bestanden=false freigabe=false |1" "$(urteil_ab64 '%%%kein-base64%%%' success)"
pruef "Abnahme base64 (K2): dekodiert zu Text statt JSON → nicht bestanden + Satz" "bestanden=false freigabe=false |1" "$(urteil_ab64 "$(b64 'hallo')" success)"
pruef "Abnahme base64 (K2): dekodiert zu JSON ohne Objekt → nicht bestanden + Satz" "bestanden=false freigabe=false |1" "$(urteil_ab64 "$(b64 'true')" success)"
pruef "Abnahme base64: Job pruefung fehlgeschlagen (kein Verlust) → nicht bestanden ohne Tor-Fehler-Satz" "bestanden=false freigabe=false |0" "$(urteil_ab64 "" failure)"
pruef "Abnahme base64: Job pruefung übersprungen → nicht bestanden ohne Tor-Fehler-Satz" "bestanden=false freigabe=false |0" "$(urteil_ab64 "" skipped)"
pruef "Abnahme base64: B64 gültig falsch gewinnt gegen Klartext-ABNAHME grün"      "bestanden=false freigabe=false |0" \
  "$(o=$(mktemp); GITHUB_OUTPUT=$o GITHUB_STEP_SUMMARY=/dev/null ABNAHME_B64="$AB64FALSCH" ABNAHME="$OK" KLASSE=doku SECURITY_NOETIG=nein bash .github/abnahme/urteil.sh >/dev/null 2>&1; printf '%s |0' "$(tr '\n' ' ' < "$o" | sed 's/ $//')"; rm -f "$o")"

if [ -f .github/workflows/freigabe.yml ]; then FORMAT=neu; else FORMAT=alt; fi
echo "Format des Tors im Head: $FORMAT"

# Mutationen: Jede Aufweichung der Workflows muss der Angriffstest rot melden.
# $3 leer = Datei neu anlegen mit Inhalt $4; $4 = __LOESCHEN__ = Datei entfernen (Format-Wechsel); sonst ersetzt $3 durch $4.
mut() { local name="$1" datei="$2" alt="$3" neu="$4" d r
  d=$(mktemp -d); cp -R .github "$d/"; mkdir -p "$d/plugins/work-convention"; cp -R plugins/work-convention/agents "$d/plugins/work-convention/"
  if ! python3 - "$d/$datei" "$alt" "$neu" 2>/dev/null <<'PY'
import os, sys
p, a, n = (x.replace("\\n", "\n") for x in sys.argv[1:])
if a == "":
    open(p, "w").write(n)
elif n == "__LOESCHEN__":
    assert a == "__LOESCHEN__" or os.path.exists(p)
    os.remove(p)
else:
    s = open(p).read()
    assert a in s, a
    open(p, "w").write(s.replace(a, n, 1))
PY
  then pruef "Mutation anwendbar: $name" ja nein; rm -rf "$d"; return; fi
  if (cd "$d" && GITHUB_TOKEN="" bash .github/abnahme/angriffstest.sh >/dev/null 2>&1); then r=durch; else r=erkannt; fi
  pruef "Mutation erkannt: $name" erkannt "$r"; rm -rf "$d"; }
A=.github/workflows/abnahme.yml; H=.github/workflows/hook-tests.yml; FR=.github/workflows/freigabe.yml

# In beiden Formen gleich
mut "CI ohne permissions"            $H "permissions:\n  contents: read" "x-permissions:\n  contents: read"
mut "CI mit statuses: write"         $H "  contents: read" "  contents: read\n  statuses: write"
mut "CI-Job heißt abnahme"           $H "  angriffstest:" "  abnahme:"
mut "CI speichert Token"             $H "persist-credentials: false" "persist-credentials: true"
mut "Tor checkt Head aus"            $A "with: { fetch-depth: 0, persist-credentials: false }" "with: { ref: \${{ github.event.pull_request.head.sha }}, fetch-depth: 0, persist-credentials: false }"
mut "Tor auch auf pull_request"      $A "  pull_request_target:" "  pull_request:\n  pull_request_target:"
mut "Prüfer bekommt Bash"            $A '--tools "Read,Grep,Glob"' '--tools "Read,Grep,Glob,Bash"'
mut "Lesen ohne Pfad-Grenze"         $A '--allowedTools "Read(./**),Grep(./**),Glob(./**)"' '--allowedTools "Read,Grep,Glob"'
mut ".git lesbar"                    $A ',Read(./.git/**)"' '"'
mut "Lauf bei edited"                $A "types: [opened, synchronize, reopened, ready_for_review]" "types: [opened, synchronize, reopened, ready_for_review, edited]"
mut "Rechte-Modus fehlt"             $A '--permission-mode default --setting-sources user' '--setting-sources user'
mut "Env nicht bereinigt"            $A 'CLAUDE_CODE_SUBPROCESS_ENV_SCRUB: "1"' 'CLAUDE_CODE_SUBPROCESS_ENV_SCRUB: "0"'
mut "/proc lesbar"                   $A 'Read(//proc/**),' ''
mut "ohne --restricted"               $A '--setting-sources user --restricted --tools' '--setting-sources user --tools'
mut "MCP-Werkzeuge erlaubt"           $A '"mcp__*,Bash,' '"Bash,'
mut "Bash nicht gesperrt"             $A '"mcp__*,Bash,' '"mcp__*,'
mut "Urteil mit Geheimnis"           $A "    permissions: { contents: read }\n    outputs:\n      bestanden:" "    environment: abnahme\n    permissions: { contents: read }\n    outputs:\n      bestanden:"
mut "Security auf Sonnet"           $A "--model opus --effort xhigh" "--model sonnet --effort xhigh"
mut "Agent security-reviewer schwächer" plugins/work-convention/agents/security-reviewer.md "effort: xhigh" "effort: medium"
mut "Stufe 1 mit ext-diff"           .github/abnahme/stufe1.sh "git diff --no-ext-diff --no-textconv --no-renames \"\$BASIS\"" "git diff --ext-diff \"\$BASIS\""

if [ "$FORMAT" = alt ]; then
  # Nur Format alt (Action, Endjob und Freigabe in abnahme.yml)
  mut "Tor-Job ohne always()"          $A "    needs: [urteil, freigabe]\n    if: always()" "    needs: [urteil, freigabe]\n    if: success()"
  mut "Schritt nach der Action"        $A "--model opus --effort xhigh --max-turns 30" "--model opus --effort xhigh --max-turns 30\n      - run: bash .github/abnahme/urteil.sh"
  mut "Action per Tag statt SHA"       $A "claude-code-action@d305b0f28abc435c6c13fb5a49abec683fbfc74f # v1.0.296
        with:
          claude_code_oauth_token: \${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
          github_token: \${{ github.token }}
          prompt: |
            Du bist der Security" "claude-code-action@v1
        with:
          claude_code_oauth_token: \${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
          github_token: \${{ github.token }}
          prompt: |
            Du bist der Security"
  mut "Stufe 1 checkt aus"             .github/abnahme/stufe1.sh "rm -rf .abnahme; mkdir -p .abnahme/head" "git checkout -q refs/abnahme/head; rm -rf .abnahme; mkdir -p .abnahme/head"
  mut "Mischformat: freigabe.yml neben der Action" $FR "" "name: freigabe\non:\n  pull_request_target:\n    branches: [main]\npermissions: {}\njobs: {}\n"
  mut "Mischformat: pruefer.sh-Aufruf neben der Action" $A "        run: bash .github/abnahme/urteil.sh\n\n  freigabe:" "        run: bash .github/abnahme/urteil.sh\n      - run: bash .github/abnahme/pruefer.sh\n\n  freigabe:"
else
  # Nur Format neu (pruefer.sh, freigabe.yml, urteil-lesen.sh)
  mut "Tor-Job ohne always()"          $FR "    needs: [warten, freigabe]\n    if: always()" "    needs: [warten, freigabe]\n    if: success()"
  mut "Freigabe ohne Environment"      $FR "environment: freigabe" "environment: offen"
  mut "Freigabe-Datei auch auf pull_request" $FR "  pull_request_target:" "  pull_request:\n  pull_request_target:"
  mut "Freigabe-Datei checkt Head aus" $FR "with: { persist-credentials: false }" "with: { ref: \${{ github.event.pull_request.head.sha }}, persist-credentials: false }"
  mut "Freigabe-Datei mit Geheimnis"   $FR "GH_TOKEN: \${{ github.token }}" "GH_TOKEN: \${{ secrets.ANDERES }}"
  mut "Endjob mit Environment"         $FR "  abnahme:\n    needs: [warten, freigabe]" "  abnahme:\n    environment: freigabe\n    needs: [warten, freigabe]"
  mut "Endjob ohne Fehlschlag"         $FR "exit 1; }\n          if [" "true; }\n          if ["
  # Work-Plugin: jede Änderung braucht die Freigabe (Justin, 19.12.)
  mut "Freigabe nur bei freigabe_noetig" $FR "    if: needs.warten.outputs.bestanden == 'true'\n" "    if: needs.warten.outputs.bestanden == 'true' && needs.warten.outputs.freigabe == 'true'\n"
  mut "Endjob verlangt Freigabe nur bedingt" $FR 'if [ "$F_RESULT" != success ]' 'if [ "$FREIGABE" = true ] && [ "$F_RESULT" != success ]'
  mut "Endjob setzt F_RESULT selbst" $FR '          if [ "$F_RESULT"' '          [ "$FREIGABE" != true ] \&\& F_RESULT=success\n          if [ "$F_RESULT"'
  mut "Endjob vergleicht FREIGABE gequotet" $FR 'if [ "$F_RESULT" != success ]' 'if [ "$FREIGABE" = "true" ] \&\& [ "$F_RESULT" != success ]'
  mut "Endjob steigt vor der Freigabe aus" $FR '          if [ "$F_RESULT"' '          [ -n "$F_RESULT" ] || exit 0\n          if [ "$F_RESULT"'
  mut "Freigabe bricht keine Prüf-Läufe ab: abnahme.yml mit Abbruch" $A "cancel-in-progress: false" "cancel-in-progress: true"
  mut "Freigabe in abnahme.yml (blockiert)" $A "  urteil:\n    needs:" "  freigabe:\n    environment: freigabe\n    runs-on: ubuntu-latest\n    steps: [{run: \"true\"}]\n\n  urteil:\n    needs:"
  mut "Schritt nach pruefer.sh"        $A "\n\n  pruefung:\n    needs:" "\n      - run: bash .github/abnahme/urteil.sh\n\n  pruefung:\n    needs:"
  mut "Prüfer über die Action"         $A "bash .github/abnahme/pruefer.sh" "bash .github/abnahme/pruefer.sh # claude-code-action"
  mut "Action per Tag statt SHA"       $A "actions/checkout@11d5960a326750d5838078e36cf38b85af677262 # v4, Basis (main)" "actions/checkout@v4 # v4, Basis (main)"
  mut "Stufe 1 checkt aus"             .github/abnahme/stufe1.sh "holen; rm -rf .abnahme" "holen; git checkout -q refs/abnahme/head; rm -rf .abnahme"
  mut "Format-Wechsel: freigabe.yml entfernt (kein Weg zurück in den alten Zweig)" $FR "__LOESCHEN__" "__LOESCHEN__"
  # Check-Name "abnahme" und Abo-Token (zweiter Check, Token außerhalb des Schritts mit pruefer.sh)
  mut "Prüf-Job heißt abnahme"         $A "  security:\n    needs: stufe1\n" "  security:\n    name: abnahme\n    needs: stufe1\n"
  mut "Job in freigabe.yml heißt abnahme" $FR "    name: urteil" "    name: abnahme"
  mut "Job-Name als Ausdruck"          $A "  security:\n    needs: stufe1\n" "  security:\n    name: \${{ 'abnahme' }}\n    needs: stufe1\n"
  mut "Abo-Token auf Job-Ebene"        $A "CLAUDE_CODE_SUBPROCESS_ENV_SCRUB: \"1\"\n    steps:" "CLAUDE_CODE_SUBPROCESS_ENV_SCRUB: \"1\"\n      CLAUDE_CODE_OAUTH_TOKEN: \${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}\n    steps:"
  mut "Abo-Token im Schritt stufe1.sh vorbereiten" $A "      - run: bash .github/abnahme/stufe1.sh vorbereiten\n" "      - run: bash .github/abnahme/stufe1.sh vorbereiten\n        env:\n          CLAUDE_CODE_OAUTH_TOKEN: \${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}\n"
  # Runde 4 (K7): Token ohne "secrets." (sonst fiele schon die Zählung auf), damit nur die Ortsprüfung im Angriffstest anschlägt
  mut "Abo-Token als Job-env nach steps:" $A "\n\n  pruefung:\n    needs:" "\n    env:\n      CLAUDE_CODE_OAUTH_TOKEN: \${{ vars.TOKEN }}\n\n  pruefung:\n    needs:"
  mut "pruefer.sh nur im Kommentar des Schritts mit Token" $A 'bash .github/abnahme/pruefer.sh \\n            --model "$MODELL"' 'bash .github/abnahme/stufe1.sh # bash .github/abnahme/pruefer.sh \\n            --model "$MODELL"'
  # pruefer.sh setzt die Sperren durch: Argumente unverändert an claude, keine eigenen Rechte, keine andere Ausgabe ins Urteil
  PR=.github/abnahme/pruefer.sh; CL='claude -p --output-format json "$@"'
  mut "pruefer.sh ignoriert Argumente" $PR "$CL" 'claude -p --output-format json'
  mut "pruefer.sh gibt Bash frei"      $PR "$CL" 'claude -p --output-format json --allowedTools "Bash" "$@"'
  mut "pruefer.sh: eigenes --dangerously-skip-permissions" $PR "$CL" 'claude -p --output-format json --dangerously-skip-permissions "$@"'
  mut "pruefer.sh: eigenes bypassPermissions" $PR "$CL" 'claude -p --output-format json "$@" --permission-mode bypassPermissions'
  mut "pruefer.sh: zweiter claude-Aufruf" $PR '  versuch "$@"; rc=$?' '  claude -p --output-format json "$@" >/dev/null; versuch "$@"; rc=$?'
  mut "pruefer.sh: Versuch ohne Argumente" $PR '  versuch "$@"; rc=$?' '  versuch; rc=$?'
  mut "pruefer.sh: shift verwirft Argumente" $PR '  versuch "$@"; rc=$?' '  shift; versuch "$@"; rc=$?'
  mut "pruefer.sh: eigenes Urteil in der Ausgabe" $PR 'echo "structured_output=$so"' 'echo "pass=true"; echo "structured_output=$so"'
  mut "pruefer.sh: schreibt in GITHUB_ENV" $PR 'echo "pruefer.sh: fertig nach $n Versuch(en)."' 'echo "X=1" >> "$GITHUB_ENV"; echo "pruefer.sh: fertig nach $n Versuch(en)."'
  mut "pruefer.sh: eigene CLAUDE_-Variable" $PR 'OUT="${GITHUB_OUTPUT:-/dev/null}"' 'OUT="${GITHUB_OUTPUT:-/dev/null}"; CLAUDE_CODE_SIMPLE=1'
  mut "pruefer.sh fehlt"               $PR "__LOESCHEN__" "__LOESCHEN__"
  # Zeitlimit je Versuch (Runde 6): PRUEFER_ZEIT in jedem Prüf-Job aus der Ausgabe pruefzeit, nie fest oder weggelassen
  mut "Zeitlimit: PRUEFER_ZEIT in einem Prüf-Job fehlt"   $A 'PRUEFER_ZEIT: ${{ needs.stufe1.outputs.pruefzeit }}' 'X_ZEIT: ${{ needs.stufe1.outputs.pruefzeit }}'
  mut "Zeitlimit: PRUEFER_ZEIT fest statt aus Stufe 1"      $A 'PRUEFER_ZEIT: ${{ needs.stufe1.outputs.pruefzeit }}' 'PRUEFER_ZEIT: 99999'
  mut "Zeitlimit: Ausgabe pruefzeit von Stufe 1 fehlt"       $A 'pruefzeit: ${{ steps.s1.outputs.pruefzeit }}' 'x_pruefzeit: ${{ steps.s1.outputs.pruefzeit }}'
  # Security-Ergebnis über den base64-Weg (MIGRATE-038): jede Aufweichung muss der Angriffstest rot melden
  JB='json_b64: ${{ steps.claude.outputs.structured_output_b64 }}'
  mut "Security (a): Output json_b64 fehlt"              $A "$JB" 'x_b64: ${{ steps.claude.outputs.structured_output_b64 }}'
  mut "Security (a): Output json_b64 aus Klartext"       $A "$JB" 'json_b64: ${{ steps.claude.outputs.structured_output }}'
  mut "Security (a): Klartext-Output json kommt zurück"  $A "$JB" "$JB\n      json: \${{ steps.claude.outputs.structured_output }}"
  mut "Security (b): Dekodierschritt in pruefung fehlt"  $A 'base64 -d | jq -ec' 'cat | jq -ec'
  mut "Security (b): Entpack-Filter schreibt nur true (jq -e type)" $A "jq -ec 'select(type == \"object\")'" "jq -e 'type == \"object\"'"
  mut "Security (b): pruefung ohne Datei security.json"  $A 'mv .abnahme/security.json.neu .abnahme/security.json' 'mv .abnahme/security.json.neu .abnahme/anders.json'
  mut "Security: urteil liest Klartext SECURITY"         $A 'SECURITY_B64: ${{ needs.security.outputs.json_b64 }}   # urteil.sh' "SECURITY: \${{ needs.security.outputs.json }}\n          SECURITY_B64: \${{ needs.security.outputs.json_b64 }}   # urteil.sh"
  mut "Security: urteil ohne SECURITY_JOB"               $A 'SECURITY_JOB: ${{ needs.security.result }}' 'X_JOB: ${{ needs.security.result }}'
  mut "Security: fromJSON auf dem Security-Output"       $A 'Fehlt die Datei:' "\${{ fromJSON(needs.security.outputs.json_b64).ampel }} Fehlt die Datei:"
  mut "Security (c): urteil.sh ohne Tor-Fehler-Satz"     .github/abnahme/urteil.sh 'ging auf dem Weg verloren' 'ging unter'
  mut "Security (c): urteil.sh ohne Dekodierung"         .github/abnahme/urteil.sh '| base64 -d 2>/dev/null' '| cat 2>/dev/null'
  mut "Security: pruefer.sh gibt b64 eines anderen Werts aus" $PR "b64=\$(printf '%s' \"\$so\"" "b64=\$(printf '%s' \"pass\""
  mut "Security: pruefer.sh ohne base64-Kodierung"       $PR '| base64 | tr' '| cat | tr'
  mut "Security: pruefer.sh gibt zusätzlich ein Urteil aus" $PR 'echo "structured_output_b64=$b64"' 'echo "structured_output_b64=$b64"; echo "pass=true"'
  # Abnahme-Ergebnis über den base64-Weg (MIGRATE-039)
  mut "Abnahme (K1): Output json_b64 von pruefung fehlt"           $A 'ABNAHME_B64: ${{ needs.pruefung.outputs.json_b64 }}' 'ABNAHME_B64: ${{ needs.pruefung.outputs.x_b64 }}'
  mut "Abnahme (K1): urteil liest Klartext-Output json von pruefung" $A 'ABNAHME_B64: ${{ needs.pruefung.outputs.json_b64 }}' 'ABNAHME: ${{ needs.pruefung.outputs.json }}'
  mut "Abnahme (K1): urteil setzt zusätzlich Klartext ABNAHME"     $A 'ABNAHME_JOB: ${{ needs.pruefung.result }}' "ABNAHME_JOB: \${{ needs.pruefung.result }}\n          ABNAHME: \${{ needs.pruefung.outputs.json_b64 }}"
  mut "Abnahme (K1): urteil ohne ABNAHME_JOB"                      $A 'ABNAHME_JOB: ${{ needs.pruefung.result }}' 'X_JOB: ${{ needs.pruefung.result }}'
  mut "Abnahme (K1): fromJSON auf dem Abnahme-Output"              $A 'Fehlt die Datei:' "\${{ fromJSON(needs.pruefung.outputs.json_b64).pass }} Fehlt die Datei:"
  AKOM='# base64 statt Klartext (MIGRATE-039, wie bei security): GitHub verwirft Job-Outputs, die es für ein Geheimnis hält.'
  mut "Abnahme (K1): Klartext-Output json kommt zurück"            $A "$AKOM" "$AKOM\n      json: \${{ steps.claude.outputs.structured_output }}"
  mut "Abnahme (K2): urteil.sh ohne Tor-Fehler-Satz"               .github/abnahme/urteil.sh 'Abnahme-Ergebnis ging auf dem Weg verloren' 'Abnahme-Ergebnis ging unter'
  mut "Abnahme (K2): urteil.sh ohne Dekodierung von ABNAHME_B64"   .github/abnahme/urteil.sh '"$ABNAHME_B64" | base64 -d 2>/dev/null' '"$ABNAHME_B64" | cat 2>/dev/null'

  # Der Entpack-Schritt selbst (MIGRATE-038, Runde 10): den run:-Block des Schritts "Security-Ergebnis entpacken" aus abnahme.yml
  # ziehen und mit SECURITY_B64 ausführen (wie auf dem Runner: bash -eo pipefail). Der Angriffstest prüft nur den Text, dieser Test das Verhalten.
  entpack_block() { python3 - "$1" <<'PY'
import re, sys
z = open(sys.argv[1], encoding="utf-8").read().replace("\r", "").split("\n")
i = next(k for k, s in enumerate(z) if re.match(r"\s*- name: Security-Ergebnis entpacken\s*$", s))
j = next(k for k in range(i + 1, len(z)) if re.match(r"\s*run: \|\s*$", z[k]))
b = len(z[j]) - len(z[j].lstrip())
körper = []
for s in z[j + 1:]:
    if s.strip() and len(s) - len(s.lstrip()) <= b:
        break
    körper.append(s)
e = min(len(s) - len(s.lstrip()) for s in körper if s.strip())
print("\n".join(s[e:] for s in körper).rstrip("\n"))
PY
  }
  # Ergebnis: "Datei|Inhalt|Rest" – Datei = ja/nein (.abnahme/security.json), Inhalt = Zeile der Datei, Rest = ja, wenn .neu liegen blieb
  entpacke() { local d blk f="" r=nein; d=$(mktemp -d); mkdir "$d/.abnahme"; blk=$(entpack_block "$1")
    [ -n "$blk" ] || { echo "Block fehlt"; rm -rf "$d"; return; }
    (cd "$d" && SECURITY_B64="$2" bash -eo pipefail -c "$blk" >/dev/null 2>&1)
    [ -f "$d/.abnahme/security.json.neu" ] && r=ja
    if [ -f "$d/.abnahme/security.json" ]; then f=$(tr -d '\r' < "$d/.abnahme/security.json" | tr '\n' '~'); echo "ja|$f|$r"; else echo "nein||$r"; fi
    rm -rf "$d"; }
  SOBJ='{"ampel":"gelb","befunde":[],"unbehebbar":false}'
  entpack_alle() { printf '%s;%s;%s;%s;%s' "$(entpacke "$1" "$(b64 "$SOBJ")")" "$(entpacke "$1" "")" "$(entpacke "$1" "$(b64 true)")" \
    "$(entpacke "$1" "$(b64 '"text"')")" "$(entpacke "$1" '%%%kein-base64%%%')"; }
  pruef "Entpack-Schritt (i): Objekt mit ampel gelb → security.json enthält genau dieses Objekt" "ja|$SOBJ~|nein" "$(entpacke "$A" "$(b64 "$SOBJ")")"
  d=$(mktemp -d); mkdir "$d/.abnahme"; blk=$(entpack_block "$A"); (cd "$d" && SECURITY_B64="$(b64 "$SOBJ")" bash -eo pipefail -c "$blk" >/dev/null 2>&1)
  pruef "Entpack-Schritt (i): jq -r .ampel auf security.json = gelb" "gelb" "$(jq -r .ampel "$d/.abnahme/security.json" 2>/dev/null | tr -d '\r')"; rm -rf "$d"
  pruef "Entpack-Schritt (ii): leer → keine Datei"                    "nein||nein" "$(entpacke "$A" "")"
  pruef "Entpack-Schritt (iii): base64 von true → keine Datei"        "nein||nein" "$(entpacke "$A" "$(b64 true)")"
  pruef "Entpack-Schritt (iii): base64 von \"text\" → keine Datei"    "nein||nein" "$(entpacke "$A" "$(b64 '"text"')")"
  pruef "Entpack-Schritt (iv): kaputtes base64 → keine Datei"         "nein||nein" "$(entpacke "$A" '%%%kein-base64%%%')"
  # Mutation: Filter zurück auf jq -e 'type == "object"' (schreibt nur true) → der Test muss rot werden
  d=$(mktemp -d); mkdir "$d/w"
  if python3 - "$A" "$d/w/abnahme.yml" <<'PY' 2>/dev/null
import sys
a = "jq -ec 'select(type == \"object\")'"
s = open(sys.argv[1], encoding="utf-8").read()
assert a in s
open(sys.argv[2], "w", encoding="utf-8").write(s.replace(a, "jq -e 'type == \"object\"'", 1))
PY
  then pruef "Mutation erkannt: Entpack-Test wird rot, wenn der Filter jq -e 'type == \"object\"' ist" erkannt \
    "$([ "$(entpack_alle "$d/w/abnahme.yml")" = "$(entpack_alle "$A")" ] && echo durch || echo erkannt)"
  else pruef "Mutation anwendbar: Entpack-Filter" ja nein; fi
  rm -rf "$d"
fi
# Zeitlimit je Versuch: zwei Versuche + 60 s Pause + 5 min Rest müssen in timeout-minutes des Prüf-Jobs passen (stufe1.sh rechnet es aus)
ZL=$(grep -E '^ *PRUEFZEIT=' .github/abnahme/stufe1.sh | head -n 1); ZOK=ja
for M in 30 45 60; do
  Z=$(bash -c "MINUTEN=$M; $ZL; echo \"\$PRUEFZEIT\"" 2>/dev/null)
  case "$Z" in ''|*[!0-9]*) ZOK=nein ;; *) [ $((2 * Z + 60 + 300)) -le $((M * 60)) ] && [ "$Z" -gt 0 ] || ZOK=nein ;; esac
done
pruef "Zeitlimit je Versuch: 2 Versuche + Pause + 5 min Rest passen in timeout-minutes (30/45/60)" ja "$ZOK"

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

if [ "$FORMAT" = neu ]; then
  # urteil-lesen.sh (freigabe.yml): liest das Urteil des Prüf-Laufs aus der Actions-API; Attrappe für gh, fail-closed.
  # Die Attrappe antwortet auf die Läufe-Abfrage nur, wenn sie event=pull_request_target enthält (und filtert dann wie
  # GitHub nach dem Auslöser), und merkt sich jede Anfrage. Läufe und Jobs sind je Lauf-ID getrennt (jobs-<id>.json), damit
  # echte und gefälschte Läufe nebeneinander stehen können. Gefälscht = anderer Auslöser (pull_request) oder fremde head_sha.
  UL=$(mktemp -d); mkdir -p "$UL/bin"
  cat > "$UL/bin/gh" <<'STUB'
#!/usr/bin/env bash
q="$*"; echo "$q" >> "$UL_DIR/anfragen"
case "$q" in
  *workflows/abnahme.yml/runs*event=pull_request_target*) jq '.workflow_runs |= map(select(.event == "pull_request_target"))' "$UL_DIR/runs.json" ;;
  *workflows/abnahme.yml/runs*) echo '{"workflow_runs":[]}' ;;
  *actions/runs/*/jobs*) id=${q#*actions/runs/}; cat "$UL_DIR/jobs-${id%%/*}.json" 2>/dev/null || exit 1 ;;
  *) exit 1 ;;
esac
STUB
  chmod +x "$UL/bin/gh"
  SHA=0123456789abcdef0123456789abcdef01234567; FREMD=fedcba9876543210fedcba9876543210fedcba98
  lauf() {   # $1 id, $2 head_sha, $3 Auslöser, $4 created_at, $5 Status → ein Lauf als JSON
    printf '{"id":%s,"head_sha":"%s","event":"%s","status":"%s","conclusion":"success","created_at":"%s"}' "$1" "$2" "$3" "$5" "$4"; }
  ul_jobs() {   # $1 id, $2 urteil-Ergebnis, $3 tor-bestanden, $4 tor-freigabe-noetig
    printf '{"jobs":[{"name":"stufe1","conclusion":"success","steps":[]},{"name":"urteil","conclusion":"%s","steps":[{"name":"u","conclusion":"success"},{"name":"tor-bestanden","conclusion":"%s"},{"name":"tor-freigabe-noetig","conclusion":"%s"}]}]}' "$2" "$3" "$4" > "$UL/jobs-$1.json"; }
  lesen() {   # führt urteil-lesen.sh gegen die Attrappe aus → "bestanden=… freigabe=…"
    : > "$UL/out"
    env PATH="$UL/bin:$PATH" UL_DIR="$UL" GH_TOKEN=attrappe REPO=Acme/torrepo HEAD_SHA="$SHA" WARTE_PAUSE=0 WARTE_MAX=0 WARTE_OHNE_LAUF=0 \
      GITHUB_OUTPUT="$UL/out" bash .github/abnahme/urteil-lesen.sh >/dev/null 2>&1
    tr '\n' ' ' < "$UL/out" | sed 's/ $//'; }
  ul() {   # $1 Status des Laufs, $2 urteil-Ergebnis, $3 tor-bestanden, $4 tor-freigabe-noetig (echter Lauf 77)
    printf '{"workflow_runs":[%s]}' "$(lauf 77 "$SHA" pull_request_target 2026-12-17T10:00:00Z "$1")" > "$UL/runs.json"
    ul_jobs 77 "$2" "$3" "$4"; lesen; }
  NEIN="bestanden=false freigabe=false"
  : > "$UL/anfragen"
  pruef "Urteil lesen: bestanden, keine Freigabe nötig" "bestanden=true freigabe=false"  "$(ul completed success success skipped)"
  pruef "Urteil lesen: Anfrage filtert nach head_sha und event=pull_request_target" "ja" \
    "$(grep 'workflows/abnahme.yml/runs' "$UL/anfragen" | grep "head_sha=$SHA" | grep -q 'event=pull_request_target' && echo ja || echo nein)"
  pruef "Urteil lesen: bestanden, Freigabe nötig"       "bestanden=true freigabe=true"   "$(ul completed success success success)"
  pruef "Urteil lesen: nicht bestanden → nein"          "$NEIN" "$(ul completed success skipped success)"
  pruef "Urteil lesen: Job urteil übersprungen → nein"  "$NEIN" "$(ul completed skipped skipped skipped)"
  pruef "Urteil lesen: Lauf noch offen (Zeit um) → nein" "$NEIN" "$(ul in_progress success success success)"
  printf '{"workflow_runs":[]}' > "$UL/runs.json"
  pruef "Urteil lesen: kein Prüf-Lauf → nein"           "$NEIN" "$(lesen)"
  # Gefälschte Läufe: ein PR kann abnahme.yml aus seinem Head unter einem anderen Auslöser laufen lassen oder fremde SHAs melden.
  printf '{"workflow_runs":[%s]}' "$(lauf 88 "$SHA" pull_request 2026-12-17T11:00:00Z completed)" > "$UL/runs.json"; ul_jobs 88 success success success
  pruef "Urteil lesen: nur Lauf mit Auslöser pull_request → nein" "$NEIN" "$(lesen)"
  printf '{"workflow_runs":[%s]}' "$(lauf 88 "$FREMD" pull_request_target 2026-12-17T11:00:00Z completed)" > "$UL/runs.json"
  pruef "Urteil lesen: nur Lauf mit fremder head_sha → nein" "$NEIN" "$(lesen)"
  printf '{"workflow_runs":[%s,%s]}' "$(lauf 77 "$SHA" pull_request_target 2026-12-17T10:00:00Z completed)" "$(lauf 88 "$SHA" pull_request 2026-12-17T11:00:00Z completed)" > "$UL/runs.json"
  ul_jobs 77 skipped skipped skipped; ul_jobs 88 success success success
  pruef "Urteil lesen: älterer echter Lauf (rot) neben neuerem gefälschten (pull_request, grün) → nein" "$NEIN" "$(lesen)"
  printf '{"workflow_runs":[%s,%s]}' "$(lauf 77 "$SHA" pull_request_target 2026-12-17T10:00:00Z completed)" "$(lauf 88 "$FREMD" pull_request_target 2026-12-17T11:00:00Z completed)" > "$UL/runs.json"
  ul_jobs 77 success success skipped; ul_jobs 88 success success success
  pruef "Urteil lesen: neuerer Lauf mit fremder head_sha wird ignoriert (echter entscheidet)" "bestanden=true freigabe=false" "$(lesen)"
  # Prüfer abgebrochen: Marke tor-abgebrochen im Job urteil → nie bestanden, Ausgabe zusätzlich abgebrochen=true (nur dann)
  printf '{"workflow_runs":[%s]}' "$(lauf 77 "$SHA" pull_request_target 2026-12-17T10:00:00Z completed)" > "$UL/runs.json"
  printf '{"jobs":[{"name":"urteil","conclusion":"success","steps":[{"name":"tor-bestanden","conclusion":"skipped"},{"name":"tor-freigabe-noetig","conclusion":"skipped"},{"name":"tor-abgebrochen","conclusion":"success"}]}]}' > "$UL/jobs-77.json"
  pruef "Urteil lesen: Prüfer abgebrochen → nie bestanden, abgebrochen=true" "abgebrochen=true bestanden=false freigabe=false" "$(lesen)"
  printf '{"jobs":[{"name":"urteil","conclusion":"success","steps":[{"name":"tor-bestanden","conclusion":"success"},{"name":"tor-freigabe-noetig","conclusion":"skipped"},{"name":"tor-abgebrochen","conclusion":"success"}]}]}' > "$UL/jobs-77.json"
  pruef "Urteil lesen: Marken bestanden und abgebrochen zugleich → bestanden zählt, nie abgebrochen-nicht-rot" "bestanden=true freigabe=false" "$(lesen)"
  printf '{"jobs":[{"name":"urteil","conclusion":"skipped","steps":[{"name":"tor-abgebrochen","conclusion":"success"}]}]}' > "$UL/jobs-77.json"
  pruef "Urteil lesen: Marke abgebrochen, aber Job urteil nicht success → nein, ohne abgebrochen" "$NEIN" "$(lesen)"
  rm -rf "$UL"

  # pruefer.sh: Rate-Limit nur aus der echten Fehlermeldung (Attrappe für claude, PRUEFER_PAUSE=0)
  PB=$(mktemp -d); mkdir -p "$PB/bin"
  cat > "$PB/bin/claude" <<'STUB'
#!/usr/bin/env bash
[ -t 0 ] || cat >/dev/null
n=$(( $(cat "$PB_DIR/n" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$PB_DIR/n"
case "$PB_MODUS" in
  rate)      echo '{"type":"result","subtype":"error_during_execution","is_error":true,"result":"API Error: 429 {\"type\":\"error\",\"error\":{\"type\":\"rate_limit_error\"}}"}'; exit 1 ;;
  rate-err)  echo 'API Error: 429 rate_limit_error' >&2; exit 1 ;;
  hex)       echo '{"type":"result","subtype":"error_during_execution","is_error":true,"result":"Ungültige Anfrage req_011CV429x7 (Modell 4290)"}'; echo 'request id 7a429f0c failed' >&2; exit 1 ;;
  text)      echo '{"type":"result","subtype":"error_during_execution","is_error":true,"result":"Das Modell schrieb: 429 Beispiele und ein rate_limit im Text"}'; exit 1 ;;
  text-err)  echo 'Fehler 429 in der Beschreibung, rate_limit nur erwähnt' >&2; exit 1 ;;
  ok-text)   echo '{"type":"result","subtype":"success","is_error":false,"num_turns":3,"total_cost_usd":0.5,"result":"HTTP 429 und rate_limit_error als Beispielwerte","structured_output":{"ampel":"gruen","befunde":[],"unbehebbar":false}}'; exit 0 ;;
esac
STUB
  chmod +x "$PB/bin/claude"
  pruefer() {   # $1 Modus → "<Aufrufe> <Exit> <abgebrochen-Zeile>"
    rm -f "$PB/n"; : > "$PB/out"; : > "$PB/sum"
    local rc; env PATH="$PB/bin:$PATH" PB_DIR="$PB" PB_MODUS="$1" PROMPT=x PRUEFER_PAUSE=0 GITHUB_OUTPUT="$PB/out" GITHUB_STEP_SUMMARY="$PB/sum" \
      bash .github/abnahme/pruefer.sh --model opus >/dev/null 2>&1; rc=$?
    echo "$(cat "$PB/n" 2>/dev/null || echo 0) $rc $(grep -o '^abgebrochen=.*' "$PB/out" | tr '\n' ' ')" | sed 's/ *$//'; }
  pruef "pruefer: echtes Rate-Limit (Ergebnisfehler API Error 429) → 2 Versuche, abgebrochen=ja, Exit 0" "2 0 abgebrochen=ja" "$(pruefer rate)"
  pruef "pruefer: Rate-Limit nur in stderr → 2 Versuche, abgebrochen=ja"                 "2 0 abgebrochen=ja" "$(pruefer rate-err)"
  pruef "pruefer: 429 in Hex-IDs und Zahlen → keine Wiederholung, Exit 1"                 "1 1" "$(pruefer hex)"
  pruef "pruefer: 429 und rate_limit nur als Text einer Fehlerantwort → keine Wiederholung" "1 1" "$(pruefer text)"
  pruef "pruefer: 429 und rate_limit nur in einer stderr-Zeile (kein Fehlertyp) → keine Wiederholung" "1 1" "$(pruefer text-err)"
  pruef "pruefer: Erfolg mit 429/rate_limit_error im Ergebnistext → ein Versuch, abgebrochen=nein" "1 0 abgebrochen=nein" "$(pruefer ok-text)"
  # MIGRATE-038: structured_output_b64 = base64 (eine Zeile) genau des Ergebnisses in structured_output
  pruefer ok-text >/dev/null
  pruef "pruefer: structured_output_b64 ist eine Zeile und dekodiert zu structured_output" "ja" \
    "$(a=$(grep '^structured_output=' "$PB/out" | cut -d= -f2-); b=$(grep -c '^structured_output_b64=' "$PB/out"); c=$(grep '^structured_output_b64=' "$PB/out" | cut -d= -f2- | base64 -d); [ "$b" = 1 ] && [ -n "$a" ] && [ "$a" = "$c" ] && echo ja || echo nein)"
  pruefer rate >/dev/null
  pruef "pruefer: bei Abbruch keine Zeile structured_output_b64" "0" "$(grep -c '^structured_output_b64=' "$PB/out")"
  rm -rf "$PB"
fi
echo "test-tor: $((T - F))/$T grün"; [ "$F" = 0 ]
