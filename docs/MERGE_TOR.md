# Merge-Tor (v3.0)

**Gemergt wird nur mit grünem Check `abnahme`.** Ihn setzt allein der Workflow [`.github/workflows/abnahme.yml`](../.github/workflows/abnahme.yml) aus `main`. Das Ruleset verlangt ihn von GitHub Actions (`integration_id` 15368). Die Sessions arbeiten mit einem Token ohne Rechte auf Commit-Status, Workflows und Administration. Damit kann keine Session das Tor öffnen: kein gefälschter Status, kein geänderter Workflow, kein Merge über API, `eval` oder Web-Oberfläche.

## Ablauf für jeden neuen Commit eines PRs

| Job | Was | Rechte |
|---|---|---|
| `stufe1` (deterministisch) | Pflicht-Checks des Heads grün (`validate-manifests`, `hook-tests`, `shellcheck`, `angriffstest`) · Gitleaks über **alle** PR-Commits (`--ignore-gitleaks-allow`) · PR-Text mit `Akzeptanzkriterien`, `Getestet`, `Nicht getestet` · Pfadklasse | kein Geheimnis, nur lesend · [`stufe1.sh pruefen`](../.github/abnahme/stufe1.sh) |
| `security` (nur Klasse `code`/`tor`) | Security-Prüfung, Opus/`xhigh`, 30 Züge, Auftrag aus [`agents/security-reviewer.md`](../plugins/work-convention/agents/security-reviewer.md) | Environment `abnahme` (Abo-Token, nur `main`) |
| `pruefung` | Abnahme gegen die Akzeptanzkriterien, Auftrag aus [`agents/abnahme.md`](../plugins/work-convention/agents/abnahme.md). Klasse `doku` (docs/, templates/, README, CHANGELOG, DECISIONS, evals/): Sonnet/medium, 15 Züge; sonst Opus/high, 30 Züge | Environment `abnahme` |
| `urteil` | fail-closed: `pass` muss `true` sein, jedes Kriterium `erfuellt`, Security nicht rot; Klasse `tor` verlangt die Freigabe | frischer Checkout der Basis, kein Geheimnis, bekommt nur JSON · [`urteil.sh`](../.github/abnahme/urteil.sh) |
| `freigabe` | nur bei „Merge = Scharfschalten“, unbehebbarem Security-Befund oder Klasse `tor` (`.github/`, `.claude/`, `.mcp.json`, `.gitleaks*`, `CLAUDE.md`, Prüf-Agents): Klick des Menschen | Environment `freigabe` mit Pflicht-Prüfer |
| `abnahme` (Pflicht-Check) | läuft immer (`if: always()`, nie „skipped“ = grün), grün nur bei bestandenem Urteil plus nötiger Freigabe | keine |

**Warum der Prüfer nicht ausbrechen kann.** Jeder Prüf-Job checkt nur die Basis aus. [`stufe1.sh vorbereiten`](../.github/abnahme/stufe1.sh) holt die Head-Objekte und schreibt `diff.patch`, `files.txt`, `commits.txt`, `pr.md` und den Rohinhalt der geänderten Dateien nach `.abnahme/head/`. Das geschieht per `git cat-file blob` ohne Symlinks, ohne `.gitattributes`-Wirkung und mit `--no-ext-diff --no-textconv`. Der Prüfer hat kein Bash, nur `Read,Grep,Glob` im Arbeitsordner. `/proc`, `/sys` und `.git` sind verboten. `--permission-mode default` überschreibt den `auto`-Modus der Action, die eigene `claude_args` zuletzt anhängt; damit wird alles abgelehnt, was keine Regel erlaubt. `--setting-sources user` lädt keine Projekt-Settings, und `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB` ist gesetzt. Die Action ist der letzte Schritt ihres Jobs. Security und Abnahme laufen auf getrennten Runnern, das Urteil auf einem dritten mit frischem Checkout. Keiner kann Dateien des anderen ändern. Restrisiko: Ein Prüf-Modell lässt sich über PR-Text beeinflussen. Deshalb sind Tests, Gitleaks und Belege deterministisch (Stufe 1), und das Urteil braucht jedes Kriterium.

