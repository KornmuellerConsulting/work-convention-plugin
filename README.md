# work-convention-plugin

Claude-Code-Plugin-Marketplace für das Kornmueller-Consulting-Empire.

## Installation

Aus jeder App im Monorepo:

```bash
# Marketplace einmal hinzufügen (pro User-Maschine)
claude plugin marketplace add KornmuellerConsulting/work-convention-plugin

# Plugin installieren (pro App)
claude plugin install work-convention@kornmueller-empire
```

## Was das Plugin liefert (v2.2)

- **Merge-Tor** — kein Merge ohne unabhängige Abnahme (`/abnahme`, Agent `abnahme`) für genau den aktuellen Commit; erzwungen in Claude und per GitHub-Ruleset ([docs/MERGE_TOR.md](./docs/MERGE_TOR.md))
- **10 Skills** — `/hq`, `/lagebild`, `/fertig`, `/ticket`, `/uebergabe`, `/aufraeumen`, `/tagesstart`, `/gelernt`, `/abnahme`, `/escalate` (Skills ersetzen das alte Command-Format)
- **Plugin-Einstellungen (`userConfig`)** — Operator, ntfy, Slack, Produktions-Kennungen, Push-Schalter; Geheimes im Schlüsselbund
- **Handy-Push über ntfy** — bei `/escalate 3` und wenn eine Session auf dich wartet

### Aus v2.1

- **9 Subagents mit Model-Pins** — Builder, Solver (Layer 2), Reviewer, Researcher, Debugger, Deployer, Tester, Security-Reviewer, Abnahme (v2.2: Scout entfernt, eingebauter Explore-Agent übernimmt). Der direkteste Hebel auf Abo-Limits: Lese- und Review-Arbeit läuft auf haiku/sonnet, nur Solver/Deployer auf opus ([Routing + Rationale](docs/MODEL_ROUTING.md))
- **Selbstinstallierende git-Hooks** — Ticket-ID-Zwang, gitleaks-Secret-Scan, Branch-Fresh + Tests vor Push. Installieren und aktualisieren sich pro Session-Start selbst (nur in Empire-Apps, fremde Repos bleiben unberührt)
- **Selbst-updatendes Plugin** — 1x/24h zieht ein detachter Hintergrund-Job neue Versionen in den Cache; beim nächsten Session-Start genau eine Zeile „Neustart aktiviert sie". Abschaltbar per `WORK_CONVENTION_AUTO_UPDATE=off`
- **Statusline-Tacho** — Modell | Kontext-% (Farbschwellen) | 5h-Limit-% | Wochen-Limit-% als ambiente Anzeige, null Kontext-Kosten. Opt-in-Einzeiler: [docs/STATUSLINE.md](docs/STATUSLINE.md)
- **Compact-Anker** — nach einer (Auto-)Compaction werden Branch, Ticket und BLOCKERS-Pointer einmalig neu injiziert; in Sessions ohne Compaction null Kontext
- **3 konsolidierte Guard-Dispatcher** — Secrets/Prod-Destructive/Migrations-Lock/Eskalations-Block (Bash), Plugin-File-Schutz/Monorepo-Boundary/Secrets (Edit/Write), Fail-Counter/HEAD-Record (PostToolUse). Blocken bei Verstoß, schweigen sonst
- **3-Layer-Eskalations-Modell** — Hard-Trigger ab Fail #3, echter Hard-Block ab Fail #4, `/escalate` für Layer-Wechsel und Reset, Layer-3-Notify via Slack/Pushover/WhatsApp
- **Tests** — 103 Hook-Tests + Healthcheck, CI-enforced

**Bewusst NICHT enthalten:** Auto-Sync zu externen Diensten, Session-Briefings, Hint-Hooks, Plugin-Kataloge. Jede Zeile Idle-Kontext wird in jeder Session bezahlt — Install-Skepsis vor jedem neuen Tool: *Läuft es ohne API-Key gegen Plan-Limits? Was kostet es idle im Kontext? Dupliziert es, was wir haben?*

## Update einer App

```bash
claude plugin update work-convention@kornmueller-empire
```

## Versionierung

Semver via Git-Tags. Breaking-Changes erhöhen Major-Version, neue Features Minor, Bugfixes Patch.

Siehe [CHANGELOG.md](./CHANGELOG.md).

## Repo-Struktur

```
work-convention-plugin/
├── .claude-plugin/
│   └── marketplace.json      ← Marketplace-Katalog
├── plugins/
│   └── work-convention/      ← Das eigentliche Plugin
│       ├── .claude-plugin/plugin.json
│       ├── agents/           ← 9 Subagents (alle model-gepinnt)
│       ├── skills/           ← 10 Skills (/hq, /lagebild, /fertig, …)
│       ├── hooks/            ← 18 Hook-Scripts + hooks.json (15 Registrierungen, alle über starter.sh)
│       └── scripts/          ← install-git-hooks.sh, healthcheck.sh, statusline.sh, notify.sh
├── templates/                ← CLAUDE.md, BLOCKERS/DECISIONS-Templates
├── docs/                     ← MODEL_ROUTING.md, HOOKS.md, ESCALATION.md, etc.
├── README.md
├── LICENSE                   ← MIT
└── CHANGELOG.md
```

## Setup pro App

- **Quickstart (wenige Minuten)**: [docs/QUICKSTART.md](./docs/QUICKSTART.md) — install, `.env`, Session starten; git-Hooks kommen von selbst
- **Vollständige Setup-Anleitung**: [docs/SETUP.md](./docs/SETUP.md)

## Co-Founder

| Person  | Rolle        | GitHub               |
|---------|--------------|----------------------|
| Patrick | Co-Founder   | @patrick-kornmueller |
| Justin  | Co-Founder   | @JustinGoermez       |

Beide gleichberechtigt, beide Admin überall, beide werden bei Layer-3 parallel gepingt.

Details: [docs/WORKING_AGREEMENT.md](./docs/WORKING_AGREEMENT.md)

## Lizenz

MIT — siehe [LICENSE](./LICENSE).

Plugin-Conventions sind public. Apps die das Plugin nutzen bleiben in privaten Repos — Plugin enthält keine App-spezifischen Daten.
