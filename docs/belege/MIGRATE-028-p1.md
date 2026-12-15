# Belege MIGRATE-028 (v4 P1 Routing)

Nur Summen und Exit-Codes, keine Kosten, keine Namen von Verbindungen.

## Tests (lokal, Stand vor dem Push)
| Lauf | Ergebnis |
|---|---|
| `hooks/tests/test-p1-opus.sh` (unverändert, `sha256sum -c .opus-tests/MIGRATE-028.sha256` OK) | 49/49 |
| `hooks/tests/test-runner.sh` (ruft `test-p1-opus.sh` und die Hash-Prüfung mit auf) | 253/253 (219 vorher, 34 neu) |
| `uebergang/tests/test-merge-wache.sh`, `test-notification-push.sh` | Fail: 0 |
| `.github/abnahme/test-tor.sh`, `angriffstest.sh` (Teil 1) | 39/39, 0 Fehler |
| `claude plugin validate plugins/work-convention` | bestanden |
| `shellcheck` (CI-Stufen) | ohne Befund. SC2337 in `test-p1-opus.sh` (C4: `grep -q` hinter einer Pipe unter `pipefail`) hat die HQ in der Testdatei behoben (Here-String statt Pipe, Hash neu); Gegenprobe: `scout` mit `Edit` → C4 rot. Keine `.shellcheckrc`-Ausnahme. |
| `healthcheck.sh` | keine ❌; ⚠️ nur für Sollwerte, die der Mensch noch setzt (Standardmodell, `CLAUDE_CODE_SUBAGENT_MODEL`) |

## Verifizier-Lauf (`scripts/routing-verifizieren.sh`)
- Agenten gegen die Soll-Tabelle: 11 von 11 auf Soll (Prüfer Opus, builder/debugger/tester/researcher/reviewer Sonnet, runner/scout Haiku/low).
- Bau-Session: Diese Session, Transkript, Modell-ID der letzten Antwort `claude-sonnet-5-5`, Soll `sonnet` ✅.
- Gegenprobe: dasselbe Transkript gegen Soll `opus` → ❌ (Exit 1); der Verifizierer unterscheidet also.
- HQ auf Opus (geliefert von der HQ, 15.12.): `--session HQ=opus=<HQ-Transkript>` → `✅ HQ Soll opus, Ist claude-opus-5-5`, „12 / 12 auf Soll“; Gegenprobe gegen Soll `sonnet` → Exit 1.

## Ende-zu-Ende der Wachen (echtes Transkript dieser Sonnet-Session, `rollen_wache=block`)
1. `rolle=bau`, Edit auf `hooks/guards.sh` (kritisch) mit gültigem Manifest: Exit 0.
2. Edit auf den gelisteten Opus-Test: Exit 2 („bleibt unverändert“).
3. Rolle-Datei verlangt Opus, Ist ist Sonnet: Exit 2 mit Soll und Ist in der Meldung.
4. Standard (`warn`): Exit 0 mit einem Hinweis (`additionalContext`).

## Gegenproben der Verbrauchs-Fixes (alter Code gegen dieselben Daten)
- Startlast am Folgetag einer mehrtägigen Session: alt 300 (falsch), neu 0.
- `p90 --ab` nach dem Stichtag weiterlaufende Altsession: alt 1 Session (falsch), neu 0.
