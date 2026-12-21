# work-convention-plugin

Claude-Code-Plugin-Marketplace für das Kornmueller-Consulting-Empire (Patrick + Justin): Merge-Tor auf GitHub, fail-closed Guards, HQ.md als Gedächtnis, model-gepinnte Subagents, Eval-Suite. Überblick: [README.md](README.md).

**Lean-Core-Prinzip:** Jede Zeile Session-Output und jedes Kontext-Snippet zahlt jede Session. Ein Hook ist eine deterministische Wache (blockt bei Verstoß, schweigt sonst) oder er existiert nicht. Bewusste Ausnahmen: der Regelblock (< 1000 Zeichen, abschaltbar), der HQ-Anker und die PreCompact-Anweisung (nur bei einer Compaction). Garantien gehören auf den Server (Merge-Tor), nicht in Shell-Parser.

## Architektur (Pattern D)
Public Plugin-Repo (dieses, MIT) + privates Apps-Repo, beide bei `KornmuellerConsulting`. Installation: `claude plugin install work-convention@kornmueller-empire`.

## Repo-Struktur
```
.claude-plugin/marketplace.json        Marketplace-Katalog (1 Plugin)
.github/workflows/abnahme.yml          Merge-Tor (pull_request_target, Pflicht-Check "abnahme")
.github/workflows/hook-tests.yml       CI: Manifeste, Hook-Tests, Shellcheck, Angriffstest (nur lesend)
.github/abnahme/                       stufe1.sh, urteil.sh, angriffstest.sh, test-tor.sh, gegenprobe.sh
plugins/work-convention/
  .claude-plugin/plugin.json           Manifest + userConfig
  hooks/hooks.json                     14 Registrierungen in 12 Matcher-Gruppen auf 7 Ereignissen
  hooks/*.sh                           session-start, guards, post-tool-state, git-hook, usage-meldung, notification-push
  hooks/uebergang/                     Merge-Wache aus v2.10.4 für Repos ohne Tor (fällt weg, wenn alle ein Tor haben)
  agents/*.md                          11 Subagents, alle mit Modell-Pin (docs/MODEL_ROUTING.md)
  skills/<name>/SKILL.md               10 Skills
  scripts/                             healthcheck.sh, routing-verifizieren.sh, github-merge-tor.sh, usage-bericht.sh, verbrauch.py, verbrauch-tagebuch.sh, notify*.sh, statusline.sh
  evals/                               Fälle für `claude plugin eval`
docs/                                  MERGE_TOR.md, HOOKS.md, MODEL_ROUTING.md, …
```

## Hook-Mechanik (kritisch)
- In `hooks.json` nur gültige Ereignisse (SessionStart, SessionEnd, UserPromptSubmit, PreToolUse, PostToolUse, PostToolUseFailure, Notification, Stop, SubagentStart/Stop, PreCompact/PostCompact, PermissionRequest/Denied, … laut Hooks-Doku). **`PreCommit`/`PrePush` gibt es nicht** – das sind git-Hooks (`hooks/git-hook.sh`). Eine ungültige Event-Property legt alle Plugin-Hooks lahm; CI prüft das.
- `onFailure: "block"` nur an Wach-Handlern (`guards.sh`), nie an Wrappern. Mindestversion Claude Code 2.1.295.
- Eingaben kommen als JSON über stdin: `jq -r '.tool_input.command // empty'`. **Niemals `${CLAUDE_TOOL_INPUT_*}`.**
- Blocken = `exit 2` + Grund auf stderr. Kontext für Claude = stdout bei SessionStart bzw. `additionalContext`.
- Pfade: `${CLAUDE_PLUGIN_ROOT}` (Plugin-Cache), `${CLAUDE_PROJECT_DIR}` (App). Die App-`.env` nie sourcen, nur gezielt lesen.

## Commit-Format
`<type>(<PREFIX>-<nr>)[!]: <text>`; Plugin-Tickets `MIGRATE-NNN` (Architektur) oder `PLUGIN-NNN` (Fixes). Commit- oder PR-Text mit Merge-Erwähnung: `git commit -F <datei>`, `gh pr create --body-file <datei>`.

## Release
1. Tests grün: `bash plugins/work-convention/hooks/tests/test-runner.sh`, `bash .github/abnahme/test-tor.sh`, `bash .github/abnahme/angriffstest.sh`, `claude plugin validate plugins/work-convention`.
2. Version in `plugin.json` und `marketplace.json` (beide Felder) gleich setzen, CHANGELOG-Eintrag.
3. PR über `/fertig`; gemergt wird bei grünem Check `abnahme`, gebündelt (Sammel-PR, ein Commit je Ticket, kein Squash).
4. Apps ziehen über das Marketplace-Auto-Update nach. Neue Hooks wirken nach `/reload-plugins` bzw. beim nächsten Start. `healthcheck.sh` prüft Version, Auto-Update, Tor.
5. Bei Verhaltensänderungen: `claude plugin eval plugins/work-convention` (Ablation gegen Baseline) laufen lassen und das Ergebnis in den PR schreiben.

## Debugging
- Hook feuert nicht: `claude -d hooks --debug-file /tmp/d.log`, nach „Registered … hooks“ und „Failed to load hooks“ suchen.
- Plugin aus dem Checkout testen: `claude -p … --plugin-dir plugins/work-convention --settings '{"enabledPlugins":{"work-convention@kornmueller-empire":false}}'`.

