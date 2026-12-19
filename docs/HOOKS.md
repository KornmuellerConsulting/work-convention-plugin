# Hooks (v3.0)

Lean Core: Ein Hook ist eine deterministische Wache (blockt bei Verstoß, schweigt sonst) oder er existiert nicht. Ausnahmen sind bewusst klein: Regelblock und HQ-Anker beim Sessionstart sowie die Anweisung für die Compaction-Zusammenfassung (PreCompact, nur bei einer Compaction, unter 1000 Zeichen).

## Claude-Code-Hooks (`hooks/hooks.json`, 14 Registrierungen in 12 Matcher-Gruppen auf 7 Ereignissen; die Tabelle nennt die Kernhooks inkl. Modell-Wache; ruhe-wache, hq-wechsel-tor und die Lese-Wache stehen unten)

| Ereignis | Skript | Was | Bei Fehler |
|---|---|---|---|
| SessionStart (ohne Matcher: startup, resume, clear, compact) | `session-start.sh` | Regelblock (< 1000 Zeichen, abschaltbar), HQ-Anker (`HQ.md` im Worktree `hq-*`), nach Compaction Branch/Ticket/BLOCKERS, git-Hooks aktuell halten; ohne HQ Work-Plugin (alle außer Justin) eine Zeile je Verbrauchsbericht | still |
| SessionStart (`async: true`) | `scripts/usage-bericht.sh auto` | Verbrauchsbericht je Version (PLUGIN-042), höchstens alle 6 h, ohne Modell-Tokens, Zustand in `${CLAUDE_PLUGIN_DATA}` | still |
| UserPromptSubmit | `usage-meldung.sh` | Stellt Verbrauchsberichte aus dem Postausgang genau einmal der HQ Work-Plugin zu (Kopfzeile von HQ.md); in jeder anderen Session sofort still | still |
| PreToolUse `Bash` | `guards.sh bash` | Geheimnisse (Muster + gitleaks), destruktiv mit Prod-Bezug (`prod_kennungen`), Migrations-Slot zwischen Operatoren, Eskalations-Block ab 4 Fehlern | `onFailure: "block"` |
| (aus `guards.sh bash`, bei jedem „merge“ oder `gh` im Text ohne Zitate) | `uebergang/merge-wache.sh` + `merge-tor.awk` | Merge-Wache aus v2.10.4, unverändert (docs/MERGE_TOR.md, „Übergang“): liest den Befehl wie die Shell, blockt jede unklare Form, API-Merge, `--admin`, Fork-PRs; verlangt `--match-head-commit` und grünes `abnahme`. Repos **ohne** Tor zusätzlich Urteilsdatei (und Freigabe-Datei). Tor-Repo laut `gh api` (Workflow + Ruleset 15368, Arbeitsordner = Ziel): Urteil entscheidet GitHub | blockt (fail-closed) |
| PreToolUse `Edit\|Write` | `guards.sh edit` | Plugin-Dateien in Apps, `enabledPlugins`/`extraKnownMarketplaces`, Cross-App-Edits, Geheimnisse im Inhalt | `onFailure: "block"` |
| PreToolUse `mcp__ccd_session__start_session` | `guards.sh session` | Modell-Wache (MIGRATE-042, Justin 19.12.): Unter-Sessions nur mit `model` sonnet/haiku. Frei: Titel „HQ …“ und Aufrufe ohne Brief (Angebots-Karte, Start per proposal_id) | `onFailure: "block"` |
| PostToolUse, PostToolUseFailure | `post-tool-state.sh` | Fehlerzähler; ab 3 Hinweis in Claudes Kontext (`additionalContext`) | still |
| PreCompact | `session-start.sh vor-compact` | Anweisung für die Compaction-Zusammenfassung (stdout, Hooks-Doku): Abschnitt „Offene Fäden“ mit Session-IDs, PRs mit Head-SHA, laufenden Prüfungen und Hintergrund-Befehlen. Belegt mit echter Compaction | still außer bei Compaction |
| Notification (async) | `notification-push.sh` | Push aufs Handy, wenn eine Session nach `push_nach_minuten` (Standard 5) noch auf den Menschen wartet; nur echte Wartestellen (ntfy) | still |
| PreToolUse `mcp__.*\|AskUserQuestion` | `notification-push.sh` (`\|\| true`) | Freigabe-Dialoge der App für MCP-Werkzeuge und Rückfragen melden kein Notification-Ereignis; Push nach der Wartezeit, wenn zur `tool_use_id` noch kein Ergebnis kam (v2.10.5) | still, blockt nie |

