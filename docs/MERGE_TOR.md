# Merge-Tor (v3.0)

**Gemergt wird nur mit grünem Check `abnahme`.** Ihn setzt allein der Workflow [`.github/workflows/abnahme.yml`](../.github/workflows/abnahme.yml) aus `main`. Das Ruleset verlangt ihn von GitHub Actions (`integration_id` 15368). Die Sessions arbeiten mit einem Token ohne Rechte auf Commit-Status, Workflows und Administration. Damit kann keine Session das Tor öffnen: kein gefälschter Status, kein geänderter Workflow, kein Merge über API, `eval` oder Web-Oberfläche.

## Ablauf für jeden neuen Commit eines PRs

| Stufe | Was | Wer |
|---|---|---|
| 1 deterministisch | Pflicht-Checks des Heads grün (`validate-manifests`, `hook-tests`, `shellcheck`, `angriffstest`) · Gitleaks über **alle** PR-Commits · PR-Text mit `Akzeptanzkriterien`, `Getestet`, `Nicht getestet` · Pfadklasse | [`stufe1.sh`](../.github/abnahme/stufe1.sh), ohne Modell |
| 2 unabhängig | Klasse `doku` (Doku, Skills, Evals): Sonnet, 15 Züge. Klasse `code` (hooks/, scripts/, .github/, agents/, alles außer Doku/Skills): Security-Durchgang mit Opus/`xhigh`, Abnahme mit Opus/high, je 30 Züge. Sonnet nur für reine Doku- und Skill-Texte. Klasse `tor` (`.github/`, Prüf-Agents): wie `code`, dazu immer die Freigabe des Menschen | `claude-code-action` mit Abo-Token aus Environment `abnahme`; Auftrag aus [`agents/abnahme.md`](../plugins/work-convention/agents/abnahme.md) und [`agents/security-reviewer.md`](../plugins/work-convention/agents/security-reviewer.md); nur `Read`, `Grep`, `Glob`, `git show/diff/log`; Ausgabe per `--json-schema` |
| Urteil | fail-closed: `pass` muss `true` sein, jedes Kriterium `erfuellt`, Security nicht rot | [`urteil.sh`](../.github/abnahme/urteil.sh), Zusammenfassung im Job |
| Freigabe | nur bei „Merge = Scharfschalten“, unbehebbarem Security-Befund oder Klasse `tor`: Klick des Menschen in Environment `freigabe` | Mensch |
| Check `abnahme` | läuft immer (`if: always()`, nie „skipped“ = grün), grün nur bei bestandenem Urteil plus nötiger Freigabe | Job `abnahme` |

Sicherheit: `pull_request_target` nimmt den Workflow aus `main`, nie aus dem PR. Der Head wird nie ausgecheckt und nie ausgeführt; seine Objekte werden nur geholt (`git fetch`) und gelesen. PR-Text und Code sind für den Prüfer Daten, keine Anweisungen. Restrisiko: Ein Prüf-Modell lässt sich über PR-Text beeinflussen. Deshalb sind Tests, Gitleaks und Belege deterministisch (Stufe 1), und das Urteil braucht jedes Kriterium.

Lokal bleibt nur Komfort: [`merge-komfort.sh`](../plugins/work-convention/hooks/merge-komfort.sh) erinnert bei `gh pr merge` an PR-Nummer, `--match-head-commit` und den grünen Check. Er ist keine Sicherheitsgrenze, die ist GitHub.

## Einrichten (einmal, nur der Admin – 2 Minuten)
1. **Session-Token:** github.com → Settings → Developer settings → Fine-grained tokens → nur dieses Repo (und weitere Empire-Repos), Rechte **Contents: Read and write**, **Pull requests: Read and write**, **Metadata: Read**, sonst nichts. Als `GH_TOKEN` für die Sessions setzen (z. B. `~/.zshenv`), danach `gh auth logout`, damit das alte Admin-Token nicht mehr greift. **Jeder Rechner mit Admin-Konto braucht das, also auch Patricks.** Der Healthcheck warnt, solange ein Token Status- oder Admin-Recht hat.
2. **Abo-Token für die Prüfung:** `claude setup-token` im Terminal. Repo → Settings → Environments → `abnahme` anlegen, Deployment branches: nur `main`, Secret `CLAUDE_CODE_OAUTH_TOKEN` = das Token. Environment `freigabe` anlegen, Required reviewers: Justin („Prevent self-review“ aus, denn die PRs laufen unter seinem Konto), Deployment branches: nur `main`.
3. **Ruleset:** `bash plugins/work-convention/scripts/github-merge-tor.sh KornmuellerConsulting/work-convention-plugin --anwenden` (mit Admin-Rechten). Setzt `abnahme` auf `integration_id` 15368, behält alle Regeln und sperrt Force-Push und Löschen von `main`.
4. **Gegenprobe:** `GH_TOKEN=<Session-Token> bash .github/abnahme/gegenprobe.sh`. Muss `0 Lücke(n)` melden.

Reihenfolge beim Umstieg: Der PR, der `abnahme.yml` einführt, läuft noch über die alte Abnahme, denn `pull_request_target` nimmt den Workflow aus `main`. Schritt 3 erst nach dessen Merge.

## Für andere Repos
`.github/workflows/abnahme.yml` und `.github/abnahme/` kopieren und `PFLICHT_CHECKS` in `stufe1.sh` an die eigene CI anpassen. Dann die Schritte 2 bis 4 wiederholen. Ohne Workflow prüft `/abnahme` lokal mit frischen Subagenten und setzt den Status von Hand. Das ist schwächer, der Healthcheck meldet es.

## Belege und Tests
- `bash .github/abnahme/angriffstest.sh`: statische Regeln aller Workflows; in CI zusätzlich der Versuch, Status, Check und Merge mit dem Token eines PR-Laufs zu setzen (muss 403 sein).
- `bash .github/abnahme/test-tor.sh`: Urteil fail-closed (13 Fälle) und 10 Mutationen, die der Angriffstest finden muss.
- `gegenprobe.sh`: echte Angriffe mit dem Session-Token gegen einen Wegwerf-PR, darunter alle bekannten Umgehungen der alten Wache.