## Operator-Identitäten
| Person | Operator | GitHub |
|---|---|---|
| Patrick | `patrick` | @patrick-kornmueller |
| Justin | `justin` | @JustinGoermez |

Beide gleichberechtigt und Admin in Plugin- und Apps-Repo. Wer an einem Rechner arbeitet, steht in der Plugin-Einstellung `operator` (Rückfall: `CURRENT_OPERATOR` in der App-`.env`).

## Wichtige NICHTs
- ❌ Nicht im Plugin-Cache (`~/.claude/plugins/cache/...`) editieren.
- ❌ Keine App-spezifischen Tokens oder Kennungen im Plugin-Code – das Repo ist public.
- ❌ Den Merge-Tor nicht lokal nachbauen: Sicherheit liegt im Ruleset + `abnahme.yml`. Lokal nur das Übergangsmodul (alte Wache, unverändert) für Repos ohne Tor.
- ❌ Kein `npm run build` – das Repo verteilt nur Konventionen.

## Einfrier-Stand (v4, MIGRATE-037)

Das Plugin ist nach v4 eingefroren (Stand 21.12.2026, Version 3.4.2). **Reparatur** ohne Rückfrage: Fehlerbehebungen, Sicherheitslücken, Anpassungen an neue Claude-Code-Versionen. **Neue Funktionen nur mit Justins Ja** (über die HQ Work-Plugin). Jede Änderung läuft über das Merge-Tor. Definition: `docs/WORKING_AGREEMENT.md`, Belege und offene Punkte: `docs/belege/MIGRATE-037-einfrieren.md`.

- **Noch offen:** Endmessung gegen die Baseline (Nachtrag, frühestens 25.12., blockt das Einfrieren nicht; bis dahin gilt die Zwischenmessung und es wird keine Ersparnis behauptet), Kanarien-Auswertung, Messungen aus #47 und #49.
- **Nicht im Einfrier-Stand:** #50 (Runner, HQ Server-Umzug) und #51 (Tor in den übrigen privaten Repos) kommen danach als Ausrollen; #57 (Tor-Härtung) steht auf der Reparaturliste; #38 ist ohne Ersatz geschlossen.
- **Tor und Schutz für weitere Repos:** #51 (nach dem Einfrieren). Ruleset „opus-tests“ ohne Ausnahme (21.12.).

## Aktuelle Version
**v3.4.2** (2026-12-21, PLUGIN-048, MIGRATE-037, PLUGIN-049): Ruhe-Wache sagt in einer HQ mit gültiger Marke „HQ-Wechsel fällig“ (nur bei Nachricht des Menschen), Einfrier-Stand mit Definition „Reparatur“, `opusplan` als vereinbarte Modellwahl (Healthcheck, Regelblock, Doku). Davor **v3.4.1** (2026-12-19, PLUGIN-047): Rate-Limit-Wache für `gh run watch`. Davor **v3.4.0** (2026-12-19, MIGRATE-031/032/036): v4 Teil B – P3 (`lauf.sh`, `warte.sh`, Sleep- und Lese-Wache), P4 (Ruhe-Wache, Skill `hq-wechsel`, `hq-stand.sh`, `herzschlag.sh`) und #52 (gemeinsame Regeln, Operator `saskia`, `docs/EINRICHTEN.md`). Davor **v3.3.0** (2026-12-19, MIGRATE-040): Work-Plugin-Repo verlangt für jede Änderung den Klick von Justin oder Patrick; liefert v4 Teil A aus (P2 Startlast, P5 Vor-Tor, seit 18.12. in `main`). Davor **v3.2.0** (2026-12-15, MIGRATE-028): v4 P1 Routing (Rollen-Register `.claude/state/rolle` mit Rollen-Wache und Wache für kritische Pfade samt Opus-Tests der HQ, Agenten runner/scout auf Haiku, Sollwerte und Verifizier-Lauf `scripts/routing-verifizieren.sh`, Kanarien-Protokoll). Davor **v3.1.0** (2026-12-14, MIGRATE-027): v4 P0 Messen (Verbrauch je Rolle, Tagebuch, 13 Fragen belegt) und Compact-Deckel 300k in `/hq`, Bau-Brief und Healthcheck. Davor **v3.0.2** (2026-12-13, PLUGIN-046, PLUGIN-045): kein Fehlalarm-Push bei Desktop-Werkzeugen, Merge-Wache und Skills mit Session-Token ohne Checks-Recht (Status per REST), git-Helfer als eigene Datei. Davor **v3.0.1** (2026-12-12, PLUGIN-044): Härtung gegen fremde Repos (Symlinks im Zustand, migration.lock, active-ticket.txt), Solver-Aktivierung ohne Expansion, Ruleset-Probelauf zeigt Bypass. Davor **v3.0.0** (2026-12-11, MIGRATE-026): Merge-Tor auf GitHub, alte Wache nur noch als Übergang, HQ ohne Wechsel, Prüftiefe nach Risiko (Code: Opus, Security xhigh), Eval-Suite. Details und Historie: [CHANGELOG.md](CHANGELOG.md), Arbeitsweise: [docs/WORKING_AGREEMENT.md](docs/WORKING_AGREEMENT.md).
