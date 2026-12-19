# Hooks (v3.0)

Lean Core: Ein Hook ist eine deterministische Wache (blockt bei Verstoß, schweigt sonst) oder er existiert nicht. Ausnahmen sind bewusst klein: Regelblock und HQ-Anker beim Sessionstart sowie die Anweisung für die Compaction-Zusammenfassung (PreCompact, nur bei einer Compaction, unter 1000 Zeichen).

## Claude-Code-Hooks (`hooks/hooks.json`, 11 Registrierungen auf 7 Ereignissen)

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