**Belegte Action-Schnittstelle** (claude-code-action v1.0.296, per SHA gepinnt): Eingaben `prompt`, `claude_code_oauth_token`, `github_token`, `claude_args` stehen in `action.yml`. Ausgabe `structured_output` ist laut `docs/usage.md` („Structured Outputs“) und `base-action/README.md` (Outputs) belegt; ist sie leer, wertet das Urteil fail-closed. `--permission-mode` in `claude_args` gewinnt laut `src/modes/agent/index.ts` („The user's come last, so another --permission-mode there wins“), `--setting-sources` reicht `base-action/src/parse-sdk-options.ts` durch. Ein echter Lauf steht noch aus; den ersten macht der nächste PR nach dem Einrichten.

Lokal bleibt nur Komfort: [`merge-komfort.sh`](../plugins/work-convention/hooks/merge-komfort.sh) erinnert bei `gh pr merge` an PR-Nummer, `--match-head-commit` und den grünen Check. Er ist keine Sicherheitsgrenze, die ist GitHub.

## Einrichten (einmal, nur der Admin – 2 Minuten)
1. **Session-Token:** github.com → Settings → Developer settings → Fine-grained tokens → nur dieses Repo (und weitere Empire-Repos), Rechte **Contents: Read and write**, **Pull requests: Read and write**, **Metadata: Read**, sonst nichts. Als `GH_TOKEN` für die Sessions setzen (z. B. `~/.zshenv`), danach `gh auth logout`, damit das alte Admin-Token nicht mehr greift. **Jeder Rechner mit Admin-Konto braucht das, also auch Patricks.** Der Healthcheck warnt, solange ein Token Status- oder Admin-Recht hat.
2. **Abo-Token für die Prüfung:** `claude setup-token` im Terminal. Repo → Settings → Environments → `abnahme` anlegen, Deployment branches: nur `main`, Secret `CLAUDE_CODE_OAUTH_TOKEN` = das Token. Environment `freigabe` anlegen, Required reviewers: Justin („Prevent self-review“ aus, denn die PRs laufen unter seinem Konto), Deployment branches: nur `main`.
3. **Ruleset:** `bash plugins/work-convention/scripts/github-merge-tor.sh KornmuellerConsulting/work-convention-plugin --anwenden` (mit Admin-Rechten). Setzt `abnahme` auf `integration_id` 15368, behält alle Regeln und sperrt Force-Push und Löschen von `main`.
4. **Gegenprobe:** `GH_TOKEN=<Session-Token> bash .github/abnahme/gegenprobe.sh`. Muss `0 Lücke(n)` melden.

Reihenfolge beim Umstieg: Der PR, der `abnahme.yml` einführt, läuft noch über die alte Abnahme, denn `pull_request_target` nimmt den Workflow aus `main`. Schritt 3 erst nach dessen Merge.

## Übergang und Repos ohne Workflow
Mit dem Auto-Update auf 3.0.0 fällt die alte lokale Wache in allen Repos weg. Hart ist das Tor nur dort, wo `abnahme.yml` liegt und das Ruleset den Check von GitHub Actions verlangt (der Healthcheck zeigt es je Repo).
- **Übergang (apps und übrige Repos):** `merge-komfort.sh` sperrt dort `gh pr merge` ohne grünen Status `abnahme`, jeden Merge über die API (REST, GraphQL, `/merges`), `--admin` und Fork-PRs. Den Status setzt `/abnahme` Schritt 5 nach eigener Prüfung (Tests und gitleaks deterministisch, dann Prüfer mit frischem Kontext). Das ist fälschbar wie vor v3. Verschleierte Formen (`eval`, `bash -c`) sieht der `if`-Filter nicht; der alte awk-Leser sah sie.
- **Ruleset ohne Workflow:** `bash plugins/work-convention/scripts/github-merge-tor.sh <owner/repo>` (Probelauf) bzw. `--anwenden` sperrt API-Merge und Direkt-Push auf dem Server. Es verlangt den Status `abnahme` von beliebiger Quelle, solange das Repo keinen Workflow hat. Das Skript zählt vorher die Direkt-Commits auf `main`. In apps sind es 202 in 30 Tagen (Pipelines, Bots); ohne Umbau der Pipelines oder `--bots-durchlassen` würden sie abgewiesen.
- **Ziel:** `.github/workflows/abnahme.yml` und `.github/abnahme/` kopieren, `PFLICHT_CHECKS` in `stufe1.sh` an die eigene CI anpassen, Schritte 2 bis 4 wiederholen. Danach setzt `github-merge-tor.sh` den Check automatisch auf GitHub Actions (15368).

## Belege und Tests
- `bash .github/abnahme/angriffstest.sh`: statische Regeln aller Workflows; in CI zusätzlich der Versuch, Status, Check und Merge (mit falschem SHA, also ohne Wirkung) mit dem Token eines PR-Laufs zu setzen; muss 403 sein. Teil 2 läuft nur, wenn Teil 1 fehlerfrei ist.
- `bash .github/abnahme/test-tor.sh`: Urteil fail-closed (13 Fälle) und Mutationen der Workflows, Prüf-Agents und Stufe 1, die der Angriffstest finden muss (Bash für Prüfer, fehlender Rechte-Modus, Schritt nach der Action, Urteil mit Geheimnis, ext-diff …).
- `gegenprobe.sh`: echte Angriffe mit dem Session-Token gegen einen Wegwerf-PR, darunter alle bekannten Umgehungen der alten Wache.
