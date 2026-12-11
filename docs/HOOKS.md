# Hooks (v3.0)

Lean Core: Ein Hook ist eine deterministische Wache (blockt bei Verstoß, schweigt sonst) oder er existiert nicht. Ausnahmen sind bewusst klein: Regelblock und HQ-Anker beim Sessionstart.

## Claude-Code-Hooks (`hooks/hooks.json`, 8 Registrierungen auf 6 Ereignissen)

| Ereignis | Skript | Was | Bei Fehler |
|---|---|---|---|
| SessionStart (ohne Matcher: startup, resume, clear, compact) | `session-start.sh` | Regelblock (< 1000 Zeichen, abschaltbar), HQ-Anker (`HQ.md` im Worktree `hq-*`), nach Compaction Branch/Ticket/BLOCKERS, git-Hooks aktuell halten; ohne HQ Work-Plugin (alle außer Justin) eine Zeile je Verbrauchsbericht | still |
| SessionStart (`async: true`) | `scripts/usage-bericht.sh auto` | Verbrauchsbericht je Version (PLUGIN-042), höchstens alle 6 h, ohne Modell-Tokens, Zustand in `${CLAUDE_PLUGIN_DATA}` | still |
| UserPromptSubmit | `usage-meldung.sh` | Stellt Verbrauchsberichte aus dem Postausgang genau einmal der HQ Work-Plugin zu (Kopfzeile von HQ.md); in jeder anderen Session sofort still | still |
| PreToolUse `Bash` | `guards.sh bash` | Geheimnisse (Muster + gitleaks), destruktiv mit Prod-Bezug (`prod_kennungen`), Migrations-Slot zwischen Operatoren, Eskalations-Block ab 4 Fehlern | `onFailure: "block"` |
| (aus `guards.sh bash`, bei jedem Befehl mit „merge“ oder `gh … $VAR`) | `merge-komfort.sh` | Repos **ohne** `abnahme.yml` (Übergang): Sperre, fail-closed – jede unklare Form mit gh und merge (`eval`, `sh -c`, `xargs`, `command`, Pfad, Variable, Text), jeder API-Merge, Fork-PRs, kein grüner Status, GitHub nicht erreichbar. Repos **mit** Tor-Workflow: Erinnerung (PR-Nummer, `--match-head-commit`, kein `--admin`), GitHub entscheidet | Übergang: blockt; Tor-Repo: fail-open |
| PreToolUse `Edit\|Write` | `guards.sh edit` | Plugin-Dateien in Apps, `enabledPlugins`/`extraKnownMarketplaces`, Cross-App-Edits, Geheimnisse im Inhalt | `onFailure: "block"` |
| PostToolUse, PostToolUseFailure | `post-tool-state.sh` | Fehlerzähler; ab 3 Hinweis in Claudes Kontext (`additionalContext`) | still |
| Notification (async) | `notification-push.sh` | Push aufs Handy, wenn eine Session auf den Menschen wartet (ntfy) | still |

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
