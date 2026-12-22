# Changelog

Alle bemerkenswerten Änderungen am Plugin werden hier dokumentiert.

Format basiert auf [Keep a Changelog](https://keepachangelog.com/de/1.1.0/),
Versionierung folgt [Semver](https://semver.org/lang/de/).

## [Unreleased]

## [3.4.3] — 2026-12-22

- **Tor auf Claude Code 2.1.354 (PLUGIN-050):** `CLAUDE_CODE_VERSION` in `.github/workflows/abnahme.yml` von 2.1.332 auf 2.1.354. Dort lösen `opus`, `opusplan` und `sonnet` auf `claude-opus-5-6` bzw. `claude-sonnet-5-6` auf (gemessen 22.12. über `modelUsage`; 2.1.332 löste auf 5-5 auf), `haiku` bleibt `claude-haiku-5-5`. Sonst ändert sich am Tor nichts: Modelle als Alias, Denkstufen und Prüfer-Texte gleich. Die Agent-Pins sind Aliasse und bleiben.
- **Geschützter Test blockt Tor-Änderungen nicht mehr (PLUGIN-050):** `test-p3-opus.sh` verlangte bei jedem PR ein unverändertes `.github/`. Das war eine Abgrenzung nur für MIGRATE-031 und hätte jede spätere Tor-Änderung gestoppt. Die Zeile ist raus; die Prüf-Agenten vergleicht der Test weiter mit der Basis. Tor-Änderungen brauchen unverändert die Freigabe des Menschen.

## [3.4.2] — 2026-12-21

- **Ruhe-Wache sagt den HQ-Wechsel an (PLUGIN-048):** Liegt in einer HQ eine gültige Marke `hq-wechsel-marke` (höchstens 2 h alt, kein Symlink, HQ-Erkennung wie beim Setzen), gibt `ruhe-wache.sh` bei jeder Nachricht des Menschen die Zeile „HQ-Wechsel fällig: laufenden Schritt abschließen, HQ.md auf Stand bringen, dann Skill work-convention:hq-wechsel ausführen.“ aus. Peer- und App-Turns, `ruhe_wache=aus`, fehlende oder abgelaufene Marke und Sessions außerhalb einer HQ bleiben still; Exit immer 0. Bisher lief eine HQ mit gesetzter Marke einfach weiter. Schwellen, `hq-wechsel-tor.sh` und Skill unverändert. Tests in `hooks/tests/test-runde6.sh`.
- **Einfrier-Stand (MIGRATE-037):** Definition „Reparatur“ in `docs/WORKING_AGREEMENT.md` und `CLAUDE.md`, Belege und offene Punkte in `docs/belege/MIGRATE-037-einfrieren.md`.
- **opusplan als vereinbarte Modellwahl (PLUGIN-049):** `healthcheck.sh` meldet `"model": "opusplan"` als ok (Sonnet bleibt ok), `opus` und ein fehlendes Modell warnen („Standardmodell nicht opusplan“) mit Hinweis auf `opusplan`. Der Regelblock sagt in einem Satz: Neues, Architektur und knifflige Fehler zuerst im Plan-Modus (Opus), sonst Sonnet (nicht für Bauerin `saskia`; Block bleibt unter 1000 Zeichen, dafür zwei Regeltexte gekürzt). `docs/MODEL_ROUTING.md` und `docs/EINRICHTEN.md` nennen `opusplan` mit Begründung. Skill `fertig` angeglichen („Geheimnisse nie in den Chat“). Pins der Prüfer und des `builder` sowie das Tor unverändert.

## [3.4.1] — 2026-12-19

- **Rate-Limit-Wache (PLUGIN-047):** Alle Sessions teilen sich Justins GitHub-Konto (5000 Abfragen/h). `gh run watch` ohne `-i` fragt alle 3 s (~1200/h je Beobachter); mit 3–4 Beobachtern war das Limit am 19.12. zweimal nach ~20 Min leer und jede `gh`-Abfrage scheiterte. `guards.sh bash` blockt jetzt `gh run watch` und `gh pr checks --watch` ohne `-i`/`--interval` ≥ 60 sowie Schleifen (`while`/`until`/`for`), die `gh` mit `sleep` unter 60 aufrufen. Die Meldung nennt `gh run watch <id> -i 60 --exit-status`. Text in Anführungszeichen, Heredocs und Kommentare zählen nicht (`hooks/gh-wache/bereinigen.awk` liest den Befehl wie die Shell, `analyse.awk` prüft). Kein neues Hook-Ereignis (hooks.json unverändert). Skills `abnahme`, `hq`, `fertig`: Läufe nur mit `-i 60` beobachten. `scripts/warte.sh` (3.4.0) beobachtete selbst alle 3 s (`gh run watch`) bzw. fragte im Rückfall alle 5 s: jetzt `-i 60` und 60 s Pause. Nicht dabei: eigener GitHub-App-Token, Caching.

## [3.4.0] — 2026-12-19

### Added: v4 P3, P4 und #52 (MIGRATE-031, MIGRATE-032, MIGRATE-036)
- **P3:** `scripts/lauf.sh` (Kurzbericht, redigiertes Volllog), `scripts/warte.sh` (Warten auf PR/Lauf mit Rundenbremse und Rückfall bei HTTP 403), Sleep-Wache und Lese-Wache (`sleep_wache`, `lese_wache`, `kundendaten_pfade`), Wachen-Ablehnungen verändern den Solver-Zähler nicht.
- **P4:** Ruhe-Wache (`ruhe_wache`), Skill `hq-wechsel` mit Tor und Marke, `scripts/hq-stand.sh`, `scripts/herzschlag.sh`, Nach-Compact-Hinweis für Bau-Sessions, `skills/hq` mit Deckeln 250000/200000.
- **#52:** Regelblock mit gemeinsamen Regeln (unter 1000 Zeichen), Regeln in `fertig`, `hq` und Agents, Operator `saskia`, `docs/EINRICHTEN.md`.

## [3.3.0] — 2026-12-19

- **Freigabe nur bei echter Außenwirkung, Tor grün = sofort mergen (MIGRATE-043):** Der Prüf-Agent setzt `freigabe_noetig` nur noch bei erstem Versand, höheren Limits, echten Zahlungen/Trades und löschenden Prod-Migrationen – nicht bei Neuladen interner Dienste, Wächtern, CI, Runnern oder Umzug. `abnahme`- und `hq`-Skill: Was das Tor durchlässt, wird sofort gemergt, nie für ein Ja gesammelt; Klick nur im Work-Plugin-Repo.

- **Modell-Wache (MIGRATE-042):** `start_session` ohne `model: "sonnet"` (oder haiku) wird geblockt. Ohne Angabe erbt eine Unter-Session das Opus der HQ – so liefen Bau-Sessions der Bewerbungspipeline auf Opus (Justin, 19.12.). Frei bleiben neue HQs (Titel „HQ …“) und Aufrufe ohne Brief. hooks.json: 11 Registrierungen.

### Changed: Work-Plugin-Repo – jede Änderung braucht den Klick (MIGRATE-040)
- **`freigabe.yml`:** Job `freigabe` läuft bei jedem bestandenen Urteil, der Endjob verlangt die Freigabe immer. Freigeber: Justin und Patrick (Environment `freigabe`). Tests: `angriffstest.sh`, drei Mutationen in `test-tor.sh`.
- **Auslieferung:** v4 Teil A (P2 Startlast, P5 Vor-Tor) lag seit dem 18.12. in `main`, aber ohne neue Version; das Auto-Update holt erst mit 3.3.0.

### Added: v4 P5 Vor-Tor, Sammel-Branch, Tor ohne Abbruch (MIGRATE-033)
- **`scripts/vor-tor.sh`:** deterministisches Vor-Tor (Arbeitsbaum, Belege zum HEAD, Kriterien im PR-Text, gitleaks über `BASE..HEAD`, Opus-Dateien gegen Tag `opus-tests/<ticket>` bzw. Basis); läuft lokal und als Job in `hook-tests.yml` aus `main`.
- **`stufe1.sh`:** Opus-Dateien gegen den Tag, `Closes #N` Pflicht, Ticket-Text nur in gültiger Fassung (`.abnahme/ticket.md`), Kriterien-Abgleich, Staffelung von Turns und Zeitlimit nach Dateizahl (30/45/60).
- **`pruefer.sh`:** Prüfer-Lauf mit der claude-CLI statt `claude-code-action`; genau eine Wiederholung bei Rate-Limit oder Zeitlimit; `total_cost_usd` und `num_turns` im Lauf-Text.
- **Workflows:** `abnahme.yml` nur noch Prüf-Jobs ohne Abbruch; `freigabe` und Endjob `abnahme` in `freigabe.yml`; `hook-tests.yml` auch für `sammel/**`; `angriffstest.sh` erkennt Aufweichungen von `freigabe.yml`.
- **Doku/Skills:** Sammel-Branch nach Zusammengehörigkeit, `--match-head-commit` bei jedem Merge, Kanarien ohne Schattenprüfer, Tor-Kosten im Healthcheck, Ruleset-Anleitung in `docs/MERGE_TOR.md`.

### Added: v4 P2 Startlast (MIGRATE-030)
- **Agent-Hüllen:** alle Agents mit `disallowedTools: mcp__*`; `omitClaudeMd: true` nur bei `runner` und `researcher`. Beide Felder gelten laut Claude-Code-Doku auch in Plugin-Agents (ignoriert werden dort nur `hooks`, `mcpServers`, `permissionMode`). Bei den Prüf-Agenten (`abnahme`, `security-reviewer`, `solver`, `deployer`) ändert sich sonst nichts.
- **Beschreibungsbudget:** `tester`, `gelernt` und `ticket` gekürzt (Auslöse-Wörter bleiben); `healthcheck.sh` meldet die Summe und Überschreitungen (Skills ≤ 300, Agents ≤ 250 Zeichen, Ausnahme `abnahme`, `security-reviewer`).
- **`templates/CLAUDE.md`:** 69 statt 153 Zeilen, ohne Doppelungen mit dem Regelblock, Branch-Regel passt zum Merge-Tor; Nachschlagewerke als Auslöser-Verweise.
- **`scripts/startlast-einrichten.sh`:** Trockenlauf (Standard), `--anwenden`, `--zurueck`, nur `--scope project`, Sicherung außerhalb des Projekts, Büro-Connectoren über `deniedMcpServers`. Doku: `docs/STARTLAST.md`.

## [3.2.0] — 2026-12-15

### Added: v4 P1 Routing (MIGRATE-028)
- **Rollen-Wache** (`hooks/guards.sh`, Bash, Edit, Write): liest `.claude/state/rolle` (`rolle`, `modell`, `klasse`, `ticket`) aus dem `.cwd` der Hook-Eingabe und vergleicht `modell` mit dem Ist-Modell, das sie live aus `transcript_path` liest (`message.model` der letzten Antwort). Es gibt kein neues Hook-Ereignis; `hooks.json` bleibt unverändert. Schalter `rollen_wache` (userConfig) `aus | warn | block`, Standard `warn` (ein Hinweis je Session und Abweichung). Ohne Rolle-Datei und bei unbekanntem Ist-Modell ändert sich nichts; die Rolle-Datei selbst bleibt schreibbar. `/model` ist in HQs und Bau-Sessions verboten.
- **Wache für kritische Pfade** (nur `rolle=bau`): `.sql`, `migrations/`, `.github/`, `hooks/`, die Prüf-Agenten und eigene Muster aus der neuen userConfig `kritische_pfade` verlangen gültige Opus-Tests der HQ (`.opus-tests/<ticket>.sha256`, Format `sha256sum`). Gelistete Tests und `.opus-tests/` sind für Edit, Write und schreibendes Bash gesperrt (Leitplanke; den Rest fängt später `vor-tor.sh`, P5).
- **Agenten `runner` und `scout`** (Haiku/low, ohne Urteil, ohne Edit/Write). Die Prüfer `abnahme`, `security-reviewer`, `solver`, `deployer` bleiben unverändert auf Opus.
- **Skills:** `/hq` stellt die Session mit `set_session_model("opus")` um, schreibt die Rolle-Datei per Write und startet Bau-Sessions nur mit `start_session(model: "claude-sonnet-5-5")`; `/ticket` und `/fertig` nennen dasselbe. Kanarien-Protokoll für die ersten 5 Sonnet-Tickets (Opus-Schattenprüfer, mindestens 2 auf kritischen Pfaden) in `docs/MODEL_ROUTING.md`.
- **`scripts/routing-verifizieren.sh`:** zeigt alle Agenten mit Soll-Modell/-Effort gegen das Frontmatter (statisch, im Healthcheck), mit `--live` den differenziellen Lauf und mit `--session NAME=SOLL=TRANSKRIPT` die Modell-ID der letzten Antwort einer Session.
- **Healthcheck:** Sollwerte `model: sonnet`, `effortLevel: high`, `CLAUDE_CODE_SUBAGENT_MODEL=sonnet`; Warnung, wenn `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` oder `CLAUDE_CODE_EFFORT_LEVEL` gesetzt sind (sie würden die Opus-Prüfer überstimmen). Prüfung der Agenten gegen die Soll-Tabelle und der Events in `hooks.json`. Justins `~/.claude/settings.json` bleibt unangetastet.
- CI: `test-runner.sh` führt `test-p1-opus.sh` (Opus-Tests der HQ) samt Hash-Prüfung aus, also im Job `hook-tests`. Der Workflow selbst bleibt unverändert (Sessions dürfen `.github/workflows` nicht ändern). `hooks/tests/.shellcheckrc` nimmt SC2337 für die per Hash gesicherte Testdatei aus.

### Fixed: Abnahme-Hinweise aus #43 (MIGRATE-028)
- `verbrauch.py proportion`: Der Wochenwechsel wird am Reset-Zeitpunkt erkannt, nicht mehr nur an dessen Stunde.
- `verbrauch.py bericht` (`startlast_k`) und `p90 --ab`: Eine Session, die vor dem Fenster begann, zählt nicht mehr als neue Session (erste Anfrage über alle Tage).
- Tests: Gegenprobe ohne `-I` (fremdes Modul läuft ohne, nicht mit `-I`), `usage-bericht.sh auto` → Tagebuch, die drei Verbrauchs-Fälle.
- Rückweg auf v3.1.0: `rollen_wache = aus`; die Haiku-Agenten laufen nur auf Aufruf.

## [3.1.0] — 2026-12-14

### Added: v4 P0 Messen und Sofort-Deckel 300k (MIGRATE-027)
- **`scripts/verbrauch.py`:** Verbrauch je Rolle (HQ, Unter-Session, Subagent, Sonstiges) aus den lokalen Transkripten und den Session-Metadaten der Desktop-App, als API-Preis-Äquivalent. Modi: `bericht` (Baseline), `p90 --ab` (Kontext-P90 neuer Sessions), `plan` (get_usage-Ablesungen aus den Transkripten), `proportion` (Dollar je Prozentpunkt Wochenlimit). Misst ohne Modell und sendet nichts.
- **`scripts/verbrauch-tagebuch.sh`:** tägliches Tagebuch in `${CLAUDE_PLUGIN_DATA}/verbrauch/tagebuch.jsonl` (0700, nie committen). Es läuft über `usage-bericht.sh auto` asynchron beim Sessionstart, höchstens alle 20 h, und trägt nur abgeschlossene Tage nach. Kein neuer Hook.
- **Compact-Deckel 300k:** `/hq` prüft beim Einrichten mit `get_usage`, ob das Kontextfenster höchstens 300k beträgt. Der Bau-Brief verlangt dieselbe Prüfung vor dem Bauen, und `healthcheck.sh` warnt bei einem `autoCompactWindow` über 300k. Ursache der bisherigen Grenze von 970k: `modelSettings.*.autoCompactWindow: 1000000` in `~/.claude/settings.json`. Der Wert gilt nur für neue Sessions.
- Belege und Antworten auf die 13 offenen Fragen: [docs/belege/MIGRATE-027-p0.md](docs/belege/MIGRATE-027-p0.md).

## [3.0.2] — 2026-12-13

### Fixed: Fehlalarm-Pushes bei Desktop-Werkzeugen (PLUGIN-046, Vorfall 13.12.2026)
- `notification-push.sh`: Desktop-Werkzeuge wie SendMessage oder computer-use rufen intern das MCP-Werkzeug mit `<id>_desktop` auf, das Ergebnis steht unter `<id>`. Ein Eintrag gilt jetzt als erledigt bei einem `tool_result` zur ID oder zur ID ohne Suffix `_<klein>` sowie bei einem PostToolUse-/PostToolUseFailure-Anhang mit `toolUseID`. Einträge und Rückfragen (`notif`), die länger als Wartezeit + 60 min offen sind, werden still aufgeräumt (kein „seit 2110 min“ mehr). Tests mit einem anonymisierten Ausschnitt des echten Transkripts.

### Fixed: Session-Token ohne Checks-Recht, git-Helfer unabhängig (PLUGIN-045, Vorfälle 13.12.2026)
- **Merge-Wache (Übergang):** Fein granulare PATs haben kein Recht „Checks“; `gh pr view --json statusCheckRollup` lieferte 403, die Wache blockte jeden Merge in apps („Head-Commit nicht ermittelbar“). Jetzt Head per `gh pr view` ohne Rollup, Status `abnahme` per REST (`commits/<sha>/status`), Check-Runs nur, wenn lesbar. Übergang wie v2.10.4 (Urteil + Status-Kontext), Tor-Repo: Check-Run grün bzw. bei nicht lesbaren Check-Runs entscheidet GitHub. „Nicht lesbar“ heißt nur ein echter HTTP 403 ohne Rate-Limit; Timeout, 5xx, Rate-Limit und Netzfehler blocken wie bisher. Vergleich mit v2.10.4 über alle 1038 Fälle, Konfigurationen A und B, je mit lesbaren Check-Runs, mit 403 und mit 5xx: nirgends schwächer ([docs/belege/PLUGIN-045-vergleich-1038.md](docs/belege/PLUGIN-045-vergleich-1038.md)).
- **Skills:** `/abnahme` und `/fertig` lesen Läufe über Actions (`gh run list`/`gh run watch`), wenn `gh pr checks` 403 liefert. Im Tor-Repo zählt nur der Actions-Job `abnahme`; den REST-Status lesen sie nur im Übergang ohne Tor, weil eine Session ihn selbst setzen kann.
- **Doku/Healthcheck/Gegenprobe:** MERGE_TOR.md B4 nennt, dass es für PATs kein Checks-Recht gibt, und die Folgen. Eine mit dem Session-Token nicht lesbare Fork-Freigabe (HTTP 403 oder 404, getrennt benannt) gilt als „nicht prüfbar“, nicht als Lücke; andere Fehler bleiben Warnung bzw. Lücke.
- **git-Helfer:** eigene Datei `~/.local/bin/wc-git-credential` statt Aufruf über den gh-Wrapper (B7, Rückbau getrennt); der Healthcheck warnt, wenn ein Helfer noch am Wrapper hängt.

## [3.0.1] — 2026-12-12

### Fixed: Härtung aus dem Security-Abschluss von #37 (PLUGIN-044)
- **KANN-A** `guards.sh`: `migration.lock` wird erst auf Symlink geprüft, dann gelesen; der Inhalt geht gekürzt und gefiltert (`head -c 40`, nur `[:alnum:]_.-`) in die Meldung. Ein fremdes Repo kann so keine Dateiinhalte (z. B. AWS-Keys) mehr ins Transkript holen.
- **KANN-B** `guards.sh`, `post-tool-state.sh`: Ist `.claude`, `.claude/state` oder `eskalation/` ein Symlink, wird nichts geschrieben; der Migrations-Slot blockt, ein Solver-Flag zählt nicht.
- **KANN-C** `session-start.sh`: `active-ticket.txt` nur als echte Datei und nur in der Form `^[A-Z][A-Z0-9]*-[0-9]+$`.
- **KANN-D** `github-merge-tor.sh`: Der Probelauf zeigt `bypass_actors` und warnt bei `bypass_mode: always`. Direkt-Commits zählen nur auf der first-parent-Kette (Merges ohne Squash zählen nicht mehr; dieses Repo: 46 → 0).
- **Solver:** `eskalation/<sid>.solver` als Symlink zählt nicht. Die Aktivierung erlaubt keine Steuerzeichen und als einzige Expansion `${CLAUDE_PROJECT_DIR}` (kein `{…}`, `${…@P}`, `\`); Test „einzeilige Aktivierung mit Token im Argument → 2“.
- `.env.example` ohne Leerzeile am Ende.
- **Lokale Prüfung ohne Tor** (gemeldet bei apps#1795): `abnahme` und `security-reviewer` werten die mitgegebenen Ausgaben der prüfenden Session (Tests, gitleaks, Trockenlauf) als CI-Ergebnis und führen nichts selbst aus (kein Bash); fehlen sie, ist das `nicht_pruefbar`, kein Mangel des PRs. `/abnahme` Schritt 5: im Brief Ausgaben mitgeben, nie „führe selbst aus“. `security-reviewer` lokal `maxTurns: 30` wie `--max-turns 30` im Workflow (bisher 25).
- **Vorfall 13.12.2026 (falsche wc-gh-Einträge):** `gh-je-owner.sh` reicht nur plausible Tokens durch (`^(github_pat_|ghp_)[A-Za-z0-9_]{20,}$`), sonst Warnung ohne Wert und Rückfall aufs normale Login bzw. keine Antwort an git. MERGE_TOR.md: Schritt 5a prüft jedes Token vor Wrapper und git-Helfer, dazu eine Rückbau-Anleitung. Der Healthcheck warnt bei unplausiblen Einträgen (nur Länge und Präfix). Der Runner fragt den echten Schlüsselbund nicht mehr ab.
- Nicht dazu: KANN-E (notify-Variablen, bleibt bis #38).

## [3.0.0] — 2026-12-11

### Umbau: schlank, beweisbar, nicht fälschbar (MIGRATE-026)

**Auf Basis von v2.10.5** (#36: `push_nach_minuten`, Push bei wartender Freigabe auch für MCP-Werkzeuge und AskUserQuestion, PLUGIN-039/040/041). Die PreToolUse-Registrierung von `notification-push.sh` bleibt (`mcp__.*|AskUserQuestion`, ohne `starter.sh`, mit `|| true`), ihre Tests liegen in `hooks/tests/test-notification-push.sh`.

**Breaking:** Der HQ-Wechsel, `starter.sh` und die Einstellung `hq_wechsel_ab` sind weg. Die lokale Merge-Wache aus v2.10.4 bleibt nur als Übergangsmodul für Repos ohne Tor (`hooks/uebergang/`). Hart wird das Merge-Tor erst mit den drei Admin-Schritten in [docs/MERGE_TOR.md](./docs/MERGE_TOR.md) (Session-Token, Environments, Ruleset).

- **Teil A – Merge-Tor auf GitHub:** `.github/workflows/abnahme.yml` (`pull_request_target`, Workflow aus `main`, Head nie ausgecheckt). Stufe 1 deterministisch: Pflicht-Checks grün, Gitleaks über alle PR-Commits, Belege im PR-Text, Pfadklasse. Stufe 2: `claude-code-action` mit Abo-Token aus Environment `abnahme`, nur lesend, `--json-schema`, Sonnet nur für Doku/Skills, Opus und Security (Opus/`xhigh`) für Code und Tor. Die Freigabe des Menschen läuft über Environment `freigabe` (Klick) statt über `<sha>.freigabe`. Pflicht-Job `abnahme` läuft immer. CI nur lesend (`permissions`, `persist-credentials: false`, Actions per SHA). Angriffstest und Tor-Tests laufen in jeder CI, Gegenprobe-Skript für die Zeit nach den Admin-Schritten.
- **Teil B – Wachen gebündelt, Merge-Wache als Übergang:** `merge-tor.awk` und der Merge-Teil der alten `pre-bash-guards.sh` liegen unverändert als Übergangsmodul in `hooks/uebergang/`; `guards.sh` ruft es bei jedem „merge“ bzw. `gh` auf, in allen Repos (seit Runde 4, siehe unten). Grenze: In Repos ohne Tor kann eine Session Status und Urteilsdatei selbst setzen, wie vor v3. `guards.sh` bündelt alle Wachen mit `onFailure: "block"`. `session-start.sh` ersetzt fünf SessionStart-Hooks, `git-hook.sh` ersetzt vier git-Hooks und das Installationsskript. Eskalationshinweis als `additionalContext`. Healthcheck mit Mindestversion 2.1.295. `github-merge-tor.sh` setzt `integration_id` 15368.
- **Teil C – HQ ohne Wechsel:** Compaction statt Wechsel, `HQ.md` wird bei jeder SessionStart-Quelle neu geladen. `hq-kontext.sh`, `hq-alt.sh` und die Wechsel-Schritte entfallen, der hq-Skill schrumpft von 126 auf 39 Zeilen.
- **Teil D – Prüfer schlank, Prüftiefe nach Risiko:** `abnahme` (Opus/high) und `security-reviewer` (Opus/xhigh) nur lesend mit `maxTurns`; im Workflow Opus für Code, Security mit `xhigh`, Sonnet nur für Doku/Skills. `reviewer` nur lesend. `disable-model-invocation` für hq, uebergabe, aufraeumen, escalate.
- **Teil E – Beweise:** Eval-Suite `plugins/work-convention/evals/` (4 Fälle, Ablation gegen die Baseline ohne Plugin), neue Hook-Tests und Tor-Tests (Stand v3.0.0: Hook-Tests und Tor-Tests laufen in jeder CI, Zahlen im PR).

- **Nachträge der HQ (11.12. abends):** Prüftiefe nach Risiko – Code, Skripte, Workflows, Agents prüft Opus, Security mit `xhigh` (lokal und im Workflow), Sonnet nur für reine Doku/Skills; der Angriffstest sichert Modell, Denkstufe und Lese-Rechte der Prüfer. Healthcheck prüft die Rechte des Session-Tokens (Scopes, Probe ohne Wirkung auf Status- und Admin-Recht), auch für Patricks Rechner.
- **PLUGIN-043:** hq-Skill – bekommt eine Unter-Session ein neues Ticket, setzt die HQ im selben Zug ihren Titel auf „<TICKET>: <Kurzbeschreibung>“; bei Prefix-Wechsel alle Titel.
- **PLUGIN-042:** `scripts/usage-bericht.sh` misst 24 h nach jedem Plugin-Update den Verbrauch ohne Modell-Tokens (Transkripte: je Modell input/output/cache-read/cache-write, Haupt/Subagents, Agents, Skill-Aufrufe, Δ je Stunde zur Vorversion), einmal je Version, mit Operator, Fenster und Claude-Code-Version. Transport zwischen den Rechnern privat (Issue „usage-berichte“ in `usage_repo`). Die HQ Work-Plugin bekommt genau eine Auswertung je Version 24 h nach Justins Update, dazu höchstens einen Nachtrag mit Patricks Zahlen oder einen Hinweis, wenn sein Bericht fehlt; Zustellung über `usage-meldung.sh` (UserPromptSubmit, sonst still), ohne HQ eine Zeile beim Sessionstart. Echter Lauf über 24 h: 29 s, 116 Sessions.

- **Runde 2 nach der Abnahme von 1e8005a (Security rot, behoben):** Prüfer im Workflow ohne Bash, nur Read/Grep/Glob, `--permission-mode default`, `--setting-sources user`, `/proc` und `.git` verboten; jede Stufe ein eigener Job, Urteil mit frischem Checkout; Head-Dateien roh per `git cat-file` (keine Symlinks, keine `.gitattributes`-Wirkung, kein ext-diff). Übergang für Repos ohne Workflow: lokale Sperre auch für API-Merge und Fork-PRs (Ruleset für apps zurückgestellt: dort pushen Pipelines direkt auf main). PLUGIN-042: Zustellung nur in der HQ (Patrick beim Sessionstart), nur an private Repos, Kanaltexte gefiltert, Zustand in `${CLAUDE_PLUGIN_DATA}`, `async`-Hook, Drift-Test. Session-Token je Repo-Besitzer (`gh-je-owner.sh`), weitere Proben im Healthcheck, Gegenprobe um `/merges`, `PATCH refs`, `pending_deployments` und Environment-Regeln erweitert.

- **Runde 3 nach der Abnahme von d70db1a:** Prüfer-Lesen nur im Arbeitsordner (`--tools` als Positivliste, belegt), Pfade NUL-fest, Tests aus `main` gegen den Head (`tests-main`), kein Lauf bei `edited`, Migrationen/SQL verlangen deterministisch die Freigabe, Zusammenfassung geschwärzt; Übergangs-Sperre in `guards.sh` für jeden Befehl mit „merge“, fail-closed, sperrt auch `eval`/`sh -c`/`xargs`/`command`/Pfad/Variable – (in Runde 4 durch die unveränderte alte Wache ersetzt); Token-Rechte ehrlich (Commit-Status erlaubt, im Tor-Repo wirkungslos; eigenes Token für Repos mit Workflow-Pipelines), Admin-Reste prüfen; Gegenprobe bricht ohne Ruleset ab und prüft die PR-Nummer; Zähler je Session; keine privaten Bezüge.

- **Runde 4 nach der Abnahme von 0b15191:** Entscheidung der HQ: Die Merge-Wache aus v2.10.4 bleibt unverändert als Übergangsmodul (`hooks/uebergang/`: `merge-tor.awk`, `merge-wache.sh`, ihre Tests aus `main`, 406 Fälle); `merge-komfort.sh` entfällt. Ergänzt um Tor-Erkennung des Ziel-Repos per `gh api` (Workflow im Default-Branch **und** Ruleset-Check 15368, Arbeitsordner = Ziel, sonst Übergang), Check-Run neben Status-Kontext und Fork-Sperre. `/abnahme` schreibt im Übergang wieder Urteilsdatei plus Status. Solver-Flag je Session (seit Runde 5 trägt es die Session-ID, siehe unten). `tests-main`: Tor-Tests zuerst, Hook-Tests getrennt. Prüfer ohne MCP-Werkzeuge (`mcp__*`, belegt). Doku: Grenzen im Übergang und von `tests-main`, „neuer Commit statt Re-run“, Fork-Läufe nie freigeben, Ausnahme-Token nur für ein Repo (Gegenprobe prüft es), Abschalter. Klasse `tor` auch für `hooks/uebergang/tests/`, Migrationen ohne Groß-/Kleinschreibung. Healthcheck: fehlender Wrapper, `.git-credentials`, Git Credential Manager, `GH_TOKEN` in Shell-Startdateien, nicht lesbare Fork-Freigabe als Warnung. Expertenpunkte: Eskalationszähler nur für Bash (`matcher`), gitleaks nur bei Geheimnis-Kandidaten, Mindestversion 2.1.328 überall und als `engines`, Statusline-Doku zu `rate_limits` korrigiert, Event-Liste der CI vollständig; git-Hooks schreibt der Sessionstart schon seit Runde 3 nur bei Änderung.

- **Runde 5 (letzte) nach der Abnahme von be7475f:** Aufgesetzt auf v2.10.5 (#36). Security K1 Tor-Modus nur für PRs in den Default-Branch, Regeln für genau diese Basis, nur Check-Runs zählen; K2 Gegenprobe prüft Ausnahme-Tokens mit dem echten gh per Schreibprobe ohne Wirkung; K3 Solver-Flag trägt die Session-ID (nur der eigene Aktivierungsbefehl legt es an); K4 Healthcheck prüft `.netrc` und Credential-Helfer mit Token; K5 `Interrupt` aus der Event-Liste. Experte: `--restricted` als zweite Schicht der Prüfer (CLI-Beleg), keine schreibende Healthcheck-Probe, git-Hooks nur bei geänderter Plugin-Version bzw. Prefix, Shellcheck auf altem Niveau und CI-Stufe warning für neue Dateien, tote Kanäle Pushover/WhatsApp entfernt, CHANGELOG/Statusline richtiggestellt. HQ und `/fertig`: HQ.md schlank (≤ ca. 6 KB, Archiv `HQ-archiv.md`, Anker warnt ab 8000 Bytes), PreCompact-Hook mit Anweisungen für die Zusammenfassung (belegt), CI im Hintergrund abwarten, Unter-Sessions jeden Turn prüfen, Kontingent vor Opus-Prüfrunden.

**Größe:** v3-Kern (Hooks + Skills + Skripte) 1653 Zeilen = **39,5 %** von v2.10.5 (4181; dort sind die 293 Zeilen von `notification-push.sh` aus #36 schon enthalten, sie kamen unverändert mit). Gegen die alte Basis v2.10.4 (3918, ohne #36) wären es 42 %, ohne `notification-push.sh` 35 %. Übergang getrennt: `hooks/uebergang/` 940 Zeilen (dazu 810 Zeilen Tests) – fällt weg, sobald alle Repos ein Tor haben. Dazu das Tor (`.github/abnahme` + `abnahme.yml`): 564 Zeilen.

### Schutz vorher → nachher
| Schutz in v2.10.4 | in v3.0.0 | Bewertung |
|---|---|---|
| Merge nur mit Abnahme: awk-Wache (lokal, alle Repos) + Urteilsdatei + Status `abnahme` (von jeder Session setzbar) | **Tor-Repos:** Ruleset verlangt Check `abnahme` von GitHub Actions (15368), gesetzt nur von `abnahme.yml`; Session-Token je Besitzer. **Repos ohne Tor (Übergang):** dieselbe awk-Wache unverändert (`hooks/uebergang/`, alle Tests aus v2.10.4), Urteilsdatei + Status `abnahme` (weiter von einer Session setzbar); dazu Fork-Sperre und Check-Run | Tor-Repos stärker; Übergangs-Repos gleich stark wie v2.10.4 (dieselbe Wache), mit Fork-Sperre |
| Abnahme und Security lokal (Opus/high, Opus/xhigh, mit Bash: Tests und gitleaks selbst), gestartet von HQ bzw. Bauer | Tor-Repos: Stufe 1 deterministisch (CI, gitleaks) + Prüf-Jobs ohne Bash mit derselben Prüftiefe. Übergangs-Repos: die prüfende Session lässt Tests und gitleaks selbst laufen und gibt die Ausgaben den Prüfern (nur lesend) | gleich tief; Tests und gitleaks jetzt deterministisch statt im Agenten |
| Ja des Menschen als `<sha>.freigabe`-Datei | Klick in Environment `freigabe` (Pflicht-Prüfer) | stärker |
| Geheimnis-Scan aller Commits beim Sammel-PR (Anweisung an den Agenten) | Gitleaks über alle PR-Commits, Pflicht in Stufe 1 | stärker |
| `--match-head-commit` Pflicht, `--admin` gesperrt | Merge-Wache (gleich, in allen Repos); dazu gilt der Check nur für den Head; `--admin` mit Session-Token wirkungslos | gleich |
| Merge über API, GraphQL, `eval`, `bash -c` gesperrt (awk-Leser) | Tor-Repos: Server lehnt jeden Weg ab (Gegenprobe d, e). Übergangs-Repos: lokal gesperrt, fail-closed | gleich bzw. stärker |
| Secret-Guard Bash/Edit (Muster + gitleaks) | `guards.sh`, gleiche Muster, fail-closed | stärker |
| Prod-Destruktiv-Guard, Migrations-Slot, Plugin-Datei-Schutz, settings.json-Schlüssel, Cross-App | `guards.sh`, gleiche Regeln, fail-closed | stärker |
| Eskalation: Block ab 4 Fehlern, Hinweis ab 3 per stderr | Block gleich; Hinweis als `additionalContext` | stärker (Claude sah den alten Hinweis nicht) |
| Starter blockt, wenn ein Wach-Skript fehlt | `onFailure: "block"` | gleich |
| Ohne jq blockt das Merge-Tor | Ohne jq blocken alle Wachen | stärker |
| git-Hooks: Ticket-ID, gitleaks, Branch frisch + Tests | `git-hook.sh`, gleich | gleich |
| HQ-Anker bei Start, Resume, Compaction | `session-start.sh`, gleich, jetzt auch nach Clear belegt | gleich |
| Compact-Anker (Branch, Ticket, BLOCKERS) | `session-start.sh` | gleich |
| HQ.md-Fremdprüfung über Zeile 2 (PLUGIN-027) | entfällt mit dem Wechsel: Fremde HQ.md entstanden nur durch wiederverwendete Ordner nach einem Wechsel | Ursache entfällt |
| Updates wirken sofort in laufenden Sessions (`starter.sh`) | offizielles Marketplace-Auto-Update; neue Hooks nach `/reload-plugins` bzw. Neustart; Healthcheck prüft `autoUpdate` | anders: offizieller Weg, Plugin wird eingefroren |
| Stop-Hinweis (uncommitted, Blocker) und HEAD-Drift-Warnung | entfallen | waren wirkungslos: `exit 0` mit stderr erreicht Claude nicht |
| Advisor-Migration v1.3 (einmalig) | entfällt | erledigt: Marker auf dem MacBook gesetzt |
| Ruleset: PR-Pflicht, Check `abnahme`, keine Ausnahmen | dazu Force-Push- und Löschsperre für `main` | stärker |
| (neu) | Prüfer im Workflow ohne Bash, Jobs getrennt, Rechte-Modus `default`, Fork-PRs abgelehnt | neu |

**Übergangsfenster:** Mit dem Auto-Update auf 3.0.0 fällt die awk-Wache in allen Repos weg. Reihenfolge, damit nichts offen ist: (1) Justins Schritte 1–3 für work-convention-plugin, dann ist das Tor dort hart; (2) apps und übrige Repos laufen ab sofort über die lokale Sperre (gh pr merge nur direkt bei grünem Status, alle verschleierten Formen und API-Merge gesperrt, fail-closed) – Direkt-Push auf `main` war dort auch vorher offen; (3) ein Ruleset (`github-merge-tor.sh <repo> --anwenden`) sperrt zusätzlich API-Merge und Direkt-Push auf dem Server, sobald die Pipelines nicht mehr direkt auf `main` pushen (apps: Pipelines pushen dort direkt auf `main`) – Entscheidung offen; (4) Ziel: `abnahme.yml` in jedem Repo.

## [2.10.5] — 2026-12-11

### Added: Einstellung `push_nach_minuten` – Patricks Anforderung aus PR #38 in einem Mechanismus (PLUGIN-041, KCHQ-104)
- **Warum:** Patrick (11.12.2026) möchte eine Meldung, wenn eine Session länger als 5 Minuten auf ihn wartet. Justin will sie spätestens nach 5 Minuten. #38 hätte dafür einen zweiten Mechanismus gebaut: einen async-Hook, der die Wartezeit abschläft. Er wäre am Hook-Timeout von 600 s gescheitert und hätte die App-Freigaben für MCP nicht gesehen. Jetzt gibt es einen Mechanismus, den aus PLUGIN-039.
- **`push_nach_minuten`** (Plugin-Einstellung, Zahl 0–120, Standard 5 für alle) ersetzt die festen 300 s in `notification-push.sh`. Sie gilt für Rückfragen und App-Freigaben gleich. Ungültige Werte zählen als 5, Werte über 120 als 120.
- **0** = Rückfragen sofort, wie v2.2, mit 5-min-Dedup in `notify.sh`. App-Freigaben kommen dann nach 1 min, sonst käme vor jedem MCP-Aufruf ein Push.
- **Nur echte Wartestellen:** `permission_prompt`, `elicitation_dialog`, `elicitation_url_dialog`, `agent_needs_input` und leerer Typ. **Nicht `idle_prompt`**: Eine fertige Session ist keine Freigabe.
- **Titel wie in #38:** „Claude wartet seit N min: <worktree> (<typ>)“. N ist die echte Wartezeit.
- **Nicht dazu:** Patricks Filter `NTFY_NUR_WARTEN` in `notify-ntfy.sh` und `notify.sh` bleibt in #38. Die HQ Work-Plugin klärt das mit Patrick.
- **Tests:**
  - `--wartezeit` für die Werte leer, 1, 0, ungültig, >120 und 5.0
  - Einstellung in `plugin.json` vorhanden
  - 0 → Rückfrage sofort ohne Prüfer
  - `idle_prompt` → kein Push
  - Titelmuster angepasst

### Changed: Plugin-Arbeit baut, prüft und mergt nur die HQ Work-Plugin (PLUGIN-040)
- **Warum:** Justin am 11.12.2026: Auch die Abnahme passiert bei der HQ Work-Plugin. Andere HQs, etwa MacPalette, melden nur, was passiert ist. Die HQ Work-Plugin behebt es und führt es zusammen, sobald es grün ist.
- **`skills/gelernt`:**
  - **Harte Regel und Schritt 5a:** Gibt es eine nicht archivierte HQ Work-Plugin, die nicht die eigene Session ist, bekommt sie per `send_message` die Regel, das Zitat, das Datum und den Anlass. Es gibt keine eigene Unter-Session und keine eigene Abnahme.
  - **Rückfall** (keine HQ Work-Plugin, etwa bei <Partner>, oder die Session ist sie selbst): eigene Unter-Session und `/abnahme`, wie bisher.
  - Die Meldezeile nennt beide Wege.
- **`skills/hq`, Merge-Tor:** „Nichts wird an eine andere HQ weitergereicht“ gilt jetzt nur für Projekt-Arbeit. Plugin-Arbeit geht als Meldung an die HQ Work-Plugin.
- **Regelblock unverändert:** Er sagt schon „/gelernt, Regeln für alle als PR ins Plugin“, den Weg regelt `/gelernt`. Er liegt bei 994 Zeichen (Justin) bzw. 1048 (neutral), ein Halbsatz mehr würde die 1000 weiter reißen.
- **Tests:** 5 Texttests (5a mit Rückfall, harte Regel, hq-Satz, personenneutral). Der Test aus PLUGIN-024 prüft jetzt den neuen Satz.
- **Nachbesserung nach Abnahme #36:** Der Absatz „Nichts wird an eine andere HQ weitergereicht“ in `skills/abnahme` und `docs/MERGE_TOR.md` ist an die Ausnahme für Plugin-Arbeit angeglichen.
- Nicht dazu: Umbau (Clear statt Wechsel, harter Status), PLUGIN-037/038.

### Fixed: Push, wenn eine Session auf eine Freigabe wartet – auch bei Freigaben der App (PLUGIN-039)
- **Ursache (belegt am Transkript von MACP-007):**
  - MACP-007 lief im Bypass-Modus und hing dreimal am App-eigenen Freigabe-Dialog von `mcp__Claude_Browser__preview_start`: 10:06→13:00 UTC (173 min), 13:02→13:15 und 13:47→14:19.
  - Claude Code sieht dabei nur einen laufenden MCP-Aufruf. Ein Notification-Ereignis kommt nie, `notification-push.sh` lief also gar nicht. Im `notify.log` des Haupt-Checkouts steht am 11.12. nur ein `warten` um 09:16, vor dem Start von MACP-007.
  - ntfy-Topic, `push_wenn_wartet` und `notify.sh` waren in Ordnung: Der Eintrag um 09:16 zeigt `ntfy=1`.
- **`hooks/notification-push.sh`:**
  - Neu auch am `PreToolUse` von `mcp__.*` und `AskUserQuestion`. Steht nach 5 min zur `tool_use_id` noch kein `tool_result` im Transkript, geht genau ein Push („<Werkzeug> läuft ohne Ergebnis – Freigabe in der App nötig?“). `*__build` ist ausgenommen.
  - Notification-Ereignisse pushen ebenfalls erst nach 5 min und nur, wenn das Transkript seitdem still ist. Wurde vorher freigegeben, geht kein Push. `auth_success` löst keinen aus.
  - Je Session läuft ein abgekoppelter Prüfer in eigener Prozessgruppe (seit Runde 4 per `set -m`, vorher perl `setsid`), Zustand unter `.claude/state/warten-<session>/`. Ein neues Ereignis verschiebt die Frist auf „neues Ereignis + 5 min“.
  - Der Titel nennt den Worktree (`cwd`), nicht den Haupt-Checkout.
  - `stat -c` vor `stat -f`, weil `stat -f` unter Linux das Dateisystem abfragt.
  - Für Tests: `WC_WARTEN_SEK`, `WC_WARTEN_GNADE`.
- **`hooks.json`:** neue Registrierung `PreToolUse` `mcp__.*|AskUserQuestion`, jetzt 15. Die neue Registrierung braucht einen Neustart bzw. `/reload-plugins`.
- **Nachbesserung nach Abnahme #36:**
  - **MUSS 1, Subagenten:** PreToolUse im Subagenten meldet den Haupt-`transcript_path`, das `tool_result` steht aber in `<transkript>/subagents/agent-<agent_id>.jsonl`. Ohne Fix kam ein Fehl-Push für längst fertige Aufrufe. Jetzt merkt sich der Marker `agent_id` und sucht dort mit.
  - **MUSS 2, gleichzeitige Ereignisse:** Vorher ergaben 6 parallele Ereignisse 2 Prüfer und 2 Pushes. Jetzt startet ein Prüfer nur mit der Sperre `warten-<session>.lock` (`mkdir`, atomar). Gepusht wird nur nach einem erfolgreichen `mv` des Markers. Der Prüfer gibt nur die eigene Sperre frei.
  - **Verwaiste Sperre:** Sie zählt nur, wenn die PID lebt **und** ihre Kommandozeile der Prüfer für genau diesen Marker ist. Eine wiederverwendete PID blockt nicht mehr.
  - **Parallele MCP-Aufrufe:** Hängt ein früherer Aufruf, kommt der Push trotzdem. Seit Runde 2 liegt dafür je ID eine eigene Datei vor (siehe unten).
  - **`hooks.json`:** Der Befehl endet auf `|| true`. Ein Syntaxfehler oder eine abgeschnittene Datei (bash exit 2) blockt so nie die MCP-Aufrufe. `async: true` ist für PreToolUse nicht belegt und wird deshalb nicht genutzt.
  - **Ohne jq oder bei fremdem Ereignis:** exit 0, kein Marker, kein Push. Die Eingabe liest ein einziger jq-Lauf statt sechs.
  - **AskUserQuestion-Text:** „AskUserQuestion wartet auf deine Antwort“.
  - **`scripts/notify-ntfy.sh`:** Der Text geht per `printf '%s' | curl --data-binary @-`, damit ein führendes `@` keine Datei liest. Das Problem bestand schon vorher.
  - **Test-Runner:** „ohne Topics“ entfernt `NTFY_TOPIC_*` und `CLAUDE_PLUGIN_OPTION_NTFY_TOPIC_*`. Neue Tests: Subagent (mit und ohne Ergebnis), 6 parallele Ereignisse, zwei Aufrufe mit hängendem ersten, verwaiste Sperre, ohne jq, fremdes Ereignis, kaputte Eingabe, abgeschnittene Datei, `@`-Text.
- **Nachbesserung nach Abnahme #36, Runde 2 – einfacherer Aufbau statt feinerer Sperren:**
  - **Zustand je Session in `.claude/state/warten-<session>/`:**
    - `ids/<tool_use_id>`: je offener Aufruf eine eigene Datei, atomar angelegt und gelöscht. Ein Neuschreiben des Markers entfällt, gleichzeitige Ereignisse verlieren keine ID mehr. Vorher kamen bei 30 Sessions mit je 6 Aufrufen, von denen 1 hing, nur 8 von 30 Pushes.
    - `notif`: die Rückfrage, getrennt von den IDs. Bleibt eine `permission_prompt` offen und ruft ein Subagent ein MCP-Werkzeug mit sofortigem Ergebnis auf, kommt wieder 1 Push wie auf main (vorher 0). Eine Rückfrage löscht keine IDs mehr.
    - `lock/`: PID-Datei und Herzschlag. Der Prüfer erneuert die mtime alle ≤ 30 s. Die Sperre ist verwaist, wenn die PID nicht lebt oder der Herzschlag älter als 90 s ist. Kein ps-Abgleich mehr, also auch kein Problem mit Umlauten im Pfad (vorher 40 Ereignisse → 40 Prüfer). Das Ereignis schreibt die PID sofort.
  - **Ein Push je Wartephase:** Ist eine Rückfrage oder eine ID ≥ 5 min offen, geht ein Push. Danach gilt alles bis dahin Offene als gemeldet (`ids/<id>.gemeldet`, nach 24 h ohne Ergebnis aufgeräumt). Eine neue Wartephase beginnt erst mit einem neuen Ereignis.
  - **Startfehler:** Startet der Prüfer nicht, gilt seine Sperre sofort als verwaist (tote PID), und das nächste Ereignis startet ihn neu. Die 0,2-s-Prüfung mit perl aus Runde 2 ist seit Runde 4 entfallen.
  - **Fehler bei Dateioperationen:** Der Prüfer wartet 1 s und endet nach 3 Fehlern. Lässt sich nach dem Push nichts abräumen, endet er sofort statt erneut zu pushen. Vorher lief eine Endlosschleife, 32 Durchläufe in 3 s.
  - **Test-Runner:** `|| true` ist nur noch für `notification-push.sh` erlaubt. Ein Gegentest prüft, dass `pre-bash-guards.sh` und `pre-edit-guards.sh` es nie bekommen. Der curl-Stub läuft ohne `NTFY_TOKEN`.
  - **`plugin.json`:** `push_wenn_wartet` sagt jetzt „nach 5 min“ statt „sobald“.
  - **Neue Tests (Phase 2, eigene Wartezeit):**
    - 30 Sessions × 6 parallele Aufrufe → 30 von 30 Pushes
    - Rückfrage plus Subagent-MCP → 1 Push
    - MCP hängt, danach Rückfrage → 1
    - Umlaut-Pfad mit 10 Ereignissen → 1
    - schreibgeschützter Ordner → exit 0, kein Push
    - nicht abräumbar → höchstens 1 Push, Prüfer beendet
    - Startfehler → 1
- **Nachbesserung nach Abnahme #36, Runde 3 (Doppel-Push):**
  - **Erst übernehmen, dann pushen:** Jeder fällige Eintrag wird per `mv` übernommen (`ids/<id>` → `.gemeldet`, `notif` → Claim-Datei). Gepusht wird nur, wenn mindestens ein `mv` geklappt hat. Von zwei Prüfern bekommt jeden Eintrag nur einer.
  - **Sperre noch meine?** Am Schleifenanfang prüft der Prüfer, ob `lock/pid` noch seine PID ist, sonst endet er. Das deckt den Fall ab, dass er nach einem Ruhezustand weiterläuft, obwohl ein anderer übernommen hat.
  - **Verwaiste Sperre:** Übernehmen darf nur, wer die Übernahme-Sperre `lock.uebernahme` per `mkdir` bekommt; darin wird erneut geprüft.
  - **Repro der Abnahme** (tote PID + 8 parallele Ereignisse): alter Stand 3–5 Pushes je Lauf, neuer Stand 5 von 5 Läufen mit genau 1.
  - **Kein Kreisen ohne Pause:** Hauptschleife und Neustart-Prüfung stufen gleich ein, was aktiv ist. Fremde Dateien in `ids/` und ungültige Zeiten werden aufgeräumt. Ein erledigter, aber nicht löschbarer Eintrag gilt als inaktiv. Ein erneutes Holen der Sperre und ein gescheitertes Übernehmen zählen als Fehler (1 s Pause, nach 3 Ende).
  - `touch` nur auf einen bestehenden Sperr-Ordner.
  - IDs und `agent_id` dürfen höchstens 200 Zeichen lang sein.
  - „seit N min“ wird abgerundet.
  - **Ohne stderr:** Umleitungen auf `lock/pid` und Tmp-Dateien sind geklammert, sonst meldet bash den Fehler, bevor `2>/dev/null` greift. Das betraf Fälle, in denen der Prüfer schon vor dem PID-Schreiben fertig war.
  - Zustands-Ordner anderer Sessions ohne Einträge, die älter als 24 h sind, werden aufgeräumt (seit Runde 4 im Prüfer, siehe unten).
  - **Tests:**
    - verwaiste Sperre + 8 parallele Ereignisse (5 Sessions) → je 1 Push
    - Prüfer per SIGSTOP angehalten, Herzschlag veraltet, neues Ereignis → 1 Push; der alte Prüfer endet
    - drei Kreisel-Fälle (fremde Datei, ungültige Zeit, nicht löschbar) → kein Push, kein Prüfer mehr
    - ID mit 250 Zeichen → kein Eintrag
    - Aufräumen alter Ordner
    - „MCP hängt, danach Rückfrage“ jetzt mit `permission_prompt`
- **Nachbesserung nach Abnahme #36, Runde 4:**
  - **Schnell im Takt jedes MCP-Aufrufs:** Das Aufräumen alter Ordner läuft nicht mehr im Hook, sondern im abgekoppelten Prüfer, höchstens 1× je Stunde (`.warten-aufgeraeumt`). Ein `find` sucht die Ordner, gelöscht wird nur per `rmdir`/`rm -f`. Abgekoppelt wird per `set -m` (eigene Prozessgruppe) statt perl, ohne 0,2 s Warten. Gemessen mit 500 alten Ordnern: 77 ms für das erste und 95 ms für jedes weitere Ereignis, vorher 13 s.
  - **Nie über Symlinks:** Ist der Zustands-Ordner, `ids/`, `lock` oder `.claude/state` ein Symlink, endet der Hook bzw. Prüfer. In `ids/` wird nur `rm -f` verwendet. Das Aufräumen lässt Symlink-Ordner aus.
  - **Kein verlorener Push:** Das Neuholen der Sperre zählt nicht mehr als Fehler. Vorher endete der Prüfer beim 3. Neuholen, und der auslösende Eintrag blieb ohne Prüfer. Der Test mit verbreitertem Fenster ist auf dem alten Stand rot und jetzt grün.
  - **Übernahme-Sperre mit PID:** Eine Sperre mit toter PID blockt nicht mehr, eine ohne PID nur 2 s statt 10 s.
  - **Zeitwerte:** nur Ziffern, keine führende 0, höchstens 10 Stellen. Vorher brach `08` den Prüfer unter bash 3.2 ab.
  - Alle `rm` schweigen auf stderr.
- **Nachbesserung nach Abnahme #36, Runde 5:**
  - **Übernahme-Sperre mit Zeitgrenze:** Eine lebende PID blockt höchstens 10 s. PID `0` und ungültige PIDs gelten als tot, auch bei der Haupt-Sperre (`kill -0 0` träfe die eigene Prozessgruppe). Vorher kam nach SIGKILL plus PID-Wiederverwendung kein Push mehr.
  - **stderr:** `exec 2>/dev/null` vor `set -m`, weil `set -m` selten „child setpgid … Operation not permitted“ meldet. Ein Test mit 300 Prüfer-Starts zeigt, dass stderr leer bleibt.
  - **Aufräumen:** Ist die Stempeldatei ein Symlink, endet das Aufräumen. Ordnernamen werden NUL-getrennt gelesen (`find -print0`, `read -d ''`), nur direkt unter `state/`. Ein Zeilenumbruch im Namen ergab vorher einen relativen Pfad im Arbeitsordner.
  - **Test „Startfehler“:** heißt jetzt „nohup kaputt → das nächste Ereignis heilt“, weil perl seit Runde 4 nicht mehr verwendet wird.
- **Verhaltensänderung seit Runde 3:** Lässt sich `ids/` nicht beschreiben, kommt kein Push mehr (vorher 1), weil sich kein Eintrag übernehmen lässt.
- **Keine Cron-Wache in der HQ:** Der Hook deckt den Fall deterministisch und ohne Tokens ab. Eine Wache alle 2 min hätte je Lauf einen Turn der HQ verbraucht.
- **Tests:** Trockenlauf mit einem Stub für `notify.sh`, 16 Fälle:
  - Notification: genau ein Push, wenn die Session noch wartet; keiner, wenn vorher freigegeben wurde; ein Push bei doppeltem Ereignis.
  - MCP-Werkzeug ohne Ergebnis: genau ein Push. Mit Ergebnis: keiner.
  - Erster MCP-Aufruf fertig, zweiter hängt: ein Push für den zweiten.
  - AskUserQuestion: ein Push.
  - Bash und `*__build`: kein Marker.
  - `auth_success` und „abgeschaltet“: kein Push.
  - Marker und PID-Datei sind danach weg.

## [2.10.4] — 2026-12-11

### Changed: Texte zu Freigabe und Herkunft geschärft (PLUGIN-034)
KANN-1 bis KANN-4 aus Security-Review #32 Runde 4. Die Abschnitte von 2.10.3 bleiben wie veröffentlicht; was dort überholt ist, regelt dieser Abschnitt.
- **Regelblock:** nennt jetzt beide Fälle, in denen es ein Ja braucht, obwohl die Abnahme bestanden ist. „Schaltet schon der Merge scharf: Ja vor dem Merge. Security rot: beheben, neu prüfen; nicht behebbar: Ja.“ Die Längengrenze in den Tests ist jetzt 2000 Bytes (Vorgabe HQ, wie in CLAUDE.md „< 2000 Zeichen“).
- **`agents/abnahme.md` Schritt 7, im Zweifel scharf:** Lässt sich nicht belegen, dass der Merge nichts scharf schaltet, gilt `freigabe_noetig: true` mit Grund. Gemeint sind Integrationen außerhalb des Repos: die Supabase-GitHub-Integration, die Migrationen beim Merge anwendet, und Vercel/Netlify per Git-Integration ohne Datei im Repo.
- **`agents/security-reviewer.md`:** Destruktive Migrationen meldet er immer, auch wenn sie fachlich gewollt sind.
- **`skills/abnahme` und `skills/fertig`:** „Im Zweifel gilt: mit HQ, zuerst an die startende Session melden.“ (Erkennung der Einzelsession, PLUGIN-031). `skills/fertig` Schritt 9 nennt jetzt auch „Merge = Scharfschalten“.
- **Überholt in 2.10.3** (nicht umgeschrieben): Im Abschnitt zu PLUGIN-030 steht „Außenwirkung, Produktion und Plugin-… brauchen weiter das Ja“. Das gilt seit PLUGIN-032 nicht mehr, ein Ja braucht es nur vorm Scharfschalten. Im Abschnitt zu PLUGIN-032 steht „`freigabe_noetig` nur noch bei einem solchen unbehebbaren roten Befund“. Dazu kommt „Merge = Scharfschalten“, siehe die Fixes in 2.10.3 und diesen Abschnitt.
- Nicht dazu: Logik der Wache (PLUGIN-033), technische Herkunftsprüfung (K1).

### Changed: Merge-Wache mit Positivliste statt Shell-Nachbau (PLUGIN-033)
- **Warum:** PLUGIN-029 wollte bloße Erwähnungen des PR-Merge-Befehls (`grep`, `echo`, Kommentar, Commit-Text) freigeben, indem der Leser die Shell-Grammatik genauer nachbaut. Drei Security-Runden zu #32 fanden 11 Stellen, an denen bash 3.2 oder zsh anders lesen; jede gab einen echten Merge frei. PLUGIN-029 wurde deshalb aus 2.10.3 genommen.
- **Neu (`merge-tor.awk`, Funktion `positiv()`):** Eine Erwähnung ist nur frei, wenn der **ganze** Befehl einer festen Positivliste entspricht. Diese prüft ein eigener, strenger Leser, unabhängig vom Shell-Nachbau:
  - Außerhalb von `'…'`, `"…"` (ohne `$`, Backtick, `\`, `!`) und `<<'WORT'`-Körpern nur unkritische Zeichen, `;`, `&&`, `||`, `|`, `>/dev/null`, `2>&1` und ein `<<'WORT'` je Zeile.
  - Kommentar nur als ganze Zeile.
  - Befehle nur `echo`, `cat`, `head`, `tail`, `wc`, `grep`/`egrep`/`fgrep`, `cd`, `pwd`, `true`, `git commit|log|show|diff|status`, `gh pr|issue create|edit|comment|view|list|checks|diff|status`, mit festen Optionslisten. `printf` fehlt bewusst (zsh `%d` rechnet).
  - `pre-bash-guards.sh` lässt eine Erwähnung nur bei `POSITIV=1` und ohne echten Merge durch. Alles andere mit Erwähnung blockt wie in 2.10.2.
- **Commit- und PR-Texte** mit Erwähnung gehen über `git commit -F - <<'EOF'` bzw. `gh pr create|edit|comment --body-file - <<'EOF'`. `"$(cat <<'EOF' …)"` mit Erwähnung blockt, weil bash 3.2 `$(` an einer `)` im Text beendet. Das steht in `docs/MERGE_TOR.md` und `skills/fertig`.
- **Vorbestehende Lücken geschlossen:**
  - R3-3: zsh-Zahlenbereich `/dev/fd/<0-1>` bzw. eine Umleitung ohne Ziel. Der Leser nahm das folgende `gh` als Dateiziel.
  - K-a/R3-4/Befund A: gh-artiges Wort, auch maskiert (`g\h`, `g''h`, `"g"h`), oder Variable in ausgeführtem Text, sobald das Merge-Wort im Befehl steht (`$(xargs gh pr)`, `$(xargs $G pr)`).
- **Getestet:**
  - Alle 309 Repros aus Security #32 R1–R3 und Abnahme R3, jeweils ganzer Hook ohne Urteil, Status FAILURE, Stub-gh, ausgeführt in bash 3.2, zsh 5.9 und der nachgebauten Claude-Code-zsh: Jeder Fall, der in einer Shell mergt, blockt (0 Ausnahmen). Frei bleiben 13 Fälle, die nirgends etwas ausführen.
  - Im Runner: 30 Fälle als Block-Test und als Differenztest „Shell führt aus → Wache blockt“ (bash/zsh; ohne zsh nur bash), 9 Positivfälle frei und ohne Merge in bash/zsh, 13 weitere Block-Tests (u. a. `"$(cat <<'EOF' …)"` mit Erwähnung, `cat --pager`, `printf`, `<<EOF` ohne Zitat, `''`) und 1 Doku-Test.
  - Gegenprobe mit Leser und Wache von 2.10.3: 19 rot (10 vorbestehende Durchlässe, 9 Positivfälle).
- **Behoben nach Abnahme/Security #33 Runde 1 (S1, rot):** `--` beendete die Optionsprüfung bei `grep`/`rg`. Ist `--` der Wert von `-e` (bei rg auch `-E`/`-r`, gebündelt `-ie`), liest das Programm die Wörter danach weiter als Optionen, und `rg -e -- --pre=bash …` führte den erwähnten Text als Skript aus. Jetzt muss auch nach `--` jedes Wort mit `-` in der Liste stehen. `rg` ist ganz aus der Positivliste genommen (`--pre`, `--hostname-bin`, `-z`, `RIPGREP_CONFIG_PATH`). Die grep-Funktion aus dem Snapshot (ugrep mit `--filter`/`--pager`/`--view`/`--config`) ist damit auch hinter `-e --` geblockt. 7 neue Block-Tests (r01–r03, b01–b04). Differenztest und Repro-Lauf laufen jetzt mit rg und mit den Snapshot-Funktionen `grep`/`rg`.
- **Nicht dazu:** K1 (Herkunft der Session), `git grep -O`, K-b (späteres `. .git/COMMIT_EDITMSG`).

## [2.10.3] — 2026-12-11

> **Sammel-PR: Agents auf Stand (PLUGIN-028), roter Security-Befund ohne Ja des Menschen (PLUGIN-030), Abnahme ohne HQ (PLUGIN-031), bestandene Abnahme ist das Ja zum Merge (PLUGIN-032), Bündel ohne Warten (Nachtrag PLUGIN-025).** Opus bleibt Hauptmodell, Token-Sparen läuft über Delegation an Sonnet-Agents, nicht über das schwächste Modell.

> **PLUGIN-029 (Merge-Wache: Erwähnung als Text frei) ist nicht in diesem Release.** Drei Security-Runden fanden 11 Stellen, an denen der Nachbau der Shell-Grammatik von bash/zsh abweicht. Die HQ hat es deshalb herausgenommen; es kommt als PLUGIN-033 „Positivliste statt Shell-Nachbau“ im nächsten Bündel. `merge-tor.awk` ist unverändert gegenüber 2.10.2. Die Testzahlen in den Abschnitten unten stammen aus den Zwischenständen mit PLUGIN-029; der Endstand hat 694/694.

### Changed
- **`reviewer`: `haiku` → `sonnet`** (Denkstufe bleibt `medium`). Der Haiku-Pin war für den 30-Minuten-Anstoß gedacht, den es seit v2.0 nicht mehr gibt. Der Agent läuft nur noch auf Abruf und soll Abweichungen vom Ticket gründlich finden.
- **`security-reviewer`: Denkstufe `high` → `xhigh`** (Modell bleibt `opus`). Er ist Teil des Merge-Tors; ein übersehenes Risiko beim Löschen oder in Produktion ist teurer als die Tokens.
- Alle anderen Agents unverändert (abnahme opus/high, solver opus/xhigh, deployer opus/high, builder/debugger/tester sonnet/high, researcher sonnet/medium).
- **`docs/MODEL_ROUTING.md`:** Tabelle und Begründungen aktuell, `scout` gestrichen, Prüfskript auf die 9 heutigen Agents und `~/Developer/…` umgestellt. Es meldet zusätzlich `invalid effort` aus dem Debug-Log: Claude Code (gemessen 2.1.332) lädt einen Agent mit ungültigem `effort:` trotzdem und schreibt den Fehler nur ins Log. Die Beispielausgabe zeigt keine festen Modell-IDs mehr.

### Changed: roter Security-Befund vor dem Merge braucht kein Ja (PLUGIN-030)
- **Regel von Justin (11.12.2026):** Ein roter Security-Befund **vor** dem Merge wird behoben, dann laufen Security und Abnahme für den neuen Commit erneut. Ist die Wiederprüfung grün, ist die bestandene Abnahme das OK. Zum Menschen geht nur, was sich vor dem Merge nicht beheben lässt: eine Abwägung (Risiko bewusst tragen), etwas schon Gemergtes oder Live-Gegangenes, ein geleaktes Geheimnis. Außenwirkung, Produktion und Plugin-Hooks/-Skills/-Agents/-Skripte brauchen weiter das Ja.
- Geändert in `hooks/session-start-regeln.sh` („Außenwirkung oder Prod: zusätzlich ein Ja … Security rot: beheben, neu prüfen.“, neutraler Block 986 Bytes), `skills/abnahme/SKILL.md` (Einleitung, Schritt 5 und 10: rot → NICHT BESTANDEN, Befunde an die Bau-Session, nach dem Fix ab Schritt 1 mit neuem `security-reviewer`), `agents/abnahme.md` (Schritt 6: kein `freigabe_noetig` wegen Security außer Unbehebbarem) und `docs/MERGE_TOR.md` (Grundsatz).
- Dieselbe alte Regel stand auch in `skills/fertig/SKILL.md`, `skills/hq/SKILL.md` und `agents/security-reviewer.md` und wurde dort gleich angepasst, damit nichts widerspricht.
- Auf Bündel 1 (PLUGIN-024) angepasst: Schritt 5 im Abnahme-Skill sagte „Ein roter Security-Befund heißt `freigabe_noetig: true`“, jetzt heißt er Nein (Schritt 6), Befunde an den Bauer, neue Prüfung mit neuem `security-reviewer`. In der Freigabe-Liste (Abnahme-Skill, `docs/MERGE_TOR.md` Schritt 4) steht statt „roter“ jetzt „unbehebbarer Security-Befund“.
- Test-Runner: 5 neue Tests (Regeltext, alte Formulierung nirgends mehr, Ablauf rot → Bauer → neue Prüfung, Unbehebbares zum Menschen, Außenwirkung weiter mit Ja). Auf Bündel 1: 666/666 grün, Regelblock neutral 998 Bytes.

### Added: Abnahme ohne HQ (PLUGIN-031)
- **Auftrag von Justin (11.12.2026):** Patrick arbeitet mit dem Plugin, aber ohne HQ. Die Regel aus PLUGIN-024 („nur die HQ, nie der Bauer“) ließ in seinen Sessions niemanden abnehmen.
- **Neue Regel:** Wer gebaut hat, nimmt sich nie im eigenen Kontext ab. Eine **Unter-Session mit HQ** (Brief mit Sprachrohr-Regel und HQ-ID) meldet wie bisher PR und SHA an die HQ, die prüft und mergt. Eine **Einzelsession ohne HQ** startet `work-convention:abnahme` und `work-convention:security-reviewer` selbst als Subagenten, jeden mit eigenem Scratch-Ordner und frischem Kontext, und gibt ihnen nur PR, SHA, Kriterien und Diff, nicht die eigene Einschätzung. Bei Nein behebt sie und startet für den neuen SHA neue Subagenten, bei Ja speichert sie Urteil und Status und mergt selbst.
- Erkannt wird das am Brief, es gibt keine neue Einstellung (Lean Core).
- Geändert: `skills/abnahme/SKILL.md` (Absatz „Zwei Wege“, Schritte 5, 6, 10), `skills/fertig/SKILL.md` (Harte Regeln, Schritte 8 und 9), `docs/MERGE_TOR.md` (Schritte 3 und 4). Die HQ-Regel für HQ-Projekte bleibt, wie sie ist. `agents/abnahme.md` und `skills/hq/SKILL.md` sagen nichts zu „nur die HQ“ und bleiben unverändert. `session-start-regeln.sh` bleibt auch unverändert (neutral 998 Bytes, Grenze 1000).
- **Merge-Wache unverändert.** Sie prüft nur Urteil und Status für den Head-Commit, nicht, wer sie geschrieben hat.
- **Getestet:**
  - 4 Tests an der Wache mit einer Einzelsession außerhalb des Repos und nur dem zentralen Urteil: ohne Urteil geblockt, mit BESTANDEN und Status erlaubt, Status failure geblockt, NICHT_BESTANDEN geblockt.
  - 2 Text-Tests (beide Wege im Abnahme-Skill, Weg ohne HQ in fertig und MERGE_TOR) und 1 Test „kein neuer Schalter in userConfig“.
  - Der PLUGIN-024-Test auf „(nur die HQ, nie der Bauer)“ prüft jetzt „(die HQ; nie der Bauer im eigenen Kontext“.
  - 673/673 grün. Gegenprobe mit den Texten vor PLUGIN-031: die 2 Text-Tests rot (dazu der angepasste PLUGIN-024-Test), die 4 Tests an der Wache grün, weil sie schon richtig war.
- **Nicht getestet:** ein echter Ablauf in einer Einzelsession (Subagenten starten, Urteil speichern, mergen).

### Changed: Die bestandene Abnahme ist das Ja zum Merge (PLUGIN-032)
- **Regel von Justin (11.12.2026, „Ja, mit Grenze“, gilt für Justin und Patrick):** Eine bestandene Abnahme, plus bestandene Security, wo sie nötig ist, **ist** das Ja zum Merge. Das gilt auch für Hooks, Skills, Agents und Skripte des Work-Plugins und für Prod-Code. Ein Ja des Menschen braucht es nur noch **vor dem Scharfschalten** von etwas, das unumkehrbar nach außen wirkt: dem ersten echten Versand oder Post bzw. höheren Limits, echten Zahlungen oder Trades, einer Prod-Migration, die Daten unwiderruflich löscht oder umschreibt. Dazu kommt ein roter Security-Befund, der sich vor dem Merge nicht beheben lässt (PLUGIN-030). Begründung: Gemergter Code lässt sich zurücknehmen, eine verschickte Mail nicht.
- **`freigabe_noetig`** setzt die Abnahme nur noch bei einem solchen unbehebbaren roten Befund. Was vor dem Scharfschalten ein Ja braucht, meldet sie als neues Feld **`scharfschalten_ja: [...]`**. Das blockt den Merge nicht.
- **Merge-Wache:** Die Logik bleibt, wie sie ist: `freigabe_noetig` ohne `<sha>.freigabe` blockt, unbekannte Felder wie `scharfschalten_ja` sieht sie nicht. Meldetext und Kommentar nennen jetzt den unbehebbaren Security-Befund. `scripts/github-merge-tor.sh` und `merge-tor.awk` werten `freigabe_noetig` nicht aus.
- **Regelblock:** „Ein Ja von <Mensch> nur vorm Scharfschalten (Versand, Zahlung, Löschen), danach klein starten.“ statt „Außenwirkung oder Prod: zusätzlich ein Ja …“. In der /gelernt-Zeile fällt „(Merge nach Ja)“ weg. Neutral 998 Bytes (Grenze 1000).
- Geändert: `skills/abnahme` (Absatz oben, Schritte 8 und 9, neu „Scharfschalten“), `agents/abnahme` (Schritte 7 und 8, JSON-Feld), `agents/security-reviewer` (prüft Angreifbarkeit, nicht, ob etwas fachlich gewollt ist), `skills/fertig` (Beschreibung, Harte Regeln, Schritte 9 und 11), `skills/gelernt`, `skills/hq`, `skills/lagebild` („Merge-OK“ war dort noch als „nur der Mensch“ gelistet), `docs/MERGE_TOR.md`, `docs/HOOKS.md`.
- **Getestet:**
  - 3 Tests an der Wache: `scharfschalten_ja` gesetzt → erlaubt; unbehebbarer Befund ohne Ja → geblockt mit neuer Meldung; mit `<sha>.freigabe` → erlaubt.
  - 4 Text-Tests, darunter „alte Merge-Ja-Regel nirgends mehr“ in Regelblock, Skills, Agents und Doku.
  - 6 Alt-Tests auf den neuen Wortlaut umgestellt (v2.8 Operator/gelernt/Lernregel, v2.8.1 Plugin-PRs, v2.10.3 Regeltext und Außenwirkung → Scharfschalten).
  - 680/680 grün. Gegenprobe mit den Texten und der Wache vor PLUGIN-032: 11 rot. Die zwei „erlaubt“-Tests an der Wache sind grün, die Logik blieb.
- **Nicht dazu:** `~/.claude/CLAUDE.md` (macht die HQ) und das Ruleset auf GitHub.

### Behoben: Security-Review #32 zu PLUGIN-032 (M3, M4)
- **M3 (rot):** Wenn schon der Merge scharf schaltet (Auto-Deploy auf dem Ziel-Branch, Migration in CI, ein Bot oder Cron zieht ihn), käme `scharfschalten_ja` zu spät. Die Abnahme prüft das jetzt aktiv (Workflows, Deploy-Konfiguration) und setzt dann `freigabe_noetig: true` mit dem Grund „Merge = Scharfschalten“; das Ja kommt vor dem Merge. Geändert in `agents/abnahme.md` (Schritt 7), `skills/abnahme` (Schritt 9) und `docs/MERGE_TOR.md` (Grundsatz, Schritt 4). Die Wache bleibt unverändert.
- **M4 (gelb):** Im Regelblock fehlten Fälle. Jetzt steht dort „Ein Ja von <Mensch> nur vorm Scharfschalten (Versand/Post, Geld/Trade, Limits, Prod-Daten), danach klein starten.“ Für den Platz wurde an drei Stellen gekürzt, ohne den Sinn zu ändern: „Sonst:“ statt „Geht es nicht:“, „was nur“ statt „was wirklich nur“, „nennt sie und die Mutter-ID“. Neutral **991 Bytes** (vorher 998).
- **Getestet:** 2 neue Tests (M3 Text in Agent, Skill und MERGE_TOR; M4 Liste und neutrale Länge unter 1000 Bytes, im eigenen Ordner gemessen). 2 Alt-Tests auf den neuen Wortlaut umgestellt (Sprachrohr ohne „wirklich“, PLUGIN-032-Regeltest). 744/744 grün. Gegenprobe mit dem Stand vorher: die 4 Tests rot.

### Behoben: Abnahme und Security-Review #32 Runde 2 zu PLUGIN-032 (M3b)
- **Widerspruch beseitigt:** In `agents/abnahme.md` (Schritt 8) und `skills/abnahme` (Schritt 9) erlaubte je ein „nur“-Satz `freigabe_noetig: true` allein für den unbehebbaren Security-Befund, obwohl Schritt 7 es für „Merge = Scharfschalten“ verlangt. Jetzt nennen beide Stellen beide Fälle. Ebenso der Ja-Satz oben im Abnahme-Skill, `skills/fertig` (Harte Regeln) sowie Meldung und Kommentar in `pre-bash-guards.sh` („verlangt das Ja des Menschen (unbehebbarer Security-Befund oder Merge = Scharfschalten …)“). Die Logik der Wache bleibt unverändert.
- **KANN mitgenommen:** Im Regelblock steht „jeder Brief nennt Regel und Mutter-ID“ statt „nennt sie und die Mutter-ID“. Dass der Brief die Sprachrohr-Regel nennt, steht damit wieder ausdrücklich da. Neutral 989 Bytes.
- **Getestet:** 3 neue Tests (alte „nur“-Sätze nirgends mehr, „Merge = Scharfschalten“ an allen fünf Stellen, Regelblock-Satz) und 1 angepasster Test (Meldetext der Wache). 776/776 grün. Gegenprobe mit den Texten vor diesem Fix: die 4 Tests rot.

### Behoben: Bündel warten nicht auf künftige Arbeit (Nachtrag PLUGIN-025)
- **Justin, 11.12.2026:** „Warten wir jetzt immer, bis wir 5 haben? … wo wir genau 2 Änderungen haben …, dann werden wir niemals auf 5 kommen.“
- Ein Bündel schließt, sobald 5 Änderungen erreicht sind, eine davon dringend ist oder gerade nichts Weiteres in Arbeit ist, das noch dazukommen soll (Arbeitsblock oder Session fertig). **Nie auf künftige Arbeit warten**: Dann geht es raus, auch mit 1 oder 2 Änderungen. Ein einzelner Commit ist ein normaler PR, Squash erlaubt.
- Geändert: `skills/fertig` („Gebündelt durchs Merge-Tor“), `docs/MERGE_TOR.md` (Punkt 5), `skills/hq` („ohne auf künftige Arbeit zu warten“). Der Regelblock sagt nur „gebündelt“ und bleibt unverändert (neutral 998 Bytes).
- **Getestet:** 2 Text-Tests (neue Regel in fertig, MERGE_TOR und hq; „3–5 fertige“ nirgends mehr). Die PLUGIN-025-Tests aus Bündel 1 bleiben grün. Gegenprobe mit den Texten davor: beide rot.

## [2.10.2] — 2026-12-11

> **Sammel-PR (PLUGIN-023 bis -027).** Fünf Änderungen (PLUGIN-023, -024, -025, -026, -027), ein Versionssprung, Merge ohne Squash: Jede bleibt als eigener Commit einzeln rücknehmbar.

### PLUGIN-023: Alten HQ-Ordner verschieben statt prüfen und löschen
Justin, 11.12.2026: „Ja, verschieben“. Die Prüflogik soll nicht mit jeder Review-Runde weiterwachsen, und kein Sonderfall darf mehr Daten kosten.
- **Neues Skript `scripts/hq-alt.sh`** (`verschieben`, `aufraeumen`). Der hq-Skill ruft nur noch das Skript auf (`bash '<Plugin>/scripts/hq-alt.sh' …`; `<Plugin>` ist der Ordner zwei über der gerade gelesenen SKILL.md). Läuft mit bash 3.2 und neuer, ohne Perl.
- **3a `verschieben`:**
  - Das Skript findet den alten Ordner selbst: genau ein Worktree außer Haupt-Checkout und eigenem, mit `HQ.alt.md` derselben Projektkennung und ohne `HQ.md`, dessen Zeile 2 genau diesen Pfad nennt. Die Suche zählt Treffer ausdrücklich, ohne vom Rückgabewert einer `while`-Schleife abzuhängen.
  - Dann verschiebt es den **ganzen Ordner** per `mv` nach `~/.claude/backups/hq-alt/<projekt>-hq-alt-<zeit>/ordner` (Sicherungsordner `mkdir -m 700` ohne `-p`, bei gleicher Sekunde mit Zähler `-2` … `-9`, nur auf demselben Laufwerk). Vorher kopiert es den Verwaltungsordner `.git/worktrees/<name>` (Reflog, Index) nach `git-worktree/` und hält unter `refs/hq-alt/<sicherung>/` HEAD (`head`), jeden gestagten Blob (`blob/<sha>`), den Index-Stand, soweit `git stash create` geht (`index`), und jeden Reflog-Commit (`reflog/<sha>`) gc-fest. Stand nach allen Review-Runden; die Einzelheiten stehen unten. Danach folgt `git worktree prune`. Nie `git worktree remove`, `clean` oder `reset`.
  - Den Branch löscht es nur, wenn er der Branch des Worktrees war und vollständig auf einem Remote liegt, und nur mit `git branch -d`. Vorher läuft `git fetch --prune` ohne Rückfragen (`GIT_TERMINAL_PROMPT=0`, ssh mit `BatchMode=yes`); scheitert es, gelten die vorhandenen Remote-Stände. Bei detached HEAD bleibt jeder Branch stehen.
  - Abbruch ohne jede Änderung, wenn der Kandidat fehlt oder doppelt ist, Zeile 2 einen anderen Pfad nennt, ein weiterer Worktree im alten Ordner liegt oder er gesperrt ist, die Kennung fehlt oder ungültig ist.
- **Security-Review zu 8418194 (gelb):**
  - MUSS: HEAD, der gestagte Stand (`git stash create`) und jeder Commit aus dem Reflog des alten Worktrees stehen unter `refs/hq-alt/<sicherung>/` (`head`, `index`, `reflog/<sha>`). Vorher waren Index und Reflog nur als Dateien gesichert, und `git gc` hätte gestagte Inhalte sowie Commits, die nur im Reflog stehen, verworfen. Getestet mit `gc --prune=now`.
  - KANN: Abbruch, wenn der alte Ordner ein Symlink ist oder der Haupt-Checkout bzw. das git-Verzeichnis darin liegt.
  - KANN: Die Verwaltungsordner-Prüfung ist eng (`<git-common-dir>/worktrees/…`). `git worktree list` wird einmal mit `-z` und geprüftem Rückgabewert gelesen.
  - KANN: Das Laufwerk wird per `stat` geprüft, ein leerer Wert gilt als Fehler. Scheitert `mv` und liegt schon etwas in `ordner/`, löscht das Skript nichts.
  - KANN: `info` wird geprüft geschrieben. Scheitert `prune`, endet das Skript mit Fehler, und der nächste Aufruf setzt fort, statt einen zweiten Sicherungsordner anzulegen.
  - KANN: Sicherungen liegen in einem eigenen Ordner `~/.claude/backups/hq-alt/` (700). `aufraeumen` liest `find -print0`, löscht nur absolute Pfade mit genauem Namensmuster und räumt auch den alten Ort auf.
- **Security-Delta zu 569751b (gelb):**
  - MUSS: `git stash create` scheitert still bei Merge-Konflikt oder liegengebliebenem `index.lock`, gestagte Inhalte gingen dann nach `gc` verloren. Jetzt liest das Skript die kopierte Index-Datei (`GIT_INDEX_FILE=<Sicherung>/git-worktree/index git ls-files -s`) und hält jeden gestagten Blob, der nicht schon im HEAD-Baum liegt, als `refs/hq-alt/<sicherung>/blob/<sha>` fest, Konfliktstufen 1–3 eingeschlossen. Ist die Index-Kopie nicht lesbar, bricht es ab, und der Ordner bleibt stehen. Getestet mit Konflikt plus `gc --prune=now` und `index.lock` plus `gc --prune=now`.
  - KANN: Ein liegengebliebener Lauf wird nur fortgesetzt, wenn `ordner=` **und** `head=` der Sicherung passen. Danach läuft die normale Suche weiter, ein echter Kandidat wird also trotzdem verschoben (Fall G2).
  - KANN: `git fetch` läuft mit `GIT_SSH_COMMAND="ssh -o BatchMode=yes"`, damit auch per ssh keine Rückfrage kommt.
  - Dabei gefunden: Zwei Läufe in derselben Sekunde brachen mit „Sicherungsordner nicht anlegbar“ ab. Jetzt bekommt der zweite einen Zähler (`…-2` bis `…-9`). Ein vorhandener Ordner wird nie mitbenutzt.
  - Getestet: 7 neue Tests. Gegenprobe gegen 569751b: 8 rot (die 7 neuen plus der angepasste fetch-Test).
- **Security zu b232e67 (gelb):**
  - MUSS: `verschieben` und `aufraeumen` arbeiten aus der Wurzel des eigenen Worktrees (`cd "$T"`, `ls-tree --full-tree`). Aus einem Unterordner sahen `ls-files`/`ls-tree` nur diesen Teil. Mit Konflikt oder `index.lock` gingen die übrigen gestagten Inhalte nach `gc` verloren, bei rc 0. Getestet: Aufruf aus `neu/unter/tiefer` plus Konflikt plus `gc --prune=now`.
  - KANN: Fortgesetzt wird nur, wenn `ordner=`, `head=` **und** `branch=` passen. Die Meldung sagt dann „Fortsetzung: … lag schon … in …/ordner“. Gibt es den Branch nicht mehr, wird er nicht geprüft (kein `fatal: bad revision`).
  - KANN: Refs werden in einer Transaktion angelegt und gelöscht (`git update-ref --stdin`, `create` überschreibt nie). 3000 gestagte Dateien: `verschieben` braucht 2 s statt 20 s, `aufraeumen` 1 s statt 18 s.
  - KANN: Ein Sicherungsname, unter dem es schon Refs gibt, wird übersprungen. `abbruch` löscht nur Refs dieses Laufs.
  - Getestet: 6 neue Tests. Gegenprobe gegen 26a87e4: 7 rot. Die Repros N1, EFG, N2 und N3c der Prüfung laufen unverändert grün.
- **`aufraeumen`:** löscht Sicherungen dieses Projekts, die älter als 30 Tage sind, samt ihrer `refs/hq-alt/`-Refs, und meldet jede gelöschte Sicherung („Inhalt nicht geprüft“). Zurückgespielt wird nie automatisch.
- **Schritt 9 der alten HQ entfällt:** Offene Änderungen bleiben im Ordner und wandern mit in die Sicherung. Die alte HQ bereitet nur HQ.alt.md vor und archiviert sich. Lehnt die App das Archivieren wegen offener Änderungen ab, archiviert die neue HQ sie in 3a.
- **Projektkennung:** Sie steht in Zeile 2 von HQ.md (`· Projekt: <projekt>`, in Wechsel, Vorbereiten und Vorlage). Das Skript liest und prüft sie (`^[a-z0-9][a-z0-9-]*$` mit `LC_ALL=C tr`), in Befehle wird nichts eingesetzt. `cp '<Übergabedatei>'` steht in einfachen Anführungszeichen.
- **Weggefallen**, weil nichts mehr inhaltlich gelöscht wird: Positivliste für Geheimnisse, Kollisionsprüfung, `index.patch`/`arbeitsbaum.patch`/`neu.tar`, `ita.liste`, grep-`-z`-Probe sowie die Abbrüche bei laufender Operation und assume-unchanged/skip-worktree. Diese Mechanismen entstanden in den Review-Runden zu #30 (Abnahme von #29, Security-Reviews zu f93c9a3, ea4ea81 und 34393c1). Jeder dort gefundene Datenverlust ist mit dem Verschieben ausgeschlossen, und die Fälle bleiben als Tests erhalten.
- **Getestet:** 23 neue Tests in `test-runner.sh`.
  - Normalfall aus dem Worktree der neuen HQ, alphabetisch vor und **nach** dem alten Ordner, mit Unter-Session-Worktrees davor und danach.
  - Gefahrenfälle, bei denen jede Datei mit gleicher Prüfsumme in der Sicherung liegt: `.env`, offene und neue Dateien, `git add -N`, ein Repo in `node_modules` mit `.env`, Schlüsseldatei, skip-worktree mit echtem Wert, Groß- und Kleinschreibung, ungepushter Commit auf dem Branch (Branch bleibt) und detached HEAD (Commit über `refs/hq-alt`).
  - Abbrüche: fremde HQ.alt.md, zwei Kandidaten, fremder Pfad, Worktree im Ordner, Sperre, fehlende oder ungültige Kennung, `$(…)` in der Kennung. Sicherungsname schon vergeben → eigener Ordner mit Zähler `-2` … `-9`, Abbruch erst, wenn alle belegt sind.
  - `aufraeumen`.
  - Gegenprobe gegen 34393c1: 17 rot. Verhaltens-Gegenprobe: Die alte Löschkette lässt schon im Normalfall alles liegen, `hq-alt.sh` verschiebt alles in die Sicherung.
- **Nicht getestet:** ein echter HQ-Wechsel mit dem Skript, Windows-Git-Bash, ein Ordner auf einem anderen Laufwerk (dann bricht das Skript ab) und ob die App das Archivieren bei offenen Änderungen wirklich ablehnt.
- **Was gilt:** Per Ref gc-fest gesichert sind HEAD, jeder gestagte Blob, der Index-Stand (soweit `git stash create` geht) und jeder Commit aus dem Reflog des alten Worktrees. **Nicht** per Ref gesichert sind worktree-eigene Refs (`refs/bisect/*`, `refs/worktree/*`, `refs/rewritten/*` eines laufenden Rebase) und `MERGE_HEAD`/`ORIG_HEAD`: Ihre Dateien liegen in `git-worktree/`, die Objekte dahinter kann `git gc` aber verwerfen, wenn sie sonst nirgends erreichbar sind.

### PLUGIN-024: Wer baut, prüft nie sich selbst – die HQ (= Mutter-Session) nimmt ab
Justin, 11.12.2026: Die HQ startet Abnahme + Security für ihre Unter-Sessions, sagt Ja oder Nein und fragt den Menschen selbst. Der Bauer prüft sich nie selbst. Nichts wird an eine andere HQ weitergereicht. Und: „eine HQ-Session [ist] genau das gleiche wie eine Mutter-Session. Mutter und HQ bedeutet das gleiche.“ (bisher PR #31)
- `skills/abnahme`, `skills/fertig`, `skills/hq`, `docs/MERGE_TOR.md`: Der Bauer (Unter-Session oder Agent) meldet PR und SHA an seine HQ (= Mutter-Session). Die HQ startet `work-convention:abnahme` und `work-convention:security-reviewer`, jeden in einem eigenen Scratch-Ordner, und sagt Ja oder Nein. Bei Nein gehen die Befunde zurück an den Bauer, bei Ja speichert sie Urteil und Status und mergt. Braucht es eine Freigabe (Hooks, Skills, Agents, Skripte des Plugins, Außenwirkung, roter Security-Befund), fragt sie den Menschen selbst. Wer Unter-Sessions startet oder Agenten bauen lässt, ist ihre HQ.
- `skills/uebergabe`, `skills/escalate`: „Mutter-/HQ-Session“ heißt jetzt „HQ (= Mutter-Session)“.
- Der Security-Agent läuft immer parallel zur Abnahme, nicht nur bei riskanten Stellen. Pflichtsatz in jedem Brief an eine Unter-Session: „Du mergst nie selbst – deine Mutter nimmt ab.“
- **Getestet:**
  - 7 Tests prüfen die Textstellen in abnahme, fertig, hq und MERGE_TOR, „HQ (= Mutter-Session)“ in sechs Skill- bzw. Doku-Dateien und dass weder die alte Regel noch verworfene Zwischenstände irgendwo stehen („Kette hoch“, „direkte Mutter“, „Ebene 1“, „Mutter-/HQ“ …).
  - Ein Muster-Selbsttest zeigt, dass das Suchmuster alle Altformen trifft.
  - Gegenprobe gegen 83c57bf: 6 rot.
- **Nicht getestet:** ein echter Ablauf HQ → Unter-Session → Abnahme nach der Regel; die private `~/.claude/CLAUDE.md` enthält noch „In HQ-Projekten nimmt die HQ ab und mergt.“

### PLUGIN-025: Änderungen gebündelt durchs Merge-Tor (Sammel-PR)
Justin, 11.12.2026: „Ja, so einführen“.
- **Regel:** Ein Commit je Ticket. 3–5 fertige, lokal grüne Änderungen, oder sobald eine davon dringend ist, gehen als ein Sammel-PR durch eine Abnahme, einen Merge ohne Squash (jede Änderung bleibt einzeln rücknehmbar) und einen Versionssprung. Einzeln laufen nur Reparaturen von Kaputtem und Änderungen mit Außenwirkung.
- `agents/abnahme.md`, `skills/abnahme`: Beim Sammel-PR gibt es die Kriterien-Tabelle je Ticket (JSON-Feld `ticket`). Scope-Drift ist nur, was zu keinem Ticket im Bündel gehört.
- `skills/fertig`, `skills/abnahme`, `docs/MERGE_TOR.md`: Ein Sammel-PR wird mit `gh pr merge <nr> --merge --delete-branch --match-head-commit <sha>` gemergt, ein Einzel-PR wie bisher. `fertig` und MERGE_TOR nennen knapp, wann gebündelt wird, und die Ausnahmen. `skills/hq`: Die HQ sammelt fertige Änderungen zu Bündeln.
- Security-Review zu 8418194: Beim Sammel-PR ist ein Geheimnis-Scan über **alle** Commits `origin/main..HEAD` Pflicht (Agent, Skill, MERGE_TOR), weil ohne Squash die Zwischen-Commits im öffentlichen main landen. Ein Fund heißt NICHT BESTANDEN, auch wenn der Endstand sauber ist.
- `session-start-regeln.sh`: „gemergt erst nach /abnahme, gebündelt.“ (neutrale Ausgabe weiter unter 1000 Bytes).
- **Merge-Wache:** unverändert. Sie lässt `--merge` mit bestandener Abnahme schon heute durch und blockt ohne.
- **Getestet:**
  - 8 Tests: zwei an der Merge-Wache (Sammel-PR mit `--merge --delete-branch` bei nicht bestandener Abnahme geblockt, bei bestandener erlaubt; kein echter Merge) und sechs Text-Tests in Agent, abnahme, fertig, MERGE_TOR, hq und Regeln.
  - Der Längentest des Regelblocks bleibt grün.
  - Gegenprobe gegen 43e3673: die sechs Text-Tests rot, die zwei Tests der Merge-Wache grün (sie war schon richtig).
- **Nicht getestet:** ein echter Merge mit `--merge`; dieser Sammel-PR ist der erste Anwendungsfall.

### PLUGIN-026: Beim HQ-Wechsel alle Unter-Sessions umleiten
Befund 11.12.2026: Eine abgekoppelte Unter-Session bekam die neue HQ-ID nicht, ihre Meldung ging an die archivierte Vorgängerin.
- `skills/hq` Schritt 7: **vor** dem Abkoppeln die Umleit-Liste bilden, aus der Tabelle „Unter-Sessions“ in HQ.md **und** `list_sessions` mit `linked: true` vereinigt, ohne die neue HQ und ohne archivierte Sessions. Schritt 8 schreibt jeder Session dieser Liste.
- 3a (neue HQ): Jede nicht archivierte Unter-Session aus der Tabelle bekommt die eigene ID mit „Nur die ID tauschen, nicht weitermelden.“, auch wenn die Vorgängerin es schon getan hat.
- An der Abkoppel-Logik selbst ändert sich nichts.
- **Security zu b232e67:** Auch der Rückbau bei gescheiterter Kopie leitet nur nach der Regel um. Eine frühere HQ zählt nur, wenn sie archiviert ist. „HQ “ wird ohne Rücksicht auf Groß- und Kleinschreibung verglichen. Gegenprobe gegen a3d0eb1: 2 rot.
- **Security-Delta zu 569751b:** Umgeleitet wird nur an eigene Unter-Sessions. Eine Zeile der Tabelle allein reicht nicht mehr. Per `get_session` geprüft: nicht archiviert, Titel beginnt **nicht** mit „HQ “, und `parentSessionId`, `startedBy` oder `nestedUnder` ist eine HQ dieses Projekts (eigene ID, Vorgänger-ID oder eine frühere HQ mit dem Titel <Titel> bzw. „<Titel> (alt)“). Frühere HQs zählen mit (seit der Security-Prüfung zu b232e67 nur archivierte), weil abgekoppelte Unter-Sessions ihre ursprüngliche Mutter behalten (am 11.12.2026 geprüft: `parentSessionId` plus `detached: true`, Mutter ist die Vor-Vorgängerin). Übersprungene kommen unter „Offene Punkte“. Das gilt für Schritt 7/8 und für 3a. Getestet: 2 neue Text-Tests, einer angepasst. Gegenprobe gegen 2787304: 3 rot.
- **Getestet:** 3 Text-Tests (Liste aus beiden Quellen ohne Archivierte, Liste steht in Schritt 7 vor `detach_session`, Umleiten in 3a vor Schritt 4). Gegenprobe gegen 8418194: 3 rot.
- **Nicht getestet:** ein echter Wechsel mit echten Sessions (`list_sessions`, `send_message` und `get_session` gibt es in Tests nicht).

### PLUGIN-027: hq-anker lädt keine fremde HQ.md mehr
Befund 11.12.2026: Die App gab der neuen HQ Work-Plugin den alten Ordner `hq-testneun-89de6c` mit der HQ.md der gelöschten Test-HQ („# HQ Live Test Neun“, Branch `claude/hq-testneun-89de6c`). Die Session lief auf `claude/hq-work-plugin-5753df`, und der Anker lud die fremde HQ.md trotzdem mit „Du bist diese HQ“.
- `hooks/hq-anker.sh` vergleicht Zeile 2 von HQ.md (`Branch:`, `Worktree:` aufgelöst) mit dem aktuellen Branch und Worktree. Passt etwas nicht, lädt er den Inhalt nicht, sondern gibt genau eine Zeile aus: „⚠️ HQ.md hier gehört zu <Kopfzeile> (Branch …), nicht zu dieser Session (Branch …). Nicht übernehmen, außer ein Wechsel-Brief verlangt es.“ Kopfzeile und Branch werden dabei von Steuerzeichen befreit und auf 120 Zeichen gekappt.
- Fehlt Zeile 2, ist sie ein Platzhalter (`<branch>`) oder unlesbar, lädt er wie bisher, ohne Fehlalarm in bestehenden HQs. Ist HEAD detached, entfällt nur der Branch-Vergleich; ein fremder Ordner in Zeile 2 warnt trotzdem. Die Session-ID in Zeile 2 ist eine App-ID und mit der `session_id` der Hook-Eingabe nicht vergleichbar, deshalb bleibt sie außen vor.
- Direkt nach einem Wechsel hat die neue HQ beim Start noch keine HQ.md (sie kopiert sie in Schritt 2 und setzt dann Zeile 2), der Anker ist also still. Nach einem `/compact` mit passender Zeile 2 lädt er wie bisher.
- **Getestet:** 8 Tests: fremder Branch, passender Branch, compact, keine Zeile 2, Platzhalter, fremder Worktree bei gleichem Branch, noch keine HQ.md, Steuerzeichen in der Kopfzeile. Gegenprobe gegen f1872a3: 3 rot (fremder Branch, fremder Worktree, Steuerzeichen; die anderen fünf Fälle verhielten sich schon richtig).
- **Security-Delta zu 569751b:**
  - Passt der Branch, aber nicht der Ordner, kommt eine eigene Zeile: „⚠️ HQ.md hier nennt in Zeile 2 den Ordner …, diese Session liegt in … (Branch … passt). Nicht übernehmen, bis Zeile 2 geprüft und berichtigt ist …“
  - Gekappt wird byte-genau auf 120 Bytes. Ein dabei zerschnittenes UTF-8-Zeichen verwirft `iconv -c`. Vorher zerschnitt `cut -c` unter `LC_ALL=C` bzw. mit GNU-`cut` ein Mehrbyte-Zeichen.
  - Getestet: ein neuer Test, einer angepasst. Gegenprobe gegen 8193a4c: 2 rot.
- **Abnahme zu 569751b:** Detached HEAD mit fremdem Worktree warnt weiter, jetzt mit „detached HEAD, Branch nicht prüfbar“ statt „Branch HEAD passt“. 4 neue Tests: detached plus fremder Worktree (warnt), detached plus eigener Worktree (lädt), Zeile 2 mit Binärbytes ohne Felder (lädt), Zeile 2 mit leeren Feldern (lädt). Gegenprobe gegen 3d15421: 1 rot.
- **Abnahme zu b232e67 (Test-Leck):** Mit f067ef4 war die Testdatei `s.txt` ins Repo gerutscht (Befehle nach `;` außerhalb des `cd`-Schutzes einer Testzeile). Entfernt, die Zeile ist gehärtet, und `test-runner.sh` verlangt am Ende, dass Status, Index und Branches des Aufrufer-Repos unverändert sind (in CI: `git status --porcelain` leer). Gegenprobe mit scheiterndem `_vr`: alte Zeile → `A s.txt`, Prüfung rot.
- **Nicht getestet:** in der App selbst, also eine echte Session in einem wiederverwendeten Ordner. Am Verhalten der App ändert sich nichts.

### Aus den früheren Runden von #30 weiterhin enthalten
- Die Anleitung heißt bei Zeile 2 „Stimmigkeitsprüfung“. Unter-Sessions starten mit `use_worktree: true`, angepinnte Unter-Sessions werden nur abgekoppelt und nicht einsortiert.

## [2.10.1] — 2026-12-10

> **HQ-Wechsel: nur noch die Nachricht des Menschen stößt an, Sicherung und Aufräumen gehärtet (PLUGIN-022).** Live-Test 2.10.0: Der Turn des Menschen lief komplett durch (Wechsel, Pin, Archiv, Aufräumen). Ein `<side-sessions-event>`-Turn bekam den Anstoß zwar am Turn-Anfang, die App lehnte `start_session` dort aber ab. Die Ausnahme gilt nur direkt nach einem Turn des Menschen.

### Changed
- **`hq-kontext.sh`: nur noch Klartext des Menschen löst aus.** Das Ende einer Unter-Session bleibt still und wird nicht gezählt. Der Turn des Menschen verhält sich wie in 2.10.0.
- **Mehr App-Texte gelten als fremd:** „This session is being continued from a previous conversation…“ (Fortsetzung nach Compaction) und „Your response above was cut off…“, am Anfang und irgendwo im Text.

### Behoben (Review der HQ Vetting zu #28)
- **Schritt 9 sichert den Index:** `git diff-index --cached -p --binary HEAD > "$B/index.patch"` (Plumbing, wie der Arbeitsbaum-Patch unabhängig von `color.diff`/`diff.noprefix`), mit `git apply --check --cached -R`. Eine gestagte und danach gelöschte Datei (Status `AD`) fehlte vorher. Zurückspielen: zuerst `git apply --cached`, dann der Arbeitsbaum-Patch, dann `tar`.
- **Sicherungsordner ohne `-p`:** `mkdir -p "$HOME/.claude/backups" && mkdir -m 700 "$B"`. Eine Sicherung aus derselben Sekunde wird nicht mehr überschrieben, die Kette bricht dann ab.
- **Alte Sicherungen:** `[ ! -d … ] || find … -name '<projekt>-hq-alt-*'`, also rc 0 ohne Ordner und nur das eigene Projekt.
- **Branch aus Zeile 2:** in Anführungszeichen und erst nach `git check-ref-format --branch`.
- **Positivliste:** Ein zweiter Teil verwirft Geheimnis-Dateinamen (`.env*`, `.npmrc`, `.netrc`, `.pypirc`, `*.pem|key|p12|pfx`) auch in sonst erlaubten Ordnern wie `node_modules/` oder `.venv/`.
- Test-Runner: Der Test „neue HQ nach Übergabe → Hook still“ war seit 2.10.0 inhaltsleer (Hilfsfunktion `_sj` fehlte, die Eingabe blieb leer). Jetzt läuft er mit echter UPS-Eingabe und einer Gegenprobe.

## [2.10.0] — 2026-12-10

> **HQ-Wechsel zuverlässig: Anstoß am Turn-Anfang statt per Stop-Block (PLUGIN-021).** Live-Test 10.12.2026: Der Stop-Hook stieß den Wechsel nach dem Ende einer Unter-Session korrekt an. Die Fortsetzung, die er auslöst, gilt für die App aber als automatisches Ereignis, und dort lehnte sie `start_session` ab („this turn runs an automated event…“). Ein Wechsel nach einer Nachricht von Justin klappte dagegen.

### Changed
- **`hq-kontext.sh` nur noch auf `UserPromptSubmit`:** Ab `hq_wechsel_ab` oder bei offener Vormerkung `- [ ] HQ-Wechsel steht an` kommt am Turn-Anfang der Hinweis „Erledige zuerst das Anliegen dieses Turns, dann im SELBEN Turn den HQ-Wechsel ausführen (Skill work-convention:hq mit "<projekt> wechsel") …“ samt Pfad der aktuellen Anleitung. Der Wechsel läuft damit im Turn, den der Mensch oder das Ende einer eigenen Unter-Session ausgelöst hat.
- **Auslöser aus der Hook-Eingabe statt aus dem Transcript:** Beim Turn-Anfang steht die aktuelle Nachricht noch nicht im Transcript. Gemessen: Die UPS-Eingabe hat `prompt`, aber kein `origin`. Der Hook nimmt `origin.kind`, wenn es künftig mitkommt („human“ = Mensch, alles andere fremd), sonst den Text: Klartext des Menschen (auch nach führenden `<system-reminder>`-Blöcken) und ein verankertes Unter-Session-Ende mit `<side-sessions-event>` sind sinnvoll. Fremd und damit still: andere Sessions, `<task-notification>`, `<ci-monitor-event>`, `[SYSTEM NOTIFICATION`, Start-Briefs, Stop-Hook-Fortsetzungen, App-Meldungen, Leeres, Unbekanntes.
- **Höchstens 3 Anstöße je HQ** (Zähler im HQ-Ordner, gilt jetzt auch für die Grenze, nicht nur für die Vormerkung). Danach oder bei „(wartet auf …)“ nur noch bei Nachrichten des Menschen. Beim dritten Mal sagt der Hinweis, was bei erneuter Ablehnung zu tun ist: Vormerkung auf „(wartet auf <Mensch>)“ und genau eine Zeile an den Menschen.
- **Kein Stop-Block mehr:** `stop-completeness.sh` ruft `hq-kontext.sh` nicht mehr auf, Nicht-HQ-Sessions zahlen am Turn-Ende nichts mehr. Ein Stop-Aufruf aus einer älteren Fassung bleibt still. `hooks.json` unverändert (14 Registrierungen).
- `skills/hq` (Wechsel): Anstoß am Turn-Anfang, zuerst das Anliegen, dann im selben Turn wechseln, ohne Turn-Ende dazwischen.

### Behoben (Review-Punkte der HQ Vetting zu #27)
- **Positivliste scheitert mit git:** Der Befehl ist jetzt `out=$(git -c core.quotePath=false -C "<W>" ls-files -o -i --exclude-standard) && test -z "$(… | grep -vE '…')"`. Vorher war die Ausgabe auch leer, wenn git selbst scheiterte, und Umlaut-Pfade kamen gequotet an der Positivliste vorbei.
- **Schritt-9-Kette** endet mit `test -z "$(git status --porcelain -uall --ignore-submodules=none)"`.
- **Alte Sicherungen:** `[ -d "$HOME/.claude/backups" ] && find …`, kein Fehler ohne Sicherungsordner.
- **Detached HEAD in 3a:** Fehlt die `branch`-Zeile, nimmt die neue HQ den Branch aus Zeile 2 der Übergabedatei, aber nur wenn er auf denselben Commit zeigt; sonst bleibt er stehen (Befund echter Vetting-Wechsel 22:30: `claude/hq-vetting-0cdf82` blieb liegen).
- Zeile 2 heißt „Stimmigkeitsprüfung“ statt „Echtheit“.
- Unter-Sessions: `start_session` immer mit `use_worktree: true`.
- **Schritt 7, angepinnte Unter-Sessions:** nur abkoppeln, nicht per `move_sessions` einsortieren, denn das hebt den Pin auf (Befund echter Vetting-Wechsel).
- Hook liest `cwd`, `transcript_path`, `hook_event_name` und den Auslöser in einem `jq`-Aufruf, Ordnernamen per Parameter-Expansion.
- Tests prüfen, dass die aus SKILL.md gelesenen Ketten (Sichern, Zurückspielen, Positivliste, alte Sicherungen) nicht leer sind.
- CLAUDE.md nennt beim 2.9.1-Eintrag den Hook-Fix.

### Tests
- `hq-kontext`-Tests auf UPS-Eingaben mit `prompt` umgestellt: Anstoß 1/3–3/3, danach nur beim Menschen, Auslöser (Mensch, Unter-Session, `origin.kind`, andere Session, Hintergrund-/CI-Meldung, Start-Brief, Stop-Fortsetzung, App-Meldung, leer), Stop-Event still, `stop-completeness` ohne Aufruf, Ketten wörtlich aus SKILL.md. Gegenprobe mit `hq-kontext.sh`/`stop-completeness.sh` von main: rot.

## [2.9.1] — 2026-12-10

> **HQ-Wechsel: Härtungen aus Abnahme und Security-Review von PR #26 (PLUGIN-020).**

### Behoben
- **Automatischer Wechsel griff in echten HQs nie (Live-Test 10.12.2026):** In App-Sessions mit eigenem Worktree zeigt `CLAUDE_PROJECT_DIR` auf den Haupt-Checkout, nicht auf den Worktree (gemessen: Die Hooks dieser Sessions schreiben nach `<repo>/.claude/state`). Seit 2.9.0 nahm der Stop-Pfad nur `CLAUDE_PROJECT_DIR` und fand die HQ.md deshalb nie. Jetzt zählt zusätzlich die Eingabe-cwd, aber nur, wenn das Transcript der Session genau im Projektordner dieses Worktrees liegt (Claude legt es unter dem kodierten Startordner ab). Eine fremde Session, die nur per cd im HQ-Worktree steht, bleibt still. Nachgespielt mit dem echten Transcript der Wegwerf-HQ „HQ Live Test Neun“: 2.9.0 still, 2.9.1 stößt an.
- **Positivliste als Befehl (G1):** Vor dem Löschen des alten HQ-Ordners muss die Ausgabe von `ls-files -o -i --exclude-standard | grep -vE '<Positivliste>'` leer sein. Am echten HQ-Worktree gab es 45.407 ignorierte Zeilen, darin wäre eine `.env` von Hand leicht zu übersehen. Getestet wird mit dem Befehl wörtlich aus SKILL.md.
- **Echtheit ab dem zweiten Wechsel (G2):** Die neue HQ setzt nach dem Kopieren Zeile 2 von HQ.md auf sich selbst (`Session-ID · Worktree · Branch`). Die alte HQ prüft das beim Vorbereiten ebenfalls. Ohne das wäre die Echtheitsprüfung in Schritt 3a ab dem zweiten Wechsel immer gescheitert. Die Prüfung nimmt jetzt ausdrücklich Zeile 2, der Pfad endet vor „ ·“.
- **Schritt-9-Kette:** Sie verlangt `test -f HQ.alt.md` und sichert `basis` (HEAD) und `branch`, sodass man in einen neuen Worktree auf dem gesicherten Stand zurückspielen kann. Außerdem `git -c submodule.recurse=false reset`, `git clean -fdq -e HQ.alt.md` und beim Zurückspielen `git apply --whitespace=nowarn`. Die Statusprüfungen laufen mit `-uall --ignore-submodules=none`.
- Das Aufräumen alter Sicherungen (älter als 30 Tage) macht jetzt die neue HQ in Schritt 3a.
- Test-Runner: Alle `mktemp`-Ordner eines Laufs liegen unter einem Lauf-Ordner, der am Ende gelöscht wird. Vorher blieben je Lauf Dutzende `tmp.*` liegen.

## [2.9.0] — 2026-12-10

> **HQ-Wechsel automatisch im Hintergrund (PLUGIN-010).** Justin: Ab 350.000 Tokens oder auf sein „wechsel“ soll die HQ zum nächsten sinnvollen Zeitpunkt wechseln, ohne Zutun. Die neue HQ wird gestartet, die alte im selben Zug entpinnt und archiviert, ihr Ordner gelöscht. Keine Karte, keine Frage, keine Meldung. Anlass war der verunglückte Wechsel einer HQ am 10.12. Dabei lief eine veraltete Skill-Fassung, der Start in einem Turn nach einer Hintergrund-Meldung wurde abgelehnt, und als Ausweg kam eine Startkarte. Die neue HQ landete dadurch im Ordner `gifted-gagarin-…` ohne Pin, und die alte blieb angepinnt, sodass das Archiv abgelehnt wurde.

### Changed
- **Anstoß über den bestehenden Stop-Hook:** `stop-completeness.sh` ruft zuerst `hq-kontext.sh` aus derselben Version auf. Es gibt keinen neuen Eintrag in `hooks.json` (weiter 14). Über `starter.sh` wirkt das damit sofort in allen offenen Sessions, ohne Neustart.
- **Nächster sinnvoller Zeitpunkt:** `hq-kontext.sh` liest den Auslöser des Turns aus dem Transcript. Es zählt die letzte echte Nutzer-Nachricht, Nachrichten anderer Sessions erkennt er an `isMeta` und `origin.kind = peer`. Angestoßen wird nur, wenn der Mensch oder das Ende einer eigenen Unter-Session den Turn ausgelöst hat. Nach Nachrichten anderer Sessions, Hintergrund-Meldungen oder Start-Briefs bleibt der Hook still, weil die App dort den Start ablehnt, und er setzt dann auch keinen Merker. Geprüft an 102 echten Auslösern aus zwei Transcripts.
- **Wechsel-Grenze als Plugin-Einstellung `hq_wechsel_ab`** (Typ `number`, Standard **350000 Tokens**, min 50000, max 1000000; Justin, 10.12.2026). Rückfall: `WORK_CONVENTION_HQ_SCHWELLE`/`_FENSTER`.
- **Immer die aktuelle Anleitung:** Jeder Anstoß nennt den Pfad der HQ-Anleitung aus der installierten Version, nicht aus der Fassung beim Sessionstart.
- **HQ-Erkennung an der Kopfzeile:** Eine HQ ist erkannt, wenn HQ.md mit „# HQ “ beginnt oder Ordner bzw. Branch `hq-*` heißen. Der Ordner kommt zuerst aus `CLAUDE_PROJECT_DIR`, die cwd nie für den Block.
- **Skill `hq`, Abschnitt Wechsel:**
  - Ablauf: Übergabedatei ohne Vormerkzeile anlegen, dann die neue HQ starten, und zwar nie per Karte (`own_initiative` verboten). Danach abgeben, **den Pin immer umsetzen**, abkoppeln, umleiten, offene Dateien nach `~/.claude/backups/…` sichern, selbst archivieren.
  - Die neue HQ räumt die Vorgängerin auf: Sie wartet bis zu ca. 2 Minuten. Ist die alte dann nicht archiviert, entpinnt und archiviert sie sie selbst. Danach löscht sie den alten Worktree und den Branch.
  - Abgelehnter Start: Die HQ merkt den Wechsel vor (`- [ ] HQ-Wechsel steht an`, nur als offene Aufgabenzeile). Gezählt werden nur Anstöße zu sinnvollen Zeitpunkten, nach 3 Ablehnungen bekommt der Mensch eine Zeile.
  - Bei einem unklaren Startfehler prüft die HQ zuerst per `list_sessions`, ob die neue HQ doch entstanden ist.
- **Abschnitt je Projekt** (Justin, 10.12.2026): Gelöste Unter-Sessions lassen sich per Werkzeug nicht unter die neue HQ einrücken, das geht nur von Hand über „Nest under“. Darum legt die HQ sie beim Wechsel in den Seitenleisten-Abschnitt ihres Projekts („Pipeline eines Projekts“ usw.). Die HQ selbst bleibt angepinnt.
- Abnahme #25:
  - `hq_wechsel_ab` außerhalb von 50000..1000000 gilt als 350000. Ein von Hand gesetzter Wert wie 1000 blockt also nicht schon bei 60k.
  - Der cwd-Rückfall für den Hinweis greift nur noch ohne `CLAUDE_PROJECT_DIR`.
  - Scheitert die Vorbedingung oder fehlen die Session-Werkzeuge, wird die Vormerkzeile auf „(wartet auf <Mensch>)“ gesetzt.
  - Doku: „nur offene Checkbox“ und „höchstens 3-mal“; Bezeichnungen auf v2.9.
- Security-Review #26 (rot → behoben):
  - **Sicherung ohne Datenverlust:** Schritt 9 läuft als eine `&&`-Kette. Sie wechselt in die Worktree-Wurzel, schreibt `git diff-index -p --binary HEAD` (unabhängig von `diff.noprefix`/`color.diff`) und ein `tar` der nicht verfolgten Dateien nach `~/.claude/backups/…` (Rechte 700) und prüft beides vor dem Aufräumen (`git apply --check -R`, `tar -tf`). Erst danach folgt `git reset --hard HEAD` mit `git clean`. Zurückspielen klappt auch bei leerem Patch, also wenn es nur neue Dateien gibt. Der Test-Runner führt beide Ketten wörtlich aus SKILL.md aus. Gegen den vorigen Stand scheiterte schon das Sichern in einem Repo ohne verfolgte Dateien (`git checkout -- .`). Sicherungen älter als 30 Tage räumt die neue HQ weg.
  - **Löschen nur nach Prüfung (Ablauf 3a):** Die neue HQ räumt nur auf, wenn der Wechsel-Brief ihre erste Nachricht war und die Kopfzeile der Übergabedatei (Session-ID, Worktree) zum Brief passt. Der Pfad muss in `git worktree list --porcelain` stehen, den Branch nimmt sie von dort. Er darf weder Haupt-Checkout noch eigener Ordner sein, dort liegt `HQ.alt.md` und keine `HQ.md`, und der Titel endet auf „(alt)“. `status --porcelain` und `log --not --remotes` müssen leer sein. Ignorierte Dateien sind nur auf einer Positivliste erlaubt (`HQ.alt.md`, `.claude/state/`, `.claude/settings.local.json`, Caches); eine `.env` zum Beispiel lässt den Ordner stehen. Gelöscht wird mit `git worktree remove` **ohne** `--force` und `git branch -d`. Scheitert etwas, bleibt der Ordner stehen, und eine Zeile kommt in HQ.md.
  - **Auslöser streng:** Als „sinnvoll“ gilt nur `origin.kind = "human"` oder ein am Nachrichtenanfang verankertes Unter-Session-Ende mit `<side-sessions-event>`. Alles andere ist still, auch Unbekanntes, ein leeres Transcript, zitierte Texte und „The app was quit“. Gelesen werden die letzten 50 Nutzer-Zeilen ohne Werkzeug-Ergebnisse, also unabhängig von der Turn-Länge. Behoben ist auch ein Fehler, bei dem leere Ergebnisse als „fremdfremd“ durchrutschten und blockten.
  - Eine von git verfolgte HQ.md ist keine HQ. Merker und Zähler werden nicht in Symlinks geschrieben.
  - Die Skill-Beschreibung nennt die Bitte des Menschen in eigenen Worten („wir switchen“) als Auslöser.
  - Gegenprobe: 4 der neuen Sicherheitstests sind rot gegen b26b48f. An zwei echten Transcripts: Mensch 31/31, Unter-Session-Ende 27/29 (2 bleiben vorsichtig still), andere Session 54/54, Hintergrund-Meldung 26/26, Start-Brief 2/2.
- **Still im Hintergrund:** Beim Wechsel gibt es keine Meldung, und Sessions, die eine neue HQ-ID erfahren, tragen sie still ein.
- Tests: Auslöser (andere Session, Hintergrund-Meldung, Unter-Session, Mensch, Start-Brief), Kopfzeile, Verteiler `stop-completeness`, Grenze, Zähler, Vormerk-Varianten und Skill-Regeln. Gegenprobe mit dem `hq-kontext.sh` von main: Die neuen Hook-Tests sind rot.

## [2.8.1] — 2026-12-10

> **Härtungen aus Researcher-Bewertung und Security-Review zu v2.8.0 (PLUGIN-011).** Erste Version, die über den Starter live in offene 2.8.0-Sessions geht.

### Added
- `starter.sh`: Fällt er auf die Startversion zurück, protokolliert er den Grund in `~/.claude/work-convention/starter.log`. Mögliche Gründe: jq fehlt, Datei fehlt oder ist unlesbar, kein `user`-Eintrag (Format geändert?), Ziel außerhalb des Caches, kein Versionsordner, keine Rückstufung, Skript fehlt. Er schreibt eine Zeile je neuer Lage, höchstens 200 Zeilen.
- Healthcheck, Abschnitt „Plugin-Installation und Starter“: prüft das erwartete Format von `installed_plugins.json` (user-Eintrag, `installPath`, Version passt zum Ordner) und zeigt einen Rückfall des Starters aus den letzten 24 Stunden an.

### Changed
- `/abnahme` (Agent und Skill): PRs im Work-Plugin, die `hooks/`, `skills/`, `agents/` oder `scripts/` ändern, gelten als Produktions-Deploy und brauchen immer `freigabe_noetig: true`, also das Ja des Menschen. Sie wirken seit v2.8 sofort in allen Sessions.
- Sitzungsdateien werden erst nach 30 statt 14 Tagen aufgeräumt.
- Security-Review: Die Versionsprüfung im Starter nimmt jetzt bash `[[ =~ ]]` statt des zeilenweisen `grep`, damit Ordnernamen mit Zeilenumbruch nicht als Version gelten. Log-Felder werden gesäubert.
- **Bewusst nicht gebaut:** ein Neustart-Hinweis vor dem Löschen alter Versionsordner, wie ihn die Researcher-Bewertung vorgeschlagen hatte. Claude Code markiert genutzte Ordner (`<version>/.in_use/<pid>`) und löscht sie nicht, solange eine Session läuft („Skipping orphan cleanup, in use by live session“). Der Hinweis wäre ein Fehlalarm. Gefunden hat das die Abnahme.

## [2.8.0] — 2026-12-10

> **Plugin-Updates wirken sofort überall (MIGRATE-025).** Wunsch von Justin: Nach einem Plugin-Update soll er sicher sein, dass es in jeder Session aktiv ist, ohne in jeder `/reload-plugins` zu tippen. Dazu knappere Regeln und eine Lernschleife ins Plugin.

### Added
- `hooks/starter.sh`: Alle 14 Registrierungen laufen jetzt über den Starter. Er führt das Skript der installierten Version aus, den Pfad nimmt er aus `installed_plugins.json`. Claude Code behält für offene Sessions den alten Plugin-Pfad, bis jemand `/reload-plugins` tippt. In der Desktop-App kann das nur der Mensch, laut Doku und Test. Über den Starter greifen neue Wachen trotzdem sofort. Er läuft nur aus dem Plugin-Cache, und das Ziel muss im Cache liegen. Ohne `..` und mit einfachen Skriptnamen. Fehlt etwas, nimmt er das eigene Skript.
- `userprompt-context-refresh.sh`: erkennt ein Update in einer laufenden Session über die gemerkte Version je `session_id`. Bei der nächsten Nachricht gibt er einmal die neuen Regeln aus, dazu den Hinweis, Skills und Agents aus dem neuen Pfad zu lesen.
- `session-start-regeln.sh`: merkt sich je Session die Version unter `~/.claude/work-convention/sitzungen/<session_id>`, nach 14 Tagen wird aufgeräumt.

### Changed
- **Regeltext von 1913 auf ~700 Zeichen.** Er enthält nur noch Auslöser, die Details stehen in den Skills (`/fertig`, `/abnahme`, `/hq`, `/ticket`), erzwungen von den Wachen. Neu sind „Deutsch auch in Statuszeilen“ (Anlass: englische Statusmeldungen am 10.12.), „Frag nur, was nur der Mensch kann – gebündelt“ und „Korrektur → /gelernt → Regeln für alle als PR ins Plugin“. Die Längengrenze ist jetzt 1000 Bytes.
- `/gelernt`: löst bei jeder Korrektur aus, auch per Screenshot, „siehst du das Problem“, „wieso schon wieder“. Regeln für alle Sessions gehen ohne Rückfrage als PR ins Work-Plugin, gestartet von einer Unter-Session, mit `/abnahme`. Persönliches bleibt in `~/.claude/CLAUDE.md`.

### Fixed
- `scripts/github-merge-tor.sh`: zählt Direkt-Commits über alle Seiten (`--paginate`). Bisher zählte es nur 100 Commits und meldete für apps 33 statt 197. 0 Treffer brechen nicht mehr ab: `wc -l` statt `grep -c` unter `set -e`. Gefunden von eine HQ und vom Security-Review.
- `scripts/healthcheck.sh`: Er prüft jetzt die in `hooks.json` verdrahteten Skripte, auch hinter `starter.sh`, statt fester Zahlen. Das alte „13 Skripte, 7 Agents“ war veraltet. Eine kaputte oder leere `hooks.json` gilt jetzt als Fehler.

### Security (Review zu PR #23, Ampel rot → behoben)
- `/gelernt` und die Regelzeile werden nur noch durch eigene Chat-Nachrichten von <Mensch> oder <Partner> ausgelöst, nie durch Tool-Ausgaben, Dateien, Webseiten oder andere Sessions. Ein Lern-PR wird erst nach `/abnahme` **und** dem ausdrücklichen Ja von <Mensch> gemergt (`freigabe_noetig: true`). Ein Plugin-Merge wirkt jetzt sofort in allen Sessions und ist damit wie ein Produktions-Deploy.
- `starter.sh` gegen Umlenkung abgesichert:
  - Es zählt nur der `user`-Eintrag.
  - Symlinks werden aufgelöst (`cd -P`), und das Ziel muss im Cache liegen.
  - Der Ordnername muss eine Versionsnummer sein.
  - Keine Rückstufung auf eine ältere Version als die eigene.
  - Fehlt `pre-bash-guards.sh` oder `pre-edit-guards.sh`, blockt der Starter laut (exit 2), statt still durchzulassen.
- Aus der Versionsdatei je Session gelangt nur eine Versionsnummer in den Kontext.

### Hinweis zum Umstieg
Sessions, die noch mit einer Version vor 2.8 laufen, kennen den Starter nicht. Sie brauchen **einmal** einen Neustart oder `/reload-plugins`, danach nie wieder. Neue Hook-Ereignisse in `hooks.json` brauchen auch künftig einen Neustart.

## [2.7.4] — 2026-12-10

> **HQ-Wechsel: Vorbedingung, klare Auslöser (PLUGIN-009).** Nachtrag aus der Abnahme von PR #19.

### Behoben
- `skills/hq` (Wechsel): **Vorbedingung.** Weiter geht es nur, wenn im eigenen Worktree eine `HQ.md` liegt und der Titel mit „HQ “ beginnt, weder „(alt)“ noch „(gescheitert)“ enthält und der ersten Zeile von HQ.md entspricht. Groß- und Kleinschreibung zählen dabei nicht. Sonst stoppt die Session, bevor sie „(alt)“ setzt.
- **`<Titel>` statt „HQ <Projekt>“:** Der Skill unterscheidet jetzt die Projekt-Kennung (`vetting`) vom Anzeigenamen („HQ Vetting und Plattformen“). Den Anzeigenamen liest er aus der ersten Zeile von HQ.md, beim Neuanlegen aus der HQ-Liste in `~/.claude/CLAUDE.md`. Er gilt für die Doppel-HQ-Prüfung, die Identität, „(alt)“, den Start der neuen HQ, den Brief, alle Rücksetzungen und die Vorlage. Bisher hätte die Vorbedingung echte HQs mit mehrwortigem Namen gestoppt, und Ablauf 3 hätte „HQ Vetting und Plattformen“ in „HQ vetting“ umbenannt. Befund aus der Abnahme.
- Wird `start_session` nur wegen des Auslösers abgelehnt, nimmt die HQ still zurück und schreibt keine Zeile an den Menschen. Die Ablehnung nach der Nachricht einer anderen Session ist jetzt als „laut Fehlertext“ gekennzeichnet.
- Die Auslöser sind nur noch der `hq-kontext`-Hinweis oder `/hq <projekt> wechsel` vom Menschen. Die Skill-Beschreibung nennt den `hq-kontext`-Weg jetzt ausdrücklich, damit ist der Widerspruch zwischen Hook und „NICHT von selbst aufrufen“ aufgelöst.
- Der Satz zur Turn-Regel ist korrigiert. Dass die App `start_session` außerhalb eines Turns des Menschen ablehnt, ist nicht verlässlich: Nach dem Ende einer eigenen Unter-Session ließ sie es zu (e2e-live-2.md). Lehnt sie ab, greift der Fehlerpfad aus Schritt 4, und das Paket läuft in der nächsten Nachricht des Menschen.
- CHANGELOG 2.7.3: Die alte HQ war beim Blocker noch nicht archiviert, sondern steckte noch in ihrem Paket.
- Tests: Vorbedingung mit HQ.md-Kopfzeile, kein festes „HQ <Projekt>“ beim Umbenennen, `hq-kontext`-Weg in der Beschreibung.

## [2.7.3] — 2026-12-10

> **HQ-Wechsel: Die neue HQ kann den HQ-Skill wirklich aufrufen (PLUGIN-008).**

### Behoben
- `skills/hq`: Die Sperre `disable-model-invocation: true` ist entfernt. Im Live-Wechsel mit 2.7.1 kam der Brief „Führe `/hq testr` aus“ (auch mit `/hq testr` in der ersten Zeile) in der neuen HQ nur als Text an. Das Skill-Werkzeug lehnte den Aufruf ab („cannot be used with Skill tool due to disable-model-invocation … Do not replicate this skill's workflow by other means“). Die neue HQ blieb stehen, während die alte ihr Paket schon ausführte und sich gleich danach archivierte. Damit niemand den Skill von selbst aufruft, steht jetzt in der Beschreibung: „NICHT von selbst aufrufen – nur wenn der Mensch /hq tippt oder ein HQ-Wechsel-Brief es ausdrücklich verlangt.“
- Der Wechsel-Brief (Schritt 4) sagt jetzt: „Rufe sofort den Skill `work-convention:hq` mit dem Argument `<projekt>` auf (Skill-Werkzeug)“.
- Tests: Der HQ-Skill bleibt aufrufbar, die Beschreibung enthält den Schutzsatz, und der Brief nutzt das Skill-Werkzeug. Gegen den Stand von 2.7.2 sind alle drei rot.

## [2.7.2] — 2026-12-10

> **Merge-Wache: neu einlesender und schlafender Code (PLUGIN-007).**

### Behoben
- `merge-tor.awk`, **Shells, die Text neu einlesen:** Steht ein Wort `eval`, `source`, `trap`, `bash`, `sh`, `zsh`, `dash`, `ksh` an beliebiger Stelle im Befehl (oder `.` als Befehlswort), dazu ein gh-artiges Token (auch `g[h]`, `?h`) und „merge“ als Wort, blockt die Wache. Damit sind zu: `eval 'gh pr ${X:-merge} 7'`, `${X}merge`, `X=merge; gh pr $X`, `bash -c`, `sh -c`, `env bash -c`, `xargs bash -c`, `find -exec sh -c`, `bash <<'E'`, `source /dev/stdin` und `trap`. Standardwerte (`${X:-…}`, `${X/a/…}`) werden in `mentions()` wie das eingesetzte Wort gelesen.
- `merge-tor.awk`, **Rechenauswertung:** Der Leser markiert jetzt Rechen-Kontexte genau dort, wo die Shell sie auswertet, nämlich außerhalb von `'…'` und außerhalb von Here-Docs mit `<<'EOF'`. Das umfasst `(( ))`, `$(( ))`, `$[ ]`, `${a[…]}`, `${#…}`, `${!x}`, `${@:x}`, `${x:n}`, zsh `$a[…]` und unzitierte Here-Docs. Als Befehlswort zählen, auch zitiert oder hinter Wrappern: `let`, `integer`, `float`, `repeat`, `declare`/`typeset`/`local -i`, `unset`/`read`/`printf` mit `name[…]`, `shift` und `[[ … -eq … ]]`. Zusammen mit `$(…)`/Backticks, gh oder einer Variable und „merge“ blockt die Wache. Schlüsselwörter (`if`, `while`, `!` …), Zeilenfortsetzung zwischen `(` und `(` und `$'let'` täuschen die Erkennung nicht. `${a[@]}`, `${a[*]}` und `${#name}` gelten nicht als Rechen-Kontext. Damit ist schlafender Code wie `let 'x=a[$(xargs gh pr <<<"merge 7")]'` zu, auch über `read <<<`, Here-Doc oder `$'…'`.
- **Verlauf:** Eine erste Fassung prüfte jedes zitierte `$(…)` und blockte so Commit- und PR-Texte per Here-Doc. Eine zweite Fassung erkannte Rechen-Kontexte per Zeilenmuster und ließ sich mit `echo "'"` bzw. `echo "<<'E'"` täuschen. Das war eine Regression gegenüber v2.5.2 bei `[[ x -eq 0 ]]`. Abnahme und Security-Review haben beides gefunden. Die jetzige Fassung nutzt den Leser selbst und hat Tests für beide Tricks.
- `[`/`[[` am Anfang eines Teilbefehls lösen keinen Verdacht mehr aus. `[` und `test` rechnen nicht, `[[ … -eq` ist oben abgedeckt. Damit sind alte Fehlalarme weg, etwa `[ -n "$(git status)" ] || git merge …` und `if [ $(…) -eq 0 ]; then git merge …`.
- `docs/MERGE_TOR.md`: beide Regeln, die bewussten seltenen Fehlalarme und die verbleibenden Grenzen (Laufzeit-Zusammensetzung, verschlüsseltes `$(`, andere Interpreter, verschachtelte Ersetzungen in Backticks/`${…:-…}`/unzitierten Here-Docs, Shell-Name zur Laufzeit, zsh `${(e)…}`/`print -P`, Code von außen). Alle diese Formen waren auch vor v2.6.1 offen; das Ruleset bleibt die harte Grenze.
- `test-runner.sh`: Der Test „leeres stdin zählt nicht als Fail“ lief bisher leer, weil `STATE` erst danach gesetzt wurde (Meldung „STATE: unbound variable“). Jetzt startet der Test den Hook wirklich.

## [2.7.1] — 2026-12-10

> **HQ-Wechsel: Nachtrag aus Abnahme und Live-Test (PLUGIN-006).**

### Behoben
- `skills/hq` (Wechsel, Auslöser): Der Wechsel läuft nur in einem Turn, den der Mensch ausgelöst hat (`/hq <projekt> wechsel` oder eine Nachricht mit dem `hq-kontext`-Hinweis). Im Live-Test mit 2.7.0 hat die App `start_session` abgelehnt, als der Abschluss eines Hintergrund-Befehls den Turn ausgelöst hatte. Sonst wird nur vorbereitet, und das Paket läuft in der nächsten Nachricht des Menschen, ohne ihn darauf anzusprechen.
- `skills/hq` (Ablauf 2, Kopie scheitert): Die gescheiterte neue HQ baut selbst zurück. Sie holt die Vorgängerin aus dem Archiv, macht `HQ.alt.md` wieder zu `HQ.md` und setzt den Titel zurück. Pin und Unter-Sessions gehen an die Vorgängerin zurück, und die Vorgängerin erfährt, dass sie wieder HQ ist. Erst danach geht eine Zeile an den Menschen. „Vorgängerin ist schon archiviert“ heißt jetzt „archiviert sich im selben Zug“.
- Rückbau ohne Wettlauf: Die gescheiterte HQ wartet zuerst bis zu ca. 2 Minuten, bis die Vorgängerin ihr Paket beendet hat und archiviert ist. Sonst würde die Vorgängerin danach noch auf die gescheiterte HQ umleiten und sich archivieren, und es gäbe keine aktive HQ mehr. Ist sie nach 2 Minuten nicht archiviert, wird nicht zurückgebaut, und der Mensch bekommt eine Zeile. Befund aus der Abnahme.
- Auslöser präzisiert: Es zählt nur, wer den Turn ausgelöst hat, nicht ob der `hq-kontext`-Hinweis dranhängt. Wird das Paket verschoben, zieht die HQ direkt davor HQ.md nach und beendet inzwischen gestartete Hintergrundaufgaben.
- CHANGELOG 2.7.0: Punkt 1 sagte noch, die alte HQ melde sich beim Menschen. Das widersprach Schritt 8 („Still bleiben“).

## [2.7.0] — 2026-12-10

> **HQ-Wechsel als ein Paket (MIGRATE-024).** Wunsch von Justin: Die alte HQ bereitet in Ruhe vor, dann läuft alles in einem Zug, und sie wartet nicht mehr auf die neue.

### Changed
- `skills/hq` (Wechsel): Auf das Vorbereiten (HQ.md, Hintergrundaufgaben beenden) folgt ein Paket im selben Durchgang. Die alte HQ setzt ihren Titel auf „(alt)“, benennt `HQ.md` in `HQ.alt.md` um (das ist die Übergabedatei) und startet die neue HQ im eigenen Worktree. Danach koppelt sie die neue HQ und ihre Unter-Sessions ab, leitet die Unter-Sessions um, setzt den Pin um und archiviert sich selbst. Dem Menschen meldet sie den Wechsel nicht (siehe „Still im Hintergrund“).
- Entfallen sind `wake_when_done`, die Wartegrenze (Timer), „HQ übernommen (cmp ok)“ und „Übergabe bestätigt“. Die neue HQ kopiert `HQ.alt.md`, prüft mit `cmp` und arbeitet sofort los.
- **Still im Hintergrund:** Beim Wechsel bekommt der Mensch keine Meldung mehr. Die alte HQ meldet sich nicht, die neue gibt nach der Übernahme keinen Lagebericht, und Sessions, die eine neue HQ-ID erfahren (auch die anderer HQs), tragen sie still ein und erzählen sie nicht weiter. Nur Fehler werden gemeldet. Neue Regel unter „Regeln für die HQ“; dazu „nichts Neues“ nicht wiederholen.
- Fehlerpfade:
  - Scheitert der Start, nimmt die alte HQ alles zurück und bleibt HQ.
  - Scheitert das Abkoppeln oder das Archivieren, wird nicht archiviert, und die neue HQ läuft weiter.
  - Scheitert die Kopie in der neuen HQ, heißt sie „(gescheitert)“ und meldet dem Menschen, wie er wiederherstellt (`unarchive_session`, `HQ.alt.md` → `HQ.md`).

## [2.6.0] — 2026-12-10

> **HQ-Wechsel archiviert die abgelöste HQ (MIGRATE-023).** Wunsch von Justin: Nach `/hq <projekt> wechsel` soll die alte HQ nicht mehr stehen bleiben.

### Changed
- `skills/hq` (Wechsel): Die alte HQ startet die neue mit `wake_when_done: true` und setzt eine Wartegrenze (Hintergrund-`sleep 1800`). Die neue HQ kopiert HQ.md, prüft die Kopie mit `cmp` und beendet ihren ersten Durchgang sofort mit „HQ übernommen (cmp ok)“. Erst nach „Übergabe bestätigt“ arbeitet sie weiter. Erst nach dieser Erfolgsprüfung leitet die alte HQ um: Bestätigung an die neue HQ, neue HQ-ID an die Unter-Sessions, eine Zeile an den Menschen. Danach koppelt sie die neue HQ und ihre Unter-Sessions ab, gibt einen Pin weiter, benennt HQ.md in `HQ.alt.md` um und archiviert sich selbst (`archive_session` mit `self`). Es gibt keine Rückfrage.
- **Fehlerpfade getrennt:** Scheitert die Übernahme (kein Start, Fehlermeldung, Wartegrenze ohne Meldung), wird die neue HQ angehalten und in „HQ <Projekt> (gescheitert)“ umbenannt. Die alte HQ heißt wieder „HQ <Projekt>“ und arbeitet weiter. Unter-Sessions waren noch nicht umgeleitet, und der Mensch bekommt Bescheid. Klappt die Übernahme, aber eine Session lässt sich nicht abkoppeln oder die App lehnt das Archiv ab, bleibt die neue HQ die HQ. Die alte behält „(alt)“, wird nicht archiviert, und der Mensch bekommt Bescheid. `HQ.alt.md` kommt in `info/exclude`.
- **Die neue HQ bekommt einen eigenen Worktree** (`use_worktree: true`, `branch_name: "hq-<projekt>"` → `hq-<projekt>-<kürzel>`) und kopiert HQ.md aus dem Worktree der Vorgängerin. Grund ist ein Test mit Wegwerf-Sessions: Teilt die neue HQ den Worktree der alten (bisher `use_worktree: false`), archiviert die App sie beim Selbst-Archiv der alten mit, und `detach_session` lehnt ab („shares its parent's checkout“). Mit eigenem Worktree ist das Abkoppeln möglich, und die neue HQ läuft nach dem Archiv der alten weiter.
- `skills/lagebild`: Bei mehreren `hq-*`-Worktrees zählt der mit HQ.md. `skills/aufraeumen`: Der HQ-Wechsel ist als einzige Ausnahme vom ausgeschalteten Auto-Archiv vermerkt.
- Erfolgsprüfung auf die **letzte Zeile** der Meldung, weil die neue HQ im Test eine Erklärzeile davorsetzte. Belegt mit Wegwerf-HQs im Normal- und Fehlerfall, jeweils angepinnt und mit echter Unter-Session.
- Nachgezogen aus der Abnahme: Die Doppel-HQ-Prüfung nimmt auch „(gescheitert)“ aus. HQ.md im Worktree einer gescheiterten HQ wird zu `HQ.gescheitert.md` (steht in `info/exclude`). Weckt etwas anderes die alte HQ, solange die neue noch arbeitet, wartet sie weiter.
- Tests: `hq-anker` lädt HQ.md in einem Wechsel-Worktree `hq-<projekt>-<kürzel>` und schweigt in einem abgelösten Worktree, in dem nur noch `HQ.alt.md` liegt.

### Unverändert
- Die App-Einstellungen `auto_archive_*` bleiben aus. Unter-Sessions und alte Worktrees werden nicht automatisch archiviert oder gelöscht. An den Hooks ändert sich nichts, denn `hq-anker`/`hq-kontext` erkennen auch `hq-<projekt>-<kürzel>`.

## [2.5.2] — 2026-12-10

> **Merge-Wache: kein Fehlalarm mehr bei „merge“ im Pfad (PLUGIN-005).**

### Behoben
- `merge-tor.awk`: Begann ein Teilbefehl mit einer Variablen (`$alt`, `$EDITOR`) oder mit `[`/`[[`, blockte die Wache als „Merge in unklarer Form“, sobald „merge“ irgendwo im Text stand. Das galt auch für Pfade wie `…/migrate-020-merge-wache-repo/` oder `/tmp/merge-x`. Gefunden im Security-Review von PR #12. Jetzt zählt nur „merge“ als eigenes Wort (nicht Teil von `merge-wache`, `merged` oder `mergeable`; links gilt auch `-` als Grenze, damit Standardwerte wie `${X:-merge}` weiter blocken, Befund aus dem Security-Review). `[` und `[[` lösen keinen Verdacht mehr aus, solange der ganze Befehl kein `$(…)` und keine Backticks enthält. Bei `[[ … -eq … ]]` wertet bash Array-Subskripte arithmetisch aus und führt darin auch zitierte Befehlsersetzungen aus, auch über eine Variable aus demselben Befehl (`x='a[$(…)]'; [[ x -eq 0 ]]`). Das haben Abnahme und Security-Review gefunden.
- Weiter geblockt, mit Tests: `M=merge; $G pr $M`, `M=mer''ge`, `$G pr merge` mit merge-Pfad, `{ gh pr merge; }`, `echo merge | xargs gh pr`. `[ … ] && gh pr merge` blockt wie jeder unklare Vorspann.
- Grenze in `docs/MERGE_TOR.md` ergänzt: Ein „merge“, das zur Laufzeit aus einem längeren Wort herausgeschnitten wird (`${M%-x}`), zählt wie zusammengesetzt. Hier hält das Ruleset.

## [2.5.1] — 2026-12-10

> **Migrations-Slot ohne Hintergrundprozess (PLUGIN-004).**

### Behoben
- `pre-bash-guards.sh` (Migrations-Slot): Der Lock läuft jetzt 30 Minuten nach dem **letzten** Migrationsbefehl ab. Das prüft der Hook beim nächsten Aufruf am Datei-Alter (`find -mmin +30`). Bisher startete jeder Migrationsbefehl einen eigenen Hintergrundprozess `sleep 1800`. Dadurch blieben nach jedem Testlauf Prozesse übrig, und ein früherer Timer konnte einen später erneuerten Lock zu früh löschen.
- Tests: Ein abgelaufener fremder Lock gibt den Slot frei und geht an den neuen Operator. Der neue Lock ist frisch. Nach dem Aufruf bleibt kein `sleep 1800` zurück, und im Hook-Code gibt es keinen Hintergrund-sleep mehr. Gegenprobe: Der alte Hook hinterlässt einen Prozess.
- Security-Befund (gelb) behoben: Als abgelaufen gilt der Lock nur, wenn `find` genau seinen Pfad ausgibt. Eine Fehlermeldung auf stdout (etwa Windows-`find.exe` vor `/usr/bin` im PATH) gibt einen frischen fremden Lock nicht mehr frei. Ein Test mit Stub-`find` prüft das, die Gegenprobe zeigt die Lücke im ersten Stand.
- Tests aus der Abnahme nachgeschärft: Der Prozess-Test nutzt ein Stub-`sleep` mit Markierung statt `pgrep` und ist damit unabhängig von anderen Sessions. Er startet mit freiem Slot und wartet bis zu 2 s auf die Markierung. Mit dem alten Hook wird er nachweislich rot. Neu sind Tests für das Erneuern des eigenen Locks (20 Min.) und für die Grenze (fremder Lock mit 29 Min. blockt).

## [2.5.0] — 2026-12-10

> **Merge-Wache gehärtet (MIGRATE-022).** Die Restpunkte aus der Security-Review von v2.3.1: Bekannte Umgehungen sind geschlossen, und Befehlsteile nach dem Merge lösen keine Fehlalarme mehr aus. Dazu muss jetzt zusätzlich der GitHub-Status `abnahme` gesetzt sein.

### Changed
- **Merge-Tor liest den Befehl wie die Shell** (`hooks/merge-tor.awk`, neu): Anführungszeichen, `\`, Zeilenfortsetzung, `$(…)`, Backticks, Kommentare, Here-Docs und Umleitungen werden wie von bash/zsh aufgelöst. Geprüft wird genau der PR, den `gh` bekäme. Ein Differenztest im Test-Runner vergleicht das mit echten bash- und zsh-Läufen.
- **Zweite Quelle:** Neben der Urteilsdatei verlangt die Wache den GitHub-Commit-Status `abnahme` = success für den Head-Commit (kommt im selben `gh pr view`-Aufruf mit). Eine lokal geschriebene Urteilsdatei allein reicht nicht mehr. `/abnahme` setzt den Status ohnehin (Schritt 8).
- **Pflicht bei jedem Merge:** eine ausgeschriebene PR-Nummer/-URL und `--match-head-commit <sha>` des abgenommenen Commits. Fehlt der Commit, nennt die Meldung den SHA. GitHub lehnt dann jeden anderen Stand ab: Push kurz vor dem Merge, Branch-Wechsel (`gh pr checkout 7 && …`), anderes Repo/anderen Host, spätere Stände bei `--auto`. Ein angegebener `--match-head-commit` muss dem Head-Commit entsprechen. `--admin` wird geblockt, `--disable-auto` braucht keine Abnahme.
- `/abnahme` und `/fertig` mergen mit `--match-head-commit <sha>` (ausgeschrieben).

### Fixed
- **Umgehungen (Security-Review B4–B6) geschlossen:**
  - `gh pr -R x merge` (Flag vor dem Unterbefehl), voller Pfad zu `gh`, `"gh"`/`g\h` und Zeilenfortsetzung werden erkannt und normal geprüft.
  - `eval`, `bash -c`/`sh -c`, `env -C`, `xargs`, `sudo`/`command`, Variable statt `gh`, `gh alias set … merge`, Here-Doc an eine Shell und Merge in `$(…)`/Backticks/Subshell werden geblockt.
  - Ebenso geblockt: eine Shell-Funktion namens `gh`, Merge über die API (`…/pulls/<nr>/merge`, `mergePullRequest`, `enablePullRequestAutoMerge`, auch per curl), Variablen in den Merge-Argumenten und mehrstellige fd-Umleitungen (`42>datei`).
  - Ohne `jq` blockt die Wache jeden `gh`-Merge, statt offen zu bleiben. Secret- und Prod-Prüfungen laufen dann über den rohen Hook-Input. Fehlt `merge-tor.awk`, blockt sie ebenfalls.
- **Nachgezogen nach der Security-Review dieses PRs (Ampel gelb, B1–B7):**
  - Vorfilter liest ohne Zitate (`mer''ge`, `"mer"ge`, `mer\ge`), und jeder `gh`-Aufruf läuft durch den Leser.
  - `-R`/`--repo` zählt auch vor `pr`.
  - Klammer-Expansion/Platzhalter im ganzen Merge-Befehl sowie ein Unterbefehl als Variable werden geblockt.
  - Ausgeführter Text (eval, `bash -c`, Here-Doc, Backticks, `${…}`) wird ohne Zitate gelesen, und `$X pr … merge` zählt wie gh.
  - Ohne jq wird ohne Wortgrenzen geprüft (mehrzeilig, Tab).
  - `enqueuePullRequest` und Befehle über 64 KB werden geblockt.
  - Nachprüfung (N1/N2) geblockt: Indirektion im selben Befehl (Variablen für gh/pr/merge, Funktion mit `gh pr "$@"`, `xargs gh`, Schleife mit `gh $a $b`), **sofern „merge“ im Befehlstext steht**, und REST-Pfad mit Variable (`…/pulls/7/$M`).
- **Fehlalarme:** Maskierung und gemischte Anführungszeichen werden nicht mehr pauschal geblockt, und Befehlsteile nach dem Merge zählen nicht mehr. Beispiele: `… ; grep '"version"' x | grep "\|"`, Apostroph im Betreff, `2>&1`, Commit-Here-Doc mit Apostroph vor dem Merge. `gh pr view --json mergeable` und `gh pr comment --body "ready to merge"` bleiben unberührt.
- Längentest der Arbeitsregeln misst jetzt die längste, neutrale Ausgabe ohne Operator (in Bytes, < 2000).
- `pre-bash-guards.sh`: die übrigen SC2337-Stellen (`echo … | grep -q` unter `pipefail`) auf Here-Strings umgestellt.
- 115 neue bzw. umgestellte Tests (325 gesamt; ohne zsh entfallen die 13 zsh-Differenzfälle).

### Changed (Arbeitsregeln)
- **Sprache auch im sichtbaren Denken** (Wunsch von Justin, 10.12.2026): `session-start-regeln.sh` sagt jetzt „Deutsch in jeder Nachricht, Frage, Zusammenfassung und im sichtbaren Denken“. Damit die neutrale Ausgabe unter 2000 Zeichen bleibt, heißt es im Sprachrohr-Punkt kürzer „an die Session, die sie startete“; inhaltlich ist das dasselbe. Neutral sind es jetzt 1991 Bytes, mit Operator 1950–1955.

### Bekannte Grenzen
- Aliasse/Funktionen aus dem Shell-Snapshot der Session, Variablen aus früheren Bash-Aufrufen oder Skript-Dateien kann keine Textprüfung sicher erkennen. Dasselbe gilt für ein Wort „merge“, das erst zur Laufzeit zusammengesetzt wird (`G=gh; M=mer; $G pr ${M}ge 7`, Funktion `f $(printf mer)ge 7`, base64): Dann erkennt die Wache keinen Merge, und die Pflicht zu `--match-head-commit` greift nicht (Test „Grenze“ hält das fest). Ein konstruierter Text wie `--body "Kosten $5 pr merge"` blockt (bewusst fail-closed). Die harte Grenze bleibt das GitHub-Ruleset „Merge-Tor“ (Pflicht-Status `abnahme`).
- Den Status `abnahme` kann Claude technisch selbst setzen. Er ist aber auf GitHub sichtbar und dem Konto zugeordnet, also nachvollziehbar.

## [2.4.0] — 2026-12-10

> **Ein Plugin für zwei.** Bisher stand vieles nur in Justins privater `~/.claude/CLAUDE.md`, und die Skills sprachen fest von „Justin“. Jetzt bringt das Plugin die gemeinsamen Arbeitsregeln selbst mit, und die Skills richten sich nach dem eingetragenen Operator – bei Patrick heißt es also „Wartet auf Patrick“.

### Added
- **`hooks/session-start-regeln.sh`** (SessionStart, alle Quellen): gibt die gemeinsamen Arbeitsregeln in jede Session – beim Start, beim Fortsetzen und nach jeder Compaction: Deutsch, planen → bauen → testen → abnehmen → mergen, Akzeptanzkriterien selbst schreiben, „getestet“ heißt Unit + Ende-zu-Ende + Beleg, Merge-Tor, Außenwirkung klein starten, ein Sprachrohr, Jetzt statt später. Setzt `<Mensch>` (Operator) und `<Partner>` (der andere Co-Founder) aus der Plugin-Einstellung `operator` (Rückfall `CURRENT_OPERATOR` der App-`.env`). Unter 2000 Zeichen. Abschaltbar über die neue Plugin-Einstellung **`regeln_laden`** oder `WORK_CONVENTION_REGELN=off`.
- **Healthcheck „Modell & Aufwand für Code“:** warnt, wenn in `~/.claude/settings.json` nicht `"model": "opus"` und `"effortLevel": "high"` stehen (vereinbarter Stand; ein Plugin kann das nicht vorgeben).
- 22 neue Tests (210 gesamt).

### Changed
- **Skills personenneutral:** `/hq`, `/lagebild`, `/tagesstart`, `/uebergabe`, `/gelernt` sprechen von `<Mensch>`/`<Partner>` bzw. „dein Mensch“ statt fest von Justin oder Patrick. Bestehende `HQ.md` mit „Wartet auf Justin“ passen weiter (bei Justin ist `<Mensch>` = Justin).
- `docs/MODEL_ROUTING.md`: Empfehlung für Hauptmodell und Aufwand (Code: Opus, hoch; Chat: Opus, mittel).

## [2.3.1] — 2026-12-10

> **Merge-Wache auch außerhalb des Ziel-Repos.** Beim Merge von PR #8 fiel auf: Die Wache kannte nur das Session-Verzeichnis und blockte jeden Merge aus einem fremden Arbeitsordner mit „Head-Commit des PRs nicht ermittelbar“.

### Fixed
- **Merge-Tor (`pre-bash-guards.sh`, Abschnitt 4b):** Ziel-Repo und PR kommen jetzt aus `-R`/`--repo`/`--repo=`, `GH_REPO=…` oder einer PR-URL (werden an `gh pr view` durchgereicht); vorangestellte `cd <ordner> &&` (absolut, relativ, `~`, mit Anführungszeichen, mehrfach) und das `cwd` der Hook-Eingabe bestimmen den Arbeitsordner. Zahlen in `--subject`/`--body` gelten nicht mehr als PR-Nummer. Unauflösbares `cd` ohne `-R`, nicht ermittelbarer oder ungültiger Commit (nicht 40 Hex-Zeichen): weiter harter Block.
- **Urteil unabhängig vom Arbeitsordner:** zusätzlich zentral unter `~/.claude/work-convention/abnahme/<owner>__<repo>/<sha>.json` (klein geschrieben). Liegen mehrere Urteile vor, müssen alle BESTANDEN sein; eine Freigabe (`<sha>.freigabe`) zählt in jedem der Ordner. `/abnahme` schreibt Urteil und Freigabe an beide Orte.
- **HQ-Kontext-Hinweis:** sagt „(gemessen)“, wenn die usage der letzten Antwort zählt, und „(Schätzung)“ nur im Byte-Rückfall; direkt nach `/compact` ohne neue Antwort zählt die alte usage nicht mehr (Rückfall auf Bytes seit der Compaction).
- **Eindeutigkeit (aus zwei Runden Security-Review):** Mehr als ein Merge-Aufruf in einem Befehl (auch `gh pr -R x merge`), Maskierung oder gemischte Anführungszeichen in den Merge-Argumenten oder ein Vorspann mit `cd`/`pushd`/`chdir`/`source`/`.`/`GH_REPO`/`GIT_DIR`/Variablen (auch zitiert wie `'cd'`), der nicht der strengen Form `cd <ordner> && … && [GH_REPO=… ]gh pr merge` entspricht, blocken (ohne `-R`/PR-URL). Sonst hätte die Wache einen anderen PR prüfen können, als gemergt wird. `cd` wird logisch aufgelöst wie in der Shell; `~` in Anführungszeichen nicht.
- 45 neue Tests (188 gesamt), davon 42 für das Merge-Tor; gh-Stub protokolliert Ordner und Argumente.

## [2.3.0] — 2026-12-10

> **HQs schlank und dauerhaft.** Eine HQ startet vom Stand in HQ.md statt das ganze Memory neu zu lesen, verliert ihn nach einer Compaction nie und übergibt bei vollem Kontext an eine frische HQ.

### Added
- **`hooks/hq-anker.sh`** (SessionStart, alle Quellen): lädt in HQ-Sessions (Worktree/Branch `hq-*` mit `HQ.md`) die HQ.md beim Start, Fortsetzen und nach jeder Compaction (gekappt auf 8000 Zeichen, `WORK_CONVENTION_HQ_ANKER_MAX`). Außerhalb von HQs null Ausgabe.
- **`hooks/hq-kontext.sh`** (UserPromptSubmit): liest den echten Kontext aus `usage` der letzten Antwort im Transcript (Rückfall: Bytes seit der letzten Compaction / 4 – laut Messung der Abnahme 2–12× zu hoch); ab 60 % eines 1M-Fensters (`WORK_CONVENTION_HQ_SCHWELLE`, `WORK_CONVENTION_HQ_FENSTER`) einmal je Session der Hinweis auf `/hq <projekt> wechsel`.
- **`/hq <projekt> wechsel`**: HQ.md vollständig aktualisieren, frische HQ im selben Worktree starten, Unter-Sessions umhängen, alte HQ als „(alt)“ stilllegen.
- 17 neue Tests (143 gesamt), davon 10 Regressionstests aus zwei Abnahmen (beide NICHT BESTANDEN).

### Fixed (aus der Abnahme)
- `/hq wechsel`: alte HQ wird **vor** dem Start der neuen in „(alt)“ umbenannt; die Doppel-HQ-Prüfung nimmt „(alt)“ und die Vorgänger-ID aus (sonst brach die neue HQ sofort ab).
- Hooks lesen das Arbeitsverzeichnis aus `cwd` der Hook-Eingabe (Rückfall `CLAUDE_PROJECT_DIR`), folgen keinem Symlink, fangen Fehleingaben ab; Ersatz-Merker im Temp bei unbeschreibbarem State; Kürzungshinweis nennt Bytes. Zweite Abnahme: usage statt Bytes-Schätzung, Dezimalrechnung bei führender Null, Worktree-Wurzel bei cwd im Unterordner, keine stderr-Meldungen, UTF-8-sichere Kürzung.

### Changed
- `/hq`: schlanker Start (kein erneutes Lesen von HQ.md, kein Lagebild, kein Memory-Rundgang – der Anker hat geladen); Regel „Die HQ dirigiert, sie baut nicht selbst“.

## [2.2.0] — 2026-12-10

> **Auf Stand Claude Code 2.1.341.** Skills statt Commands, offizielle Plugin-Einstellungen (`userConfig`) statt `.env`, Handy-Push über ntfy, Guards gegen die heutigen Token-Formate, und ein Fix, ohne den die Eskalation Fehlschläge gar nicht mehr zählte.

### Added
- **Merge-Tor** ([docs/MERGE_TOR.md](./docs/MERGE_TOR.md)): Agent **`abnahme`** (Opus, ändert keinen Code) + Skill **`/abnahme`** prüfen jeden PR gegen die Akzeptanzkriterien, lassen Tests selbst laufen, verlangen Beleg und bei Risiko ein Security-Review; Urteil je Commit (`<git-common-dir>/abnahme/<sha>.json`) + GitHub-Status `abnahme`. Die Wache blockt `gh pr merge` ohne BESTANDEN für den aktuellen Commit (bei Außenwirkung zusätzlich Freigabe). `scripts/github-merge-tor.sh` legt das passende GitHub-Ruleset an (Standard: Probelauf). Bestandene Abnahme = OK für den Merge; in HQ-Projekten nimmt die HQ ab und mergt.
- **Skills** (`skills/<name>/SKILL.md`, ersetzen das alte Command-Format): `/hq`, `/lagebild`, `/fertig`, `/ticket` (Akzeptanzkriterien Pflicht – Claude schreibt sie selbst und zeigt sie), `/uebergabe`, `/aufraeumen`, `/tagesstart`, `/gelernt`, `/abnahme` und `/escalate` (vorher Command).
- **Agenten `tester`** (Sonnet, Ende-zu-Ende mit Beleg: Playwright, Maestro, Bruno; ehrliches „getestet / nicht getestet“) und **`security-reviewer`** (Opus, nur Bericht mit Ampel; bei Rot kein Merge ohne Layer-3-Decision).
- **`userConfig`** in `plugin.json`: Operator, ntfy-Topics + Token, Slack-Bot-Token/Kanal/User-IDs, Produktions-Kennungen, Push-Schalter. Geheimes landet im Schlüsselbund (`sensitive`), Hooks lesen `CLAUDE_PLUGIN_OPTION_*`; `.env` bleibt als Fallback.
- **`scripts/notify-ntfy.sh`** + Severity `warten`: Handy-Push über ntfy. `/escalate 3` geht jetzt an ntfy (Priorität 5) + Slack; WhatsApp/Pushover nur noch, wenn konfiguriert.
- **`hooks/notification-push.sh`** (Notification, async): wartet eine Session auf ihren Menschen (Freigabe, Rückfrage), kommt ein Push aufs Handy des Operators. Abschaltbar (`push_wenn_wartet`), 5-Min-Dedup, blockt nie.
- **Prod-Kennungen** für den Destruktiv-Guard: neben den Wörtern prod/production/live greift er jetzt auch bei echten Kennungen (Supabase-Projekt-Ref, Prod-Host) aus `prod_kennungen` bzw. `WORK_CONVENTION_PROD_IDS`.
- **gitleaks als zweite Secret-Stufe** im Bash-Guard (wenn installiert, ab 20 Zeichen Befehlslänge).
- 21 neue Tests (126 gesamt), davon 7 für das Merge-Tor.

### Changed
- Secret-Muster (Bash + Edit): zusätzlich `github_pat_`, `gho_/ghs_/ghu_/ghr_`, `xoxp-/xoxa-/xoxr-`, `xapp-`, ClickUp-Tokens, private Schlüssel (PEM), GitLab-Tokens, Twilio-SID. `grep -e`, damit Muster mit führendem `-` nicht als Option gelesen werden.
- Agenten: `color` für alle; `solver` auf `effort: xhigh`.
- Hook-Pfade in `hooks.json` gequotet (`"${CLAUDE_PLUGIN_ROOT}/…"`, Validator-Empfehlung).
- Healthcheck: keine Warnung mehr ohne Statusline (Desktop-App zeigt sie nicht); Operator gilt auch über die Plugin-Einstellung.
- `templates/CLAUDE.md`: große Lese-Jobs an den eingebauten `Explore`-Agenten statt `scout`.

### Removed
- Agent **`scout`** — doppelt zum eingebauten `Explore`-Agenten.
- `commands/escalate.md` — jetzt Skill `escalate`.

### Fixed
- **Eskalations-Zähler zählte Fehlschläge nicht mehr:** Claude Code meldet fehlgeschlagene Tools seit 2.1 als eigenes Event `PostToolUseFailure`. `post-tool-state.sh` ist jetzt auch dafür registriert und wertet es immer als Fail.

### Added
- **`templates/CLAUDE.md`: Arbeitsweise (immer)** in §3 — vor jeder Aufgabe kurz den autonomsten, am wenigsten störenden Weg wählen; Installationen silent/non-interaktiv; Web-Aufgaben: Tab(s) selbst öffnen, einloggen wo möglich, alle Klick-/Schreibarbeit bis vor den letzten Bestätigen-/Bezahlen-/kritischen Klick übernehmen. Template bleibt durch Straffung von §8/§11 bei ~150 Zeilen.

## [2.1.0] — 2026-07-21

> **Tacho & Selbstversorgung.** Zwei chronische Schmerzen auf 2× Max-Abo ohne API-Budget: (1) man sieht Kontext- und Limit-Verbrauch erst, wenn es weh tut, (2) Plugin-Updates mussten auf jeder Maschine in jeder App von Hand gezogen werden. Beides jetzt ambient bzw. automatisch — streng Lean-Core-konform: die Statusline kostet null Kontext-Tokens (rendert nur im Terminal), der Update-Check spricht nur, wenn ein Neustart wirklich etwas aktiviert, der Compact-Anker nur direkt nach einer Compaction. Jedes Feature vorab gegen Claude Code 2.1.210 empirisch verifiziert statt aus Community-Gerüchten gebaut.

### Added
- **`scripts/statusline.sh`** — eine Zeile: Modell | Kontext-% (grün < 50, gelb < 75, rot ab 75) | 5h-Limit-% | Wochen-Limit-%. Nur jq + Bash-Builtins, kein git/Netz, ~5 ms, Windows/Git-Bash-tauglich. Jedes fehlende **oder null-wertige** stdin-Feld lässt sein Segment stumm weg — API-Sessions haben keine `rate_limits`, und der allererste Render einer Session liefert `used_percentage=null` (beides real gemessen). Feldwerte werden per jq-Codepoint-Filter (regexfrei — jq-Regex-Escapes sind zwischen Oniguruma-Builds nicht portabel) von Control-Chars bereinigt und nie als printf-Format interpretiert: ANSI-/printf-Injection über `model.display_name` ist tot.
  **Bewusst Opt-in statt Plugin-Default:** empirisch verifiziert (Testplugin via `--plugin-dir`: Hook feuerte, `settings.json`-Statusline blieb tot) — eine Plugin-`settings.json` unterstützt nur `agent`/`subagentStatusLine`, und die Settings-Precedence kennt keinen Plugin-Layer. Aktivierung per Einzeiler mit `sort -V`-Cache-Resolver (überlebt jedes Update): [docs/STATUSLINE.md](./docs/STATUSLINE.md). Das Plugin schreibt niemals in User-Settings.
- **`hooks/session-start-check-update.sh`** — das letzte manuelle Update war v2.1.0 selbst. Teil A (offline, sofort): liegt im Cache eine höhere Version als die laufende, kommt genau eine Zeile „vX liegt bereit — Neustart aktiviert sie", sonst Stille. Teil B (detached): max. 1x/24h (Throttle-Marker), `claude plugin marketplace update` + `claude plugin update` als Hintergrund-Job mit geschlossenen FDs und `timeout 120` — SessionStart wartet keine Millisekunde auf Netz. Detached-Update neben offener Session empirisch verifiziert: non-interaktiv, exit 0, versionierter Cache lässt laufende Sessions ungestört. Gates: `WORK_CONVENTION_AUTO_UPDATE=off` (Env oder App-`.env`, sed-Extract statt source), fehlendes claude-Binary, Plugin-Source-Checkout, atomarer mkdir-Lock gegen Doppelstart (verwaiste Locks > 60 min werden aufgeräumt), `${CLAUDE_PLUGIN_ROOT:-}`-Härtung.
- **`hooks/session-start-compact-anchor.sh`** (SessionStart, Matcher `compact`) — nach einer (Auto-)Compaction verblassen die operativen Anker zuerst. Der Hook injiziert einmalig Branch, aktives Ticket (`.claude/state/active-ticket.txt`, sonst Ticket-ID aus dem letzten Commit-Subject — die ist dank commit-msg-Hook verlässlich da) und einen BLOCKERS.md-Pointer. Doppelt abgesichert (Matcher **und** eigener `source=compact`-Check): in Sessions ohne Compaction exakt null Kontext.
- **`templates/CLAUDE.md`: Session-Hygiene** (bleibt unter 150 Zeilen) — bei klarem Themenwechsel aktiv eine neue Session vorschlagen; große mechanische Lese-Jobs an den `scout`-Subagent delegieren statt im Hauptkontext zu lesen.
- **`docs/STATUSLINE.md`** — Opt-in-Snippet, Verhalten, Phase-0-Befunde. Inklusive dokumentiertem Befund zum Auto-Compact-Schwellwert: **nicht** über `settings.json` konfigurierbar, nur via `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE`-Env-Var (im 2.1.210-Binary verifiziert); das Plugin setzt sie bewusst nicht.
- **Healthcheck v2.1** — prüft zusätzlich Statusline-Opt-in (Warnung mit Doku-Pointer) und ob der Self-Update-Marker existiert.

### Changed
- `hooks.json`: 7 → 9 Registrierungen (beide neuen SessionStart-Hooks; Compact-Anker mit Matcher `compact`).
- `.env.example`: `WORK_CONVENTION_AUTO_UPDATE` dokumentiert (Default: an).

### Fixed
- **9 bestätigte Funde aus dem adversarialen Verify-Pass vor Release** (3 Linsen, 14 Agenten, jeder Fund mit Sandbox-Repro durch einen Skeptiker bestätigt; 2 weitere Behauptungen wurden als anforderungslose Hardening-Nits verworfen). Statusline: der Codepoint-Filter ließ den C1-Control-Block U+0080–U+009F durch — die 8-Bit-Formen von CSI/OSC/DCS/NEL, also live ANSI-Injection auf C1-fähigen Terminals trotz „Injection ist tot"-Zusage. Update-Hook, vier Wege auf denen Teil B still und dauerhaft gestorben wäre bzw. gegen den Opt-out gefeuert hätte: `export WORK_CONVENTION_AUTO_UPDATE=off` (und führende Leerzeichen) umgingen das sed-Gate; ohne existierendes `~/.claude` scheiterte der Lock-`mkdir` am fehlenden Parent (das reparierende `mkdir -p` stand dahinter — toter Code); ein Zukunfts-Timestamp im Throttle-Marker vergiftete den Throttle für immer (wird jetzt als fehlend behandelt); ein verwaister Lock mit Inhalt (z.B. `.DS_Store`) war per `rmdir` unlöschbar (jetzt `rm -rf`). Teil A zählte leere Verzeichnisse und verirrte Dateien im Cache als „bereitliegende Version" und hätte eine dauerhaft falsche Neustart-Zeile produziert (zählt jetzt nur Versions-Dirs mit `plugin.json`). Doku-Leichen: TROUBLESHOOTING erwartete noch „Registered 7 hooks", SETUP nannte „11 Hook-Scripts". Und das STATUSLINE.md-Snippet warf ohne installierte ≥2.1.0 bei jedem Render `bash ""`-Fehler (jetzt `[ -n ]`-Guard). Alle 9 als Regressionstests verewigt; Suite 66 → 103.

## [2.0.0] — 2026-07-20

> **Lean Core.** Radikaler Schnitt auf Basis einer verifizierten Community-Recherche (21 Agenten, Skeptiker-geprüft): Behalten wurde nur, was sich auf Merit rechtfertigt — Model-Pins, deterministische git-Hooks, Eskalation, Secret/Prod-Guards. Alles, was pro Session Kontext kostet ohne pro Session Wert zu liefern, ist raus. Kern-Erkenntnis der Recherche: Jede Zeile Session-Start-Output und jeder Hint-Hook wird in *jeder* Session bezahlt; auf 2× Max-Abo ohne API-Budget ist Idle-Kontext der teuerste Posten des Plugins gewesen.

### Breaking / Removed
- **ClickUp/Slack-Spiegel komplett entfernt:** `clickup-spiegel.py`, `bootstrap-clickup-fields.py`, `status-generate.py`, `stop-handoff-comment.sh`, `posttooluse-decision-markup.sh`, `posttooluse-status-refresh.sh`, `notification-trigger.sh`, Docs (`CLICKUP_INTEGRATION.md`, `TICKET_GUIDE.md`), Templates (`STATUS.md.template`, `TASKS.md.template`) und alle `CLICKUP_*`-Env-Keys. DECISIONS.md/BLOCKERS.md bleiben als Konvention — gepflegt von Claude direkt, nicht von Hooks.
- **8 von 9 Slash-Commands entfernt** (`/where`, `/ticket`, `/blocked`, `/deploy`, `/decision`, `/handoff`, `/newapp`, `/status`). Übrig: `/escalate` — der einzige, der echten State verwaltet (Eskalations-Counter-Reset, Layer-3-Notify).
- **Session-Start-Briefing und Identity-Pin entfernt.** Beide produzierten Kontext-Output in jeder Session; CLAUDE.md wird von Claude Code ohnehin geladen, Operator steht in der .env.
- **Hint-Hooks entfernt** (`userprompt-todo-reminder.sh`, `userprompt-reviewer-trigger.sh`). Der 30-Minuten-Reviewer-Hint hat in einer einzigen langen Session ~10× gefeuert, ohne je eine Aktion auszulösen — das ist das Token-Adder-Muster, das die Recherche bei Fremd-Plugins verurteilt; bei eigenen gilt es genauso. Der Reviewer-Agent selbst bleibt (haiku) und wird bewusst gerufen statt automatisch angemahnt.
- **`session-start-advisor-default.sh` entfernt.** Seit v1.3.0 Opt-in ohne bekannten Nutzer; `/advisor` deckt den Fall. Die einmalige Cleanup-Migration (`session-start-advisor-cleanup.sh`) bleibt, bis alle Maschinen auf ≥v1.3.0 waren.
- **`pre-bash-test-pre-push.sh` entfernt** — Doppelmoppel: der echte git-`pre-push`-Hook fuhr dieselben Tests danach nochmal. Jetzt laufen sie einmal, deterministisch, in git.
- **Skill `audit-plugins` und `plugin-audit.py` entfernt** — ersetzt durch die dokumentierte Install-Skepsis-Checkliste (drei Fragen) in der README.
- **`secret.sh` entfernt** (nur noch von gelöschten Scripts referenziert).

### Changed
- **19 Event-Hooks → 3 konsolidierte Dispatcher.** `pre-bash-guards.sh` (Eskalations-Block, Secrets, Prod-Destructive, Migrations-Slot, HEAD-Drift), `pre-edit-guards.sh` (Plugin-File-Schutz key-scoped, Monorepo-Boundary, Secrets) und `post-tool-state.sh` (Fail-Counter, HEAD-Record). Gleiche Block-Logik, aber ein Prozess-Spawn statt bis zu sechs pro Tool-Call. `hooks.json` schrumpft von 26 auf 7 Registrierungen.
- **Migrations-Slot-TTL-Subshell schließt jetzt ihre File-Descriptors** — ein geerbtes stdout konnte CI-Steps bis zu 30 Minuten am Leben halten.

### Fixed
- **13 Funde aus dem adversarialen Verify-Pass** (18 Skeptiker-Agenten, jeder Fund mit Sandbox-Repro bestätigt), darunter drei beim Konsolidieren selbst eingeführte Regressionen: das `bash -n`-Gate vor dem `.env`-Sourcen machte den Monorepo-Boundary-Guard bei teilinvalider `.env` **fail-open** und den Migrations-Lock **fail-closed** (Operator von eigenem Lock ausgesperrt, Slot-Poisoning als „unknown") — beide Guards extrahieren ihre Keys jetzt gezielt per `sed` statt zu sourcen. Dazu: Neuanlage einer `settings.json` ohne Wiring-Keys wurde fälschlich geblockt (jq-Leerstring ≠ null, Alt-Bug aus v1.2.4), leeres stdin zählte als Tool-Fail, und der ensure-Hook installierte bei gesetztem `core.hooksPath` (husky) an eine von git ignorierte Stelle, prüfte das Executable-Bit nicht und fiel auf Substring-Pfade als „frisch" rein. Sechs weitere Funde waren Doku-Leichen (solver/reviewer-Agent-Texte, MODEL_ROUTING, README, .gitignore). Alle mit Regressionstests abgedeckt; Suite 57 → 66.
- **Der Eskalations-Hard-Block hat nie geblockt** (PLUGIN-002). `pre-bash-escalation-block.sh` gab seit jeher `exit 1` zurück — PreToolUse blockt aber ausschließlich bei `exit 2`. Der „HARD-BLOCK" bei Fail #4 war in Wahrheit nur eine Warnmeldung; Claude konnte ungebremst weiterbrute-forcen. Im konsolidierten Dispatcher gibt er jetzt `exit 2` zurück. Aufgefallen beim Zeile-für-Zeile-Port — ein Argument mehr, warum Konsolidierung Reviews erzwingt.

### Added
- **`session-start-ensure-git-hooks.sh`** — macht die git-Hooks „plug and active" und schließt die zwei dokumentierten Rollout-Lücken: (1) `install-git-hooks.sh` musste manuell pro App laufen, (2) die Wrapper pinnten den Cache-Pfad der Installations-Version und liefen nach jedem Update auf altem Stand weiter. Jetzt: pro Session-Start still geprüft, bei Bedarf installiert/nachgezogen. Bewusst konservativ — aktiv nur bei vorhandenem Marker („auto-generated by work-convention") oder Empire-App-Kennung (`APP_PROJECT_PREFIX` in `.env`); fremde Repos und fremde Hooks (z.B. husky) werden nie angefasst; im Plugin-Source-Checkout deaktiviert.
- **Test-Suite v2: 57 Tests** gegen die neue Struktur, inklusive Hard-Block-ist-exit-2, Migrations-Slot-Fixtures, sechs ensure-git-hooks-Szenarien (frisch/still/stale/fremd/ohne-Root/Source-Checkout) und der CLAUDE_PLUGIN_ROOT-Härtungsklasse aus PLUGIN-001.

### Unverändert (bewusst)
- **Alle 7 Agents mit Model-Pins** (v1.3.0) — laut Recherche der direkteste messbare Hebel auf Abo-Limits; kein verifiziertes Community-Tool liefert Vergleichbares, die großen Frameworks unterlaufen es sogar (inherit → Opus).
- Die vier git-Hook-Scripts (`precommit-ticket-id-required.sh`, `gitleaks-precommit.sh`, `pre-branch-fresh.sh`, `pre-push-tests.sh`), `/escalate`, `notify.sh`-Familie (Layer-3), `userprompt-context-refresh.sh` (still, solange kein Eskalations-State existiert), `stop-completeness.sh`, `docs/MODEL_ROUTING.md`.

## [1.3.0] — 2026-07-19

> Model-Routing: jeder Subagent bekommt ein explizites Modell. Ohne Pin erbte jeder Agent das Hauptmodell — bei Opus-Main lief damit auch der 30-Minuten-Reviewer auf Opus.

### Added
- **Model-Pins im Frontmatter aller Subagents.** Bis v1.2.4 hatte keiner der sechs Agents ein `model:`, womit `inherit` galt. Neu: `solver` und `deployer` auf `opus` (härtestes Denken bzw. Production-Blast-Radius), `builder` und `debugger` auf `sonnet` mit `effort: high`, `researcher` auf `sonnet`, `reviewer` auf `haiku`. Runtergestuft wird, was häufig läuft, viel liest und wenig kaputtmachen kann — nicht pauschal alles.
- **`agents/scout.md`** (neu) — read-only Such- und Extraktions-Worker auf `haiku`, ohne Edit/Write. Für große mechanische Lese-Jobs ("finde alle Stellen die X nutzen"), die viel lesen und eine kurze Liste zurückgeben. Die `description` grenzt explizit ab, dass sich der Subagent-Overhead bei kleinen Greps *nicht* lohnt.
- **`docs/MODEL_ROUTING.md`** — Routing-Tabelle mit Rationale pro Agent, das Prinzip dahinter, und beide Wege den Advisor abzuschalten.
- **`WORK_CONVENTION_ADVISOR_DEFAULT` in `.env.example` dokumentiert.** Die Variable existierte seit v1.2.4, stand aber in keinem Template.
- **15 neue Hook-Tests** (26 → 41): 8 für den Advisor-Guard (inklusive Precedence von `CLAUDE_CODE_DISABLE_ADVISOR_TOOL` und "bestehende Wahl wird nie überschrieben"), 7 die sicherstellen, dass **jeder** Agent einen Model-Pin hat. Der Regress von v1.2.4 kann damit nicht zurückkehren — ein neuer Agent ohne `model:` failt die Suite.

- **`hooks/session-start-advisor-cleanup.sh`** (neu, SessionStart) — einmalige Migration, die die v1.2.4-Altlast wieder einsammelt: entfernt `advisorModel` aus `~/.claude/settings.json`, legt vorher ein Backup unter `settings.json.pre-advisor-cleanup.bak` an und meldet sichtbar, was passiert ist. Läuft **genau einmal pro Maschine**, gesichert über `~/.claude/.work-convention-advisor-cleanup.done`. Der Marker ist funktional notwendig, nicht bloß vorsichtig: ohne ihn würde jeder Session-Start erneut löschen und ein späteres, bewusstes `/advisor sonnet` jedes Mal wieder killen. Die Migration ist ein Undo, keine Dauer-Durchsetzung.

### Fixed
- **Vier Hooks starben unter `set -u`, wenn `CLAUDE_PLUGIN_ROOT` nicht gesetzt war** (PLUGIN-001). Betroffen: `posttooluse-status-refresh.sh`, `pre-bash-test-pre-push.sh`, `notification-trigger.sh`, `stop-handoff-comment.sh`. Alle vier wiesen die Variable ohne Default zu und sicherten erst *danach* mit `[ -f ]`/`[ -x ]` ab — der Guard kam nie zum Zug, weil die Zuweisung schon fatal war. Fix: `${CLAUDE_PLUGIN_ROOT:-}`, damit der vorhandene Guard greifen kann.

  Der gefährlichste Fall war `pre-bash-test-pre-push.sh`: der Hook erzwingt Tests vor jedem `git push`. Stirbt er, gibt er exit 1 zurück — was in Claude Code **nicht** blockt (nur exit 2 tut das). Der Push wäre also ungetestet durchgegangen, fail-open statt fail-closed. Bei `stop-handoff-comment.sh` wäre es dieselbe Symptomatik wie LAV-559 gewesen: Hand-off-Comment wird still nicht gepostet.

  Claude Code setzt die Variable im Normalbetrieb, akut gefeuert hat es also nicht — es war latent. Vier neue Tests decken jetzt genau diesen Fall ab.

### Changed
- **`hooks/session-start-advisor-default.sh` ist jetzt OPT-IN statt Opt-out.** Bis v1.2.4 galt: fehlt `WORK_CONVENTION_ADVISOR_DEFAULT`, schreibe `"opus"` — womit das Plugin auf jeder Maschine des Empire ungefragt einen Advisor aktivierte, den niemand bestellt hatte. Jetzt fasst der Hook die globale settings.json nur noch an, wenn die Variable ausdrücklich auf ein Modell gesetzt ist. Zusätzlich: schweigt komplett bei `CLAUDE_CODE_DISABLE_ADVISOR_TOOL=1`, schreibt nie einen Pseudo-Wert wie `"off"` (`advisorModel` akzeptiert nur echte Model-Aliase), und `bash -n`-Syntax-Guard vor dem `.env`-`source` (v1.2.3-Pattern, das hier noch fehlte).
- Reihenfolge in `hooks.json`: Cleanup läuft vor dem Setter. Mit dem umgedrehten Default schreibt der Setter danach nichts zurück — ein Test deckt genau dieses Zusammenspiel ab.

### Notes
- **Für Patrick und Justin heißt das konkret:** beim ersten Session-Start nach `claude plugin update` verschwindet `advisorModel` aus der globalen settings.json, mit Meldung und Backup. Advisor zurückholen geht jederzeit per `/advisor` — die Migration kommt nicht wieder.
- Rückwirkend war nicht unterscheidbar, ob `advisorModel` vom v1.2.4-Hook oder von Hand stammte — der alte Hook hat keinen Marker gesetzt. Da das Plugin nur intern von zwei Personen genutzt wird, entfernt die Migration den Wert unabhängig davon und verlässt sich auf Backup plus Marker statt auf Rateheuristiken.
- Das Routing verteilt sich strukturell: die Agents liegen im Plugin, nicht in den Apps. Ein `claude plugin update` und die Pins gelten in jeder App auf jeder Maschine — kein Template-Kopieren nötig.

## [1.2.4] — 2026-07-15

> Fix: `pre-edit-plugin-files.sh` blockte die komplette `settings.json`, obwohl nur `enabledPlugins`/`extraKnownMarketplaces` echtes Plugin-Wiring sind.

### Fixed
- **`hooks/pre-edit-plugin-files.sh`** blockte bisher jeden Edit/Write an `.claude/settings.json` pauschal, auch für generische, plugin-unabhängige Settings wie `advisorModel` oder `theme`. Der Hook prüft jetzt bei `settings.json` gezielt, ob der Edit/Write tatsächlich `enabledPlugins` oder `extraKnownMarketplaces` verändert (Plugin-Wiring), statt die ganze Datei zu sperren. Andere Plugin-Pfade (`hooks/`, `agents/`, `skills/`, `commands/`, `scripts/`) bleiben file-scoped geblockt wie zuvor.

### Added
- 4 neue Hook-Tests (`pre-edit-plugin: settings.json ...`) für Edit- und Write-Pfad, je ein Fall der geschützte Keys berührt (blockt) und einer der nur generische Keys ändert (erlaubt). Test-Suite jetzt 26/26 grün.
- **`hooks/session-start-advisor-default.sh`** (neu, SessionStart) — trägt `advisorModel: "opus"` automatisch in `~/.claude/settings.json` ein, falls dort noch keiner gesetzt ist. Macht den Advisor account-weit zum Default auf jeder Maschine, sobald das Plugin dort installiert/geupdated wird, ohne dass jede Person das manuell einträgt. Überschreibt nie eine bereits vorhandene, explizite Wahl. Default per `WORK_CONVENTION_ADVISOR_DEFAULT` in `.env` überschreibbar. Gilt pro Maschine — kein Cloud-Sync über Geräte hinweg.

## [1.2.3] — 2026-05-24

> Patch-Release: Stop-Hook robust gegen `.env`-Quoting-Fehler.

### Fixed
- **`hooks/stop-handoff-comment.sh`** brach unter `set -euo pipefail` komplett ab, wenn `.env` einen Syntax-Fehler hatte (z.B. ein unquoted `)` in einem Passwort-Wert) — der Hand-off-ClickUp-Comment wurde nie gepostet und der Stop-Hook schlug in Schleife fehl. Fix: `bash -n`-Syntax-Guard vor dem `source` plus `source … 2>/dev/null || true`. Ungültiges `.env` wird jetzt übersprungen (`CURRENT_OPERATOR`/`CLICKUP_*` fallen leer zurück), der Hand-off-Comment landet trotzdem. (LAV-559)

## [1.2.2] — 2026-05-15

> Test-Infrastruktur, Doku und CI. Folge-Release zu v1.2.1.

### Fixed
- **`hooks/tests/test-runner.sh`** war auf v1.1-Convention hängengeblieben (env-vars + exit code 1). Komplett neu gegen v1.2-Hook-API: stdin-JSON für `tool_input.*`, exit code 2 für PreToolUse-Blocks, file-path-arg für `precommit-ticket-id-required.sh`. Tests sind jetzt 22/22 grün statt 6/11.
- Secret-like Test-Patterns werden zur Laufzeit aus Fragmenten zusammengebaut, damit `pre-edit-secret-body.sh` das Test-File beim Edit nicht selbst blockt.

### Added
- **`docs/QUICKSTART.md`** — dokumentierter Golden Path für eine neue App (~20 Min), inklusive Plugin-Cache-Resolver-Pattern (`find ~/.claude/plugins/cache/.../scripts -name X | sort -V | tail -1`).
- **`.github/workflows/hook-tests.yml`** — CI-Workflow für jeden Push/PR: JSON-Manifest-Validation, Version-Konsistenz-Check zwischen marketplace.json und plugin.json, Hook-Event-Whitelist (verhindert die hooks.json-Schema-Bombe), 22 Hook-Tests, shellcheck.
- **Test-Coverage** verdoppelt: escalation-counter mit 3-fail-flag und reset-state, precommit mit breaking-marker und merge-skip, pre-edit-plugin mit diag-allowed und agents-blocked.

### Internal
- `.gitignore`: `STATUS.md` (auto-gen) und `.claude/worktrees/` ausgeschlossen.

## [1.2.1] — 2026-05-15

### Fixed
- **Hooks sourcen `$CLAUDE_PROJECT_DIR/.env`.** Bisher lasen die Hooks `CURRENT_OPERATOR`, `APP_NAME`, `CLICKUP_*`, `SLACK_BOT_TOKEN` etc. direkt aus der Shell-env — was nur funktionierte, wenn der User die Vars selbst exportiert hatte. In Worktrees ohne sourced `.env` zeigte `/where` und das Session-Briefing daher `operator: unknown` und `App: (unbekannt)`. Fix in den fünf betroffenen Hooks:
  - `session-start-identity-pin.sh` (pinnt jetzt korrekten Operator in `session-identity.json`)
  - `session-start-briefing.sh` (Briefing-Box zeigt korrekten Operator + App)
  - `stop-handoff-comment.sh` (Hand-off-ClickUp-Comment hat korrekten Operator)
  - `pre-bash-migration-slot.sh` (Migration-Lock-Holder korrekt)
  - `pre-edit-monorepo-boundary.sh` (Cross-App-Edit-Check greift wieder)

  Pattern in jedem Hook:
  ```bash
  PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
  if [ -f "$PROJECT_DIR/.env" ]; then
    set -a
    # shellcheck disable=SC1091
    source "$PROJECT_DIR/.env"
    set +a
  fi
  ```

### Note für Worktree-Nutzer

`.env` ist gitignored und kommt daher nicht automatisch ins Worktree mit. Workaround bis v1.3 einen Auto-Setup-Mechanismus bringt:

```bash
ln -sfn ~/path/to/main-repo/.env <worktree>/.env
ln -sfn ~/path/to/main-repo/apps/<app>/.env <worktree>/apps/<app>/.env
```

## [1.2.0] — 2026-05-11

### Critical Fixes (Production-Blocker)

- **Plugin-Hooks feuern endlich.** Root-Cause: invalide Hook-Events `PreCommit` und `PrePush` in `hooks.json` führten dazu dass Claude Code das **gesamte** Plugin-Hook-System ablehnte (Schema-Validierung all-or-nothing). Beide entfernt, alle anderen Hooks (SessionStart, UserPromptSubmit, PreToolUse, PostToolUse, Stop) feuern jetzt korrekt.
- **PreToolUse/PostToolUse-Hooks parsen stdin-JSON statt env-vars.** Claude Code übergibt Tool-Input via stdin als JSON (`{"tool_input":{"command":...}}`, `{"tool_input":{"file_path":...}}` etc.), nicht als `CLAUDE_TOOL_INPUT_*` env-vars. Alle Schutz-Hooks umgebaut auf `jq -r '.tool_input.command'` aus stdin.
- **`notify.sh` findet Sub-Scripts wieder.** Lookup-Strategie: `${CLAUDE_PLUGIN_ROOT}/scripts/` wenn gesetzt (z.B. von Hooks), sonst `$(dirname "$0")` (Self-Lookup beim direkten Call). Silent-fail-Modus für status/info/warning ist jetzt warn-loud.

### New: Git-Hooks für Commit/Push-Schutz

- **`install-git-hooks.sh`** als App-lokaler Installer hinzugefügt. Setzt `.git/hooks/commit-msg`, `.git/hooks/pre-commit` und `.git/hooks/pre-push` mit Wrapper-Scripts die auf Plugin-Cache zeigen.
- Bisherige Plugin-Hooks `precommit-ticket-id-required.sh`, `gitleaks-precommit.sh`, `pre-branch-fresh.sh`, `pre-push-tests.sh` jetzt als git-Hooks statt Claude-Code-Hooks (waren keine validen Events).
- Verwendung pro App einmal:
  ```bash
  cd /path/to/your/app
  bash ~/.claude/plugins/cache/kornmueller-empire/work-convention/1.2.0/scripts/install-git-hooks.sh
  ```

### WhatsApp-Notifications

- Cooldown reduziert von 30 Min global auf **5 Min subject-hash-basiert pro Empfänger**. Verschiedene Subjects werden nicht mehr gegenseitig blockiert.
- Bei severity `blocker`/`confirm` kein Cooldown (kritische Notifications immer durch).

### Minor

- `healthcheck.sh` prüft git-Hooks-Installation, `CLICKUP_TASKS_LIST_ID`, sowie `jq` als kritisches Tool.
- `pre-branch-fresh.sh` warnt jetzt auch bei diverged-State (vorher silently durchgelassen).
- `pre-edit-plugin-files.sh` erlaubt `.claude/hooks/diag-*` für lokale Diagnose-Hooks.
- `/status`-Command mit graceful-fallback wenn TASKS.md/STATUS.md fehlen.
- Commands `blocked.md`, `escalate.md`, `newapp.md`, `ticket.md` referenzieren jetzt `${CLAUDE_PLUGIN_ROOT}/scripts/` statt der nicht existenten App-lokalen `.claude/scripts/`.

### Migration auf v1.2.0

```bash
# In jeder App:
claude plugin update work-convention@kornmueller-empire

# Einmalig in jeder App git-Hooks installieren:
bash ~/.claude/plugins/cache/kornmueller-empire/work-convention/1.2.0/scripts/install-git-hooks.sh
```

## [1.1.1] — 2026-05-11

### Fixed
- `notify-test.sh` referenzierte alte App-lokale Pfade (`$PROJECT_DIR/.claude/scripts/`). Sibling-Scripts werden jetzt via `$(dirname "$0")/...` aufgerufen — funktioniert nativ aus dem Plugin-Cache.
- `healthcheck.sh` komplett auf neue Plugin-Architektur umgeschrieben: prüft jetzt Plugin-Cache-Files + App-`.env` getrennt.
- `clickup-spiegel.py` Hint-Text korrigiert (verwies auf alten Plugin-Pfad).

## [1.1.0] — 2026-05-10

### Geändert (Breaking)
- **Plugin-Struktur auf neues Claude-Code-Plugin-Format umgestellt:**
  - `.claude-plugin/marketplace.json` als Marketplace-Manifest
  - `plugins/work-convention/.claude-plugin/plugin.json` als Plugin-Manifest
  - Hook-Wiring nun in `plugins/work-convention/hooks/hooks.json` (war: `claude/settings.json`)
  - Hooks referenzieren via `${CLAUDE_PLUGIN_ROOT}` (war: `${CLAUDE_PROJECT_DIR}/.claude/`)
- **Installations-Workflow:** zwei Schritte statt einer
  - `claude plugin marketplace add KornmuellerConsulting/work-convention-plugin`
  - `claude plugin install work-convention@kornmueller-empire`

### Fixed
- Native `claude plugin install` funktioniert jetzt — v1.0.0 hatte non-standard Layout

## [1.0.0] — 2026-05-10

### Hinzugefügt
- Initial-Release: Pattern D (Plugin + Monorepo)
- 14-Paragraphen-Master-CLAUDE.md
- 25 Hooks (Schutz, Identity, Eskalation, Status, Kontext, Konvention)
- 6 Subagents mit Agent-Teams-Coordination
- 9 Slash-Commands
- 3-Layer-Eskalations-Modell mit Hard-Trigger ab Fail #3
- Reviewer-Subagent läuft via UserPromptSubmit-Hook alle 30min
- ClickUp-Custom-Fields werden einmalig per `bootstrap-clickup-fields.py` erstellt
- Slack-Integration via `chat.postMessage` mit Bot-Token
- GitHub-Pages-Status-Dashboard, Refresh alle 5 Min
- Plugin-Audit mit kuratierter Liste + GitHub-Search
- Cleanup-Failed-Bootstrap-Script
- Pre-Push-Test-Hook
- Plugin-Update-Mechanismus
- MIT-License (public Plugin-Repo)
