# work-convention · v3.0

Ein Claude-Code-Plugin für das Kornmueller-Consulting-Empire (Justin + Patrick). In 60 Sekunden:

**1. Gemergt wird nur, was GitHub abgenommen hat.** Jeder PR-Commit durchläuft den Workflow [`abnahme.yml`](.github/workflows/abnahme.yml): Stufe 1 prüft deterministisch (CI grün, Gitleaks über alle Commits, Belege im PR-Text), Stufe 2 ist Claude mit frischem Kontext gegen die Akzeptanzkriterien, bei Code zusätzlich ein Security-Durchgang. Der Pflicht-Check `abnahme` kommt nur von GitHub Actions; die Sessions arbeiten mit Tokens ohne Recht, ihn zu setzen. Repos ohne Workflow sperrt im Übergang eine lokale Merge-Sperre. → [docs/MERGE_TOR.md](docs/MERGE_TOR.md)

**2. Wachen, die nur blocken, wenn es zählt.** PreToolUse-Hooks sperren Geheimnisse in Befehlen und Dateien, destruktive Prod-Befehle, parallele Migrationen, Plugin-Dateien in Apps und Cross-App-Edits. Sie laufen mit `onFailure: "block"`: Stürzt eine Wache ab, läuft nichts durch. Sonst sind sie still. → [docs/HOOKS.md](docs/HOOKS.md)

**3. Ein Regelblock, ein Gedächtnis.** Jede Session bekommt beim Start sechs Arbeitsregeln (Deutsch, Akzeptanzkriterien, Ja nur vorm Scharfschalten, ein Sprachrohr, jetzt statt später, /gelernt). Eine HQ lädt nach jeder Compaction ihre `HQ.md` neu und bleibt dieselbe Session. Einen HQ-Wechsel gibt es nicht mehr.

**4. Skills für den Alltag.** `/fertig` (Tests → Beleg → PR → Tor → Merge), `/abnahme`, `/gelernt` und `/lagebild` springen von selbst an. `/hq`, `/ticket`, `/uebergabe`, `/tagesstart`, `/aufraeumen` und `/escalate` laufen auf Zuruf.

**5. Prüftiefe nach Risiko.** 11 Subagents mit festem Modell, Prüfer nur lesend und mit begrenzten Zügen. Code, Skripte, Workflows und Agents prüft Opus, die Security mit `xhigh` – lokal wie auf GitHub. Sonnet nur für reine Doku- und Skill-Texte. → [docs/MODEL_ROUTING.md](docs/MODEL_ROUTING.md)

**6. Messen statt raten.** 24 h nach jedem Plugin-Update misst `usage-bericht.sh` den Verbrauch ohne Modell-Tokens (je Modell, Haupt/Subagents, Agents, Skills, Δ zur Vorversion) und stellt die Auswertung der HQ Work-Plugin zu; Patricks Bericht kommt privat dazu.

## Installieren
```bash
claude plugin marketplace add KornmuellerConsulting/work-convention-plugin
claude plugin install work-convention@kornmueller-empire
claude plugin configure work-convention@kornmueller-empire   # operator, ntfy, prod_kennungen …
```
Auto-Update: `/plugin` → Marketplaces → kornmueller-empire → Enable auto-update. Prüfen: `bash <plugin>/scripts/healthcheck.sh` (braucht Claude Code ≥ 2.1.328).

## Beweise
| Was | Wie |
|---|---|
| Tor nicht fälschbar (wo Workflow und Ruleset liegen) | [`gegenprobe.sh`](.github/abnahme/gegenprobe.sh) mit dem Session-Token, [`angriffstest.sh`](.github/abnahme/angriffstest.sh) in jeder CI |
| Hooks und Tor tun, was sie sollen | `bash plugins/work-convention/hooks/tests/test-runner.sh`, `bash plugins/work-convention/hooks/uebergang/tests/test-merge-wache.sh`, `bash .github/abnahme/test-tor.sh` (alle in jeder CI) |
| Plugin wirkt besser als ohne | `claude plugin eval plugins/work-convention` (Ablation gegen die Baseline ohne Plugin, [evals/](plugins/work-convention/evals)); vor jedem Release lokal, nicht in CI: PR-Läufe haben kein Abo-Token, und jeder Lauf kostet Kontingent |

## Aufbau
```
.github/workflows/abnahme.yml   Merge-Tor        .github/abnahme/   Stufe 1, Urteil, Angriffs- und Gegenprobe
plugins/work-convention/
  hooks/    session-start.sh · guards.sh · post-tool-state.sh · git-hook.sh · usage-meldung.sh · notification-push.sh · uebergang/ (Merge-Wache v2.10.4 für Repos ohne Tor)
  skills/   10 Skills            agents/   11 Subagents            scripts/   healthcheck, Ruleset, notify, statusline
  evals/    4 Fälle für claude plugin eval
```
Änderungen am Plugin: [CLAUDE.md](CLAUDE.md) · Historie: [CHANGELOG.md](CHANGELOG.md) · MIT-Lizenz.
