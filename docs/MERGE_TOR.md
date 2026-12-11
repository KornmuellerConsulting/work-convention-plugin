# Merge-Tor (v3.0)

**Gemergt wird nur mit grünem Check `abnahme`.** Ihn setzt allein der Workflow [`.github/workflows/abnahme.yml`](../.github/workflows/abnahme.yml) aus `main`. Das Ruleset verlangt ihn von GitHub Actions (`integration_id` 15368). Die Sessions arbeiten je Repo-Besitzer mit einem fein granularen Token ohne Rechte auf Commit-Status, Workflows, Administration, Actions und Deployments (Einrichten B). Damit kann keine Session das Tor öffnen: kein gefälschter Status, kein geänderter Workflow, kein Merge über API, `eval` oder Web-Oberfläche.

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

## Einrichten (einmal je Rechner mit Admin-Konto, also Justin und Patrick)
**A. Admin-Schritte zuerst, mit dem eigenen Login** (noch vor B, sonst greift schon das eingeschränkte Token; `env -u GH_TOKEN` schließt ein gesetztes Token aus):
1. **Environments** (Repo → Settings → Environments; vorhandene bearbeiten, nicht doppelt anlegen): `abnahme` mit Deployment branches „Selected“ = nur `main` und Secret `CLAUDE_CODE_OAUTH_TOKEN` aus `claude setup-token`. `freigabe` mit Required reviewers = Justin („Prevent self-review“ aus, die PRs laufen unter seinem Konto), Deployment branches = nur `main`.
2. **Fork-PRs:** Repo → Settings → Actions → General → „Require approval for all external contributors“. Ein Fork-Workflow könnte sonst einen eigenen Job `abnahme` melden; `merge-komfort.sh` und `/abnahme` lehnen Fork-PRs zusätzlich ab.
3. **Ruleset:** `env -u GH_TOKEN bash plugins/work-convention/scripts/github-merge-tor.sh KornmuellerConsulting/work-convention-plugin --anwenden` (nach dem Merge von v3, wenn `abnahme.yml` in `main` liegt). Setzt `abnahme` auf GitHub Actions (15368), behält alle Regeln, sperrt Force-Push und Löschen von `main`.

**B. Sessions ohne Admin-Token** – je Repo-Besitzer ein fein granulares Token, kein globales `GH_TOKEN` (ein fein granulares Token gilt nur für einen Besitzer; Sessions in den Repos von JustinGoermez und endoapp verlören sonst den Zugang):
4. Je Besitzer (KornmuellerConsulting, JustinGoermez, endoapp) ein Token unter github.com → Settings → Developer settings → Fine-grained tokens. Rechte: **Contents** rw, **Pull requests** rw, **Metadata** r; für die Verbrauchsberichte im KornmuellerConsulting-Token zusätzlich **Issues** rw. Ehrlich: Die Rechte gelten für **alle** im Token ausgewählten Repos, „Issues nur für apps“ geht nicht. Issues-Recht berührt das Tor nicht. Nie: Commit statuses, Workflows, Administration, Actions, Deployments, Environments.
5. Je Besitzer ablegen: `security add-generic-password -U -s wc-gh -a <owner> -w` (fragt das Token ab).
6. `gh` je Besitzer: `mkdir -p ~/.local/bin && install -m 755 <plugin>/scripts/gh-je-owner.sh ~/.local/bin/gh` (Kopie, kein Symlink: der Versions-Ordner verschwindet beim Update), in `~/.zshrc` `export PATH="$HOME/.local/bin:$PATH"`. Die Desktop-App lädt die zsh-Umgebung für das Bash-Werkzeug (Shell-Snapshot), der Wrapper greift nach einem Neustart.
7. `git` je Besitzer (dreimal, je `<owner>`):
   `git config --global credential."https://github.com/<owner>/".helper ""` ·
   `git config --global --add credential."https://github.com/<owner>/".helper "!$HOME/.local/bin/gh git-credential <owner>"` ·
   `git config --global credential."https://github.com/<owner>/".useHttpPath true`
8. `gh auth logout` – danach liegt kein Admin-Token mehr auf dem Rechner. Admin-Aufgaben im Browser oder kurz mit `gh auth login` und wieder abmelden.
9. **Gegenprobe:** im Plugin-Repo `bash .github/abnahme/gegenprobe.sh` (der Wrapper liefert das Session-Token). Muss `0 Lücke(n)` melden. Danach `healthcheck.sh` im Repo: „Session-Token ohne Status-, Admin-, Deployment- und Actions-Recht“.

Der PR, der `abnahme.yml` einführt, läuft noch über die alte Abnahme, denn `pull_request_target` nimmt den Workflow aus `main`.

## Übergang und Repos ohne Workflow
Mit dem Auto-Update auf 3.0.0 fällt die alte lokale Wache in allen Repos weg. Hart ist das Tor nur dort, wo `abnahme.yml` liegt und das Ruleset den Check von GitHub Actions verlangt (der Healthcheck zeigt es je Repo).
- **Übergang (apps und übrige Repos):** `merge-komfort.sh` sperrt dort `gh pr merge` ohne grünen Status `abnahme`, jeden Merge über die API (REST, GraphQL, `/merges`), `--admin` und Fork-PRs. Den Status setzt `/abnahme` Schritt 5 nach eigener Prüfung (Tests und gitleaks deterministisch, dann Prüfer mit frischem Kontext). Das ist fälschbar wie vor v3. Verschleierte Formen (`eval`, `bash -c`) sieht der `if`-Filter nicht; der alte awk-Leser sah sie.
- **Ruleset ohne Workflow:** `bash plugins/work-convention/scripts/github-merge-tor.sh <owner/repo>` (Probelauf) bzw. `--anwenden` sperrt API-Merge und Direkt-Push auf dem Server. Es verlangt den Status `abnahme` von beliebiger Quelle, solange das Repo keinen Workflow hat. Das Skript zählt vorher die Direkt-Commits auf `main`. In apps sind es 202 in 30 Tagen (Pipelines, Bots); ohne Umbau der Pipelines oder `--bots-durchlassen` würden sie abgewiesen.
- **Ziel:** `.github/workflows/abnahme.yml` und `.github/abnahme/` kopieren, `PFLICHT_CHECKS` in `stufe1.sh` an die eigene CI anpassen, Schritte 2 bis 4 wiederholen. Danach setzt `github-merge-tor.sh` den Check automatisch auf GitHub Actions (15368).

## Belege und Tests
- `bash .github/abnahme/angriffstest.sh`: statische Regeln aller Workflows; in CI zusätzlich der Versuch, Status, Check und Merge (mit falschem SHA, also ohne Wirkung) mit dem Token eines PR-Laufs zu setzen; muss 403 sein. Teil 2 läuft nur, wenn Teil 1 fehlerfrei ist.
- `bash .github/abnahme/test-tor.sh`: Urteil fail-closed (13 Fälle) und Mutationen der Workflows, Prüf-Agents und Stufe 1, die der Angriffstest finden muss (Bash für Prüfer, fehlender Rechte-Modus, Schritt nach der Action, Urteil mit Geheimnis, ext-diff …).
- `gegenprobe.sh`: echte Angriffe mit dem Session-Token gegen einen Wegwerf-PR, darunter alle bekannten Umgehungen der alten Wache.