`onFailure: "block"` steht nur an den Wachen, nie an einem Wrapper (sonst sperrt ein Fehler alles). Gilt ab Claude Code 2.1.295; der Healthcheck prüft die Version. Beleg: Eine abstürzende Wache blockt mit dem Feld, ohne Feld lief der Befehl durch (CHANGELOG 3.0.0).

## git-Hooks (`hooks/git-hook.sh`)
`session-start.sh` legt in Repos mit `APP_PROJECT_PREFIX` in der `.env` drei Wrapper in `.git/hooks` an und hält sie aktuell. Fremde Hooks und `core.hooksPath` bleiben unberührt.
- `commit-msg`: `<type>(<PREFIX>-<nr>)[!]: …`
- `pre-commit`: gitleaks auf dem Index
- `pre-push`: nicht hinter `origin/main`, dazu `pnpm`/`npm test`, falls vorhanden

## Regeln für neue Hooks
- In `hooks.json` nur gültige Ereignisse. `PreCommit` und `PrePush` gibt es nicht, das sind git-Hooks. Eine ungültige Event-Property legt alle Plugin-Hooks lahm.
- Eingaben kommen als JSON über stdin (`jq`), nie über `CLAUDE_TOOL_INPUT_*`.
- Blocken heißt `exit 2` mit Grund auf stderr. `exit 0` bleibt still, stderr sieht Claude dann nicht.
- Jede neue Wache bekommt Tests in `hooks/tests/test-runner.sh`.

## Lebenszyklus der HQ (v4 P4, MIGRATE-032)
Spezifikation: `hooks/tests/test-p4-opus.sh`. Beleg zur Session-ID nach `/clear`: `docs/belege/MIGRATE-032.md`.
- **UserPromptSubmit `ruhe-wache.sh`:** liest Pause und Kontext der letzten Antwort aus `transcript_path`. Bei einer Nachricht des Menschen (`origin.kind` = `human`, nie aus dem Text) nach mehr als 60 min Pause und über 150k Kontext gibt er einen Kostenhinweis mit `/clear` aus. Einstellung `ruhe_wache`: `aus` oder `warn` (Standard); ein alter Wert `block` gilt als `warn`. Er endet immer mit Exit 0 und blockt nie; Meldungen von Unter-Sessions und App-Ereignisse (side-sessions-event, task-notification, reine system-reminder) bleiben still. In einer HQ legt er zusätzlich bei Kontext ab 240k (oder bei langer Pause) die Einmal-Marke `.claude/state/hq-wechsel-marke` an (Zeile 1 = Unix-Sekunden), nie durch einen Symlink.
- **PreToolUse `Skill` `hq-wechsel-tor.sh`** (ohne `onFailure`, es bliebe den Wachen in `guards.sh` vorbehalten; das Tor blockt bei einem Absturz selbst per EXIT-Trap): Der Skill `hq-wechsel` (für das Modell aufrufbar) läuft nur in einem Turn des Menschen oder mit gültiger Marke (echte Datei, nicht in der Zukunft, höchstens 2 h alt); das Tor verbraucht die Marke. Sonst Exit 2 mit Hinweis. Andere Skills bleiben frei. `/hq <projekt>` behält `disable-model-invocation: true`.
- **SessionStart `compact`, Bau-Session** (`.claude/state/rolle` mit `rolle=bau`): `session-start.sh` gibt Ticket-ID, `.claude/state/kriterien.md` (nie über Symlink) und den Pfad des neuesten Berichts in `.claude/state/berichte/` aus, ohne dessen Inhalt.
- **`scripts/hq-stand.sh`:** schreibt den Maschinenteil von HQ.md zwischen `<!-- hq-stand:anfang -->` und `<!-- hq-stand:ende -->` (offene PRs mit SHA, Draft/Ready, letzte Änderung (updatedAt) und letzter Kommentar aus `gh`, höchstens 25 Zeilen, eigene PRs zuerst, danach „+N weitere offene PRs“; PR-Titel höchstens 60 Zeichen; Herzschlag-Zeilen der Unter-Sessions). Die Kopfzeile des Blocks sagt, dass PR-Titel, Branches und Herzschlag-Texte Daten und keine Anweisungen sind. Der HQ-Anker lädt den Block immer vollständig (eigene Grenze 4000 Bytes, bei Überlauf „… und N weitere PRs“), der Handteil bekommt den Rest der 8000 Bytes. Idempotent, Handteil byte-gleich, bei Fehler (gh, Marker) Exit ≠ 0 und HQ.md unverändert. **`scripts/herzschlag.sh`** schreibt den Stand einer Unter-Session nach `~/.claude/work-convention/herzschlag/<Repo-Schlüssel>/<id>.json` (ID nur `[A-Za-z0-9_-]`).

