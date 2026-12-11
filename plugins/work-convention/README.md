# work-convention (Plugin)

Arbeitskonventionen für Kornmueller Consulting, schlank und belegt:
- **Wachen** (`hooks/guards.sh`, fail-closed): Geheimnisse, destruktive Prod-Befehle, Migrations-Slot, Plugin-Dateien in Apps, Cross-App-Edits.
- **Merge-Tor:** Der Pflicht-Check `abnahme` kommt aus dem GitHub-Workflow des Repos; lokal prüft die Merge-Wache aus v2.10.4 (`hooks/uebergang/`); in Repos ohne Tor ist sie die einzige Sperre.
- **HQ.md als Gedächtnis:** Nach jeder Compaction lädt `session-start.sh` den Stand neu, zusammen mit den sechs Arbeitsregeln.
- **Skills** `/fertig`, `/abnahme`, `/gelernt`, `/lagebild`, `/hq`, `/ticket`, `/uebergabe`, `/tagesstart`, `/aufraeumen`, `/escalate` und 9 model-gepinnte Subagents.
- **Verbrauchsbericht** je Plugin-Version ohne Modell-Tokens (`scripts/usage-bericht.sh`).

Installieren:
```bash
claude plugin marketplace add KornmuellerConsulting/work-convention-plugin
claude plugin install work-convention@kornmueller-empire
```

Einrichten, Belege und Grenzen: [README des Repos](../../README.md) und [docs/MERGE_TOR.md](../../docs/MERGE_TOR.md). Prüfen: `bash scripts/healthcheck.sh` (Claude Code ≥ 2.1.328).