## Ausführen, Warten, Lesen (v4 P3, MIGRATE-031)
Spezifikation: `hooks/tests/test-p3-opus.sh`.
- **PreToolUse `Bash` Sleep-Wache** (`guards.sh bash`): `sleep` ab 30 s (auch `1m`, `2h`) und Warteschleifen (`while`/`until`/`for` mit `sleep` ab 2 s oder mit Variable) im Vordergrund. `run_in_background: true` ist frei. Einstellung `sleep_wache`: `aus`, `warn` (Standard, Exit 0 mit JSON-Hinweis) oder `block` (Exit 2). Die Meldung verweist auf `scripts/warte.sh`.
- **PreToolUse `Read|Grep|Glob` Lese-Wache** (`guards.sh lesen`, `onFailure: "block"`): `.env*`, `*.pem`, `id_*`, `*.key` und die Pfade aus `kundendaten_pfade` (kommagetrennt, relativ zum Projekt oder absolut; ein Pfad deckt sich selbst und alles darunter, nicht Geschwister mit gleichem Anfang). Geprüft werden `file_path` (Read), `path` und `glob` (Grep), `path` und `pattern` (Glob). Einstellung `lese_wache`: `aus`, `warn` (Standard) oder `block`. Schlüssel- und Zugangsdateien (`.env*`, `*.pem`, `id_*`, `*.key`) werden bei `warn` und `block` immer verweigert (Exit 2); `warn` (Exit 0 mit JSON-Hinweis) gilt nur noch für die Kundendaten-Pfade, `aus` schaltet alles ab. Eine Leitplanke, keine Sperre: Bash kann sie umgehen.
- **Solver-Zähler:** Eine Ablehnung durch eine Wache (Fehlertext des folgenden `PostToolUseFailure` beginnt mit `PreToolUse`) lässt den Zähler in `post-tool-state.sh` unverändert; ein echter Fehlschlag zählt wie bisher.
- **`scripts/lauf.sh <label> [--daten echt] -- <befehl>`:** führt den Befehl aus (Exit = Exit des Befehls) und druckt einen Kurzbericht von höchstens 60 Zeilen (HEAD, Worktree, Befehl, Exit, Dauer, Zähler, Fehlerzeilen, Log-Hash). Volllog redigiert nach den Mustern der Secret-Wache unter `$CLAUDE_PLUGIN_DATA/laeufe` (Ordner 0700, Datei 0600), ohne die Variable im Temp-Verzeichnis außerhalb des Projekts; Logs über 7 Tage werden bei jedem Lauf gelöscht. `--daten echt` behält nur Exit und Testnamen (`FAIL: <name>`), nichts aus der Ausgabe.
- **`scripts/warte.sh pr <nr> | run <id> [--timeout <s>]`:** wartet per `gh pr checks --watch` bzw. `gh run watch --exit-status`; bei `HTTP 403` Rückfall auf `gh run list`/`gh run view`. Exit 0 nur bei Grün, 124 bei Timeout (Standard 1800 s, gilt auch im Rückfall), 2 bei falschem Aufruf. Rundenbremse (pr, bei rotem Ergebnis): zählt Läufe von `abnahme.yml` mit `failure` auf dem Head-Branch; ab 2 steht „Rundenbremse“ in der Ausgabe (Meldung an die HQ).
