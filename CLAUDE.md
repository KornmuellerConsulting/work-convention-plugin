# work-convention-plugin

Claude-Code-Plugin-Marketplace für das Kornmueller-Consulting-Empire (Patrick + Justin). Liefert model-gepinnte Subagents, selbstinstallierende git-Hooks, Secret/Prod-Guards und das 3-Layer-Eskalations-Modell für alle Apps im Empire.

**Lean-Core-Prinzip (v2.0):** Jede Zeile Session-Output und jedes Kontext-Snippet wird in *jeder* Session bezahlt. Hooks sind entweder deterministische Guards (blocken bei Verstoß, schweigen sonst) oder sie existieren nicht. Kein Briefing, keine Hints, kein Auto-Sync zu externen Diensten. Bewusste Ausnahmen: die gemeinsamen Arbeitsregeln (`session-start-regeln.sh`, < 2000 Zeichen, abschaltbar) und der HQ-Anker in HQ-Sessions.

## Architektur (Pattern D)

Public Plugin-Repo + private Apps-Repo. Beide bei `KornmuellerConsulting` auf GitHub.

- **Dieser Repo (work-convention-plugin):** public, MIT, enthält das Plugin
- **Sibling-Repo (apps):** private, enthält die Empire-Apps die das Plugin nutzen
- Plugin wird per Marketplace-System installed: `claude plugin install work-convention@kornmueller-empire`

## Repo-Struktur

```
.claude-plugin/marketplace.json    Marketplace-Katalog (1 Plugin)
plugins/work-convention/
  .claude-plugin/plugin.json       Plugin-Manifest
  hooks/hooks.json                 Hook-Wiring (15 Registrierungen auf 7 Events)
  hooks/*.sh                       18 Hook-Scripts (Starter + 3 Dispatcher + 4 git-Hook-Targets + 10 einzelne)
  hooks/merge-tor.awk              Shell-Leser des Merge-Tors (von pre-bash-guards.sh genutzt)
  agents/*.md                      9 Subagents, alle mit Model-Pin (docs/MODEL_ROUTING.md)
  skills/<name>/SKILL.md           10 Skills (hq, lagebild, fertig, ticket, uebergabe, aufraeumen, tagesstart, gelernt, abnahme, escalate)
  scripts/                         install-git-hooks.sh, healthcheck.sh, statusline.sh, notify.sh-Familie, hq-alt.sh (HQ-Wechsel: alten Ordner verschieben)
templates/                         CLAUDE.md, BLOCKERS/DECISIONS-Templates für Apps
docs/                              MODEL_ROUTING.md, HOOKS.md, STATUSLINE.md, ESCALATION.md, etc.
```

## Hook-Mechanik (kritisch)

Claude Code lädt Hooks aus `hooks/hooks.json`. **Eine einzige invalide Event-Property kills das gesamte Plugin-Hook-System** (Schema-Validierung ist all-or-nothing). Daher dürfen in `hooks.json` ausschließlich diese Events stehen:

```
SessionStart, SessionEnd, UserPromptSubmit, UserPromptExpansion,
PreToolUse, PostToolUse, PostToolUseFailure, PostToolBatch,
Notification, Stop, StopFailure,
SubagentStart, SubagentStop,
PreCompact, PostCompact,
PermissionRequest, PermissionDenied,
Setup, TeammateIdle, TaskCreated, TaskCompleted,
Elicitation, ElicitationResult, ConfigChange,
WorktreeCreate, WorktreeRemove,
InstructionsLoaded, CwdChanged, FileChanged
```

**`PreCommit` und `PrePush` sind KEINE validen Claude-Code-Events.** Diese sind als echte git-Hooks via `scripts/install-git-hooks.sh` zu installieren, nicht in `hooks.json`.

## Tool-Input Mechanik (kritisch)

Claude Code übergibt Tool-Input via **stdin als JSON**, nicht als Env-Vars. Alle Hooks die Tool-Input brauchen parsen via jq:

```bash
INPUT=$(cat 2>/dev/null || echo '{}')
CMD=$(echo "$INPUT" | jq -r '.tool_input.command // empty' 2>/dev/null)
FILE=$(echo "$INPUT" | jq -r '.tool_input.file_path // empty' 2>/dev/null)
CONTENT=$(echo "$INPUT" | jq -r '.tool_input.new_string // .tool_input.content // empty' 2>/dev/null)
EXIT=$(echo "$INPUT" | jq -r '.tool_response.exit_code // 0' 2>/dev/null)
TOOL=$(echo "$INPUT" | jq -r '.tool_name // empty' 2>/dev/null)
```

**Niemals `${CLAUDE_TOOL_INPUT_*}` env-vars verwenden** — die existieren in der aktuellen Claude Code Version nicht.

## Pfad-Variablen

- `${CLAUDE_PLUGIN_ROOT}` — Plugin-Cache-Pfad, in hooks/commands/skills/agents verfügbar
- `${CLAUDE_PROJECT_DIR}` — App-Verzeichnis, immer verfügbar
- App's `.env` muss bei Bedarf vom Script selbst gesourced werden: `[ -f "$CLAUDE_PROJECT_DIR/.env" ] && { set -a; source "$CLAUDE_PROJECT_DIR/.env"; set +a; }`

## Aktuelle Version

**v2.10.5** (2026-12-11) — Push bei wartender Freigabe (PLUGIN-039): `notification-push.sh` pusht erst nach 5 min und nur, wenn die Session noch wartet. Neu auch am PreToolUse von MCP-Werkzeugen und AskUserQuestion: Freigabe-Dialoge der App (z. B. `preview_start`) lösen kein Notification-Ereignis aus, MACP-007 hing so 173 min. Wartezeit per Einstellung `push_nach_minuten` (0–120, Standard 5) für Rückfragen und App-Freigaben, `idle_prompt` meldet nicht mehr (PLUGIN-041, KCHQ-104). Plugin-Arbeit geht als Meldung an die HQ Work-Plugin, die baut, abnimmt und mergt (PLUGIN-040).

Davor **v2.10.4** (2026-12-11) — Merge-Wache mit Positivliste statt Shell-Nachbau (PLUGIN-033): Eine Erwähnung des PR-Merge-Befehls ist nur frei, wenn der ganze Befehl einer festen Form entspricht (Datenbefehle, `'…'`, `<<'EOF'`, Kommentarzeilen, keine Sonderzeichen sonst). Commit- und PR-Texte mit Erwähnung über `git commit -F - <<'EOF'` bzw. `--body-file - <<'EOF'`. Dazu geschlossen: zsh `<0-1>`, maskiertes gh und `$G` in ausgeführtem Text. Texte zu Freigabe und Herkunft geschärft (PLUGIN-034): Regelblock nennt beide Ja-Fälle, Abnahme nimmt „Merge = Scharfschalten“ im Zweifel an, Security meldet destruktive Migrationen immer, „im Zweifel mit HQ“.

Davor **v2.10.3** (2026-12-11) — Agents auf Stand (PLUGIN-028): `reviewer` von Haiku auf Sonnet (der 30-Minuten-Takt ist seit v2.0 weg, er läuft nur noch auf Abruf), `security-reviewer` auf Denkstufe `xhigh`. MODEL_ROUTING.md mit heutigem Prüfskript (9 Agents, prüft auch ungültige `effort:`-Werte), `scout` gestrichen. Roter Security-Befund vor dem Merge: beheben und neu prüfen statt Ja des Menschen (PLUGIN-030). Abnahme ohne HQ: Eine Einzelsession startet Abnahme und Security selbst als Subagenten mit frischem Kontext und mergt nach BESTANDEN (PLUGIN-031). Die bestandene Abnahme ist das Ja zum Merge, auch für Plugin- und Prod-Code; ein Ja des Menschen nur vorm Scharfschalten (erster Versand, Zahlungen/Trades, Daten löschende Prod-Migration), neues Feld `scharfschalten_ja` (PLUGIN-032). Bündel schließen bei 5, bei Dringendem oder wenn nichts mehr nachkommt, nie auf künftige Arbeit warten (Nachtrag PLUGIN-025).

Davor **v2.10.2** (2026-12-11) — Sammel-PR: PLUGIN-023 alter HQ-Ordner wird beim Wechsel als Ganzes in die Sicherung verschoben (`scripts/hq-alt.sh verschieben`, 30 Tage, `aufraeumen`), statt geprüft und gelöscht zu werden; Schritt 9 der alten HQ entfällt. PLUGIN-024: Wer baut, prüft nie sich selbst; die HQ (= Mutter-Session) startet Abnahme und Security, sagt Ja oder Nein, mergt und fragt den Menschen bei Freigaben selbst. PLUGIN-025: Änderungen gebündelt als Sammel-PR (ein Commit je Ticket, Merge ohne Squash, ein Versionssprung); einzeln nur Reparaturen und Außenwirkung. PLUGIN-026: Beim Wechsel bekommen alle Unter-Sessions (HQ.md-Tabelle und linked) die neue ID, die neue HQ leitet in 3a selbst noch einmal um. PLUGIN-027: `hq-anker.sh` lädt eine HQ.md nur, wenn Branch und Worktree in Zeile 2 passen.

Davor **v2.10.1** (2026-12-10) — HQ-Wechsel: nur noch Klartext des Menschen stößt an (`<side-sessions-event>`-Turns live abgelehnt), weitere App-Texte gelten als fremd. Schritt 9 sichert den Index (`index.patch`, Status AD), Sicherungsordner ohne `-p`, Aufräumen nur `<projekt>-hq-alt-*`, Branch aus Zeile 2 geprüft, Positivliste verwirft Geheimnis-Dateinamen auch in `node_modules/`.

Davor **v2.10.0** (2026-12-10) — HQ-Wechsel zuverlässig: `hq-kontext.sh` stößt am Turn-ANFANG an (UserPromptSubmit: erst das Anliegen, dann im selben Turn wechseln), nur bei Turns des Menschen oder nach dem Ende einer eigenen Unter-Session (Auslöser aus `prompt`/`origin.kind`), höchstens 3-mal je HQ. Kein Stop-Block mehr (die App lehnt `start_session` in Stop-Fortsetzungen ab), `stop-completeness.sh` ruft ihn nicht mehr auf. Dazu die Review-Punkte zu #27 (Positivliste scheitert mit git, detached HEAD, Stimmigkeitsprüfung).

Davor **v2.9.1** (2026-12-10) — HQ-Wechsel gehärtet: Hook findet die HQ in App-Worktree-Sessions (cwd + passender Transcript-Ordner, weil `CLAUDE_PROJECT_DIR` dort auf den Haupt-Checkout zeigt), Positivliste ignorierter Dateien als Befehl, Zeile 2 von HQ.md (Session-ID · Worktree · Branch) für die Stimmigkeitsprüfung, Sicherung mit Basis-Stand.

Davor **v2.9.0** (2026-12-10) — HQ-Wechsel automatisch im Hintergrund: ab `hq_wechsel_ab` (Standard 350000 Tokens) stößt `hq-kontext.sh` über den bestehenden Stop-Hook (`stop-completeness.sh`, wirkt ohne Neustart) den Wechsel am Turn-Ende an, nur zu einem sinnvollen Zeitpunkt (Mensch oder Unter-Session-Ende). Dann neue HQ starten, alte sofort entpinnen, sichern und archivieren, die neue HQ löscht den alten Ordner. HQ-Erkennung an der Kopfzeile von HQ.md, keine Startkarte mehr.

Davor **v2.8.1** (2026-12-10) — Starter protokolliert Rückfälle, Healthcheck prüft das Installationsformat, Plugin-PRs an Hooks/Skills/Agents/Skripten brauchen das Ja.

Davor **v2.8.0** (2026-12-10) — Plugin-Updates wirken sofort in laufenden Sessions (`hooks/starter.sh` + Regeln einmal nachgereicht), Regeltext auf ~700 Zeichen, `/gelernt` bringt Korrekturen als PR ins Plugin, `github-merge-tor.sh` zählt über alle Seiten, Healthcheck ohne feste Zahlen.

Davor **v2.7.4** (2026-12-10) — HQ-Wechsel: Anzeigename als `<Titel>` statt „HQ <Projekt>“, Vorbedingung (HQ.md-Kopfzeile + Titel), Auslöser nur hq-kontext oder `/hq … wechsel`, Turn-Regel korrigiert.

Davor **v2.7.3** (2026-12-10) — HQ-Wechsel: neue HQ ruft den HQ-Skill per Skill-Werkzeug auf (Aufruf-Sperre entfernt, Schutzsatz in der Beschreibung).

Davor **v2.7.2** (2026-12-10) — Merge-Wache erkennt Shells, die Text neu einlesen (`eval`, `bash -c` …), und schlafenden Code für die Rechenauswertung (`let`, `(( ))`, `${a[…]}`); Commit- und PR-Texte per `<<'EOF'` bleiben frei.

Davor **v2.7.1** (2026-12-10) — HQ-Wechsel nur in einem Turn des Menschen (sonst lehnt die App `start_session` ab), Rückbau bei gescheiterter Kopie vollständig und ohne Wettlauf.

Davor **v2.7.0** (2026-12-10) — HQ-Wechsel als ein Paket: Die alte HQ bereitet vor, dann laufen Abgeben, Losschicken, Abkoppeln, Pin umsetzen und Selbst-Archiv in einem Zug, ohne Warten auf die neue HQ.

Davor **v2.6.0** (2026-12-10) — `/hq <projekt> wechsel` archiviert die abgelöste HQ selbst, sobald die neue „HQ übernommen“ meldet. Die neue HQ bekommt dafür einen eigenen Worktree, HQ.md zieht mit.

Davor **v2.5.2** (2026-12-10) — Merge-Wache ohne Fehlalarm bei „merge“ nur im Pfad (`$var`- und `[`-Befehle).

Davor **v2.5.1** (2026-12-10) — Migrations-Slot läuft über das Datei-Alter ab statt per Hintergrund-`sleep 1800` (kein Prozess-Leck mehr).

Davor **v2.5.0** (2026-12-10) — Merge-Wache gehärtet: liest den Befehl wie die Shell (`hooks/merge-tor.awk`, Differenztest gegen bash/zsh), verlangt zusätzlich den GitHub-Status `abnahme` = success, verlangt bei jedem Merge PR-Nummer und `--match-head-commit <sha>`, blockt Umgehungen (eval/`bash -c`/env/xargs/Variable/Alias, API-Merge, `--admin`, fehlendes jq) und schlägt nicht mehr auf Befehlsteile nach dem Merge an. Arbeitsregeln: Deutsch auch im sichtbaren Denken.

Davor **v2.4.0** (2026-12-10) — Ein Plugin für zwei: gemeinsame Arbeitsregeln per SessionStart-Hook (`session-start-regeln.sh`, Operator-Name aus `operator`), Skills personenneutral (`<Mensch>`/`<Partner>`), Healthcheck prüft Modell Opus + Aufwand hoch.

Davor **v2.3.1** (2026-12-10) — Merge-Wache findet PR und Urteil auch außerhalb des Ziel-Repos (`-R`/`--repo`, PR-URL, `cd … &&`, zentraler Urteils-Ordner `~/.claude/work-convention/abnahme/`); HQ-Kontext-Hinweis sagt „gemessen“ und zählt nach `/compact` nicht mehr die alte usage.

Davor **v2.3.0** (2026-12-10) — HQ-Anker (HQ.md beim Start/nach Compaction), HQ-Kontext-Hinweis + `/hq wechsel`.

Davor **v2.2.0** (2026-12-10) — Skills statt Commands, `userConfig`, ntfy-Push, aktuelle Secret-Muster, Prod-Kennungen, Fix: PostToolUseFailure zählt für die Eskalation. Agenten: +tester, +security-reviewer, +abnahme, −scout. **Merge-Tor:** kein Merge ohne bestandene Abnahme ([docs/MERGE_TOR.md](./docs/MERGE_TOR.md)).

Davor **v2.1.0** (2026-07-21) — Tacho & Selbstversorgung. Statusline-Tacho
(`scripts/statusline.sh`, Opt-in via [docs/STATUSLINE.md](./docs/STATUSLINE.md) —
Claude Code kann keine Plugin-Statusline-Defaults, empirisch verifiziert),
Self-Update-Hook (`session-start-check-update.sh`, 1x/24h detached, Gate
`WORK_CONVENTION_AUTO_UPDATE=off`), Compact-Anker
(`session-start-compact-anchor.sh`, Matcher `compact`: Branch/Ticket/BLOCKERS
nach Compaction). hooks.json: 7 → 9 Registrierungen.

Davor v2.0.0 (2026-07-20) — Lean Core: 27 Hooks → 11 (drei konsolidierte
Dispatcher), 9 Commands → 1, ClickUp/Slack-Spiegel raus, Briefing/Hints raus,
git-Hooks selbstinstallierend. Dabei gefixt: der Eskalations-Hard-Block gab
`exit 1` zurück und hat deshalb nie real geblockt. Davor v1.3.0 —
Model-Routing: jeder Subagent mit explizitem `model:`-Pin
([docs/MODEL_ROUTING.md](./docs/MODEL_ROUTING.md)).

Siehe [CHANGELOG.md](./CHANGELOG.md) für die volle History.

## Plugin-Update-Workflow

```bash
# 1. Änderungen lokal machen
cd ~/Documents/Kornmueller/work-convention-plugin

# 2. Commit (Format unten beachten)
git add -A
git commit -m 'fix(MIGRATE-NNN): kurze Beschreibung'

# 3. Push + Tag
git push origin main
git tag vX.Y.Z
git push --tags

# 4. In jeder App updaten
cd ~/Documents/Kornmueller/apps/apps/<app-name>
claude plugin marketplace update kornmueller-empire
claude plugin update work-convention@kornmueller-empire

# 5. Seit v2.8 nicht mehr nötig: Auto-Update holt die Version, starter.sh führt in
#    offenen Sessions sofort die neuen Hooks aus. Nur NEUE Hook-Ereignisse in
#    hooks.json brauchen einen Neustart bzw. /reload-plugins.
```

## Commit-Format

Conventional Commits + Ticket-ID (vom `precommit-ticket-id-required.sh` enforced via git-Hook):

```
<type>(<PREFIX>-<nr>): <description>
<type>(<PREFIX>-<nr>)!: <description>   (breaking)
```

Plugin-eigene Tickets: `MIGRATE-NNN` (für Plugin-Architektur-Changes) oder `PLUGIN-NNN` (für Plugin-Bugfixes).

## Test-Workflow

Vor jedem Release:

1. **Lokal validieren**: alle Manifest-JSONs müssen valid sein
   ```bash
   python3 -m json.tool .claude-plugin/marketplace.json > /dev/null
   python3 -m json.tool plugins/work-convention/.claude-plugin/plugin.json > /dev/null
   python3 -m json.tool plugins/work-convention/hooks/hooks.json > /dev/null
   ```
2. **Healthcheck in Test-App ausführen**:
   ```bash
   cd ~/Documents/Kornmueller/apps/apps/notification-test
   bash ~/.claude/plugins/cache/kornmueller-empire/work-convention/<version>/scripts/healthcheck.sh
   ```
3. **Hook-Loader-Check**:
   ```bash
   claude -d hooks --debug-file /tmp/claude-debug.log
   # → /exit
   grep -iE "registered.*hooks|hook.*load|sessionstart" /tmp/claude-debug.log
   ```
   Erwartung: `Registered 15 hooks from 1 plugins` (Stand v2.10.5). Wenn 0: invalid Event in hooks.json.

## Debugging

**Plugin-Hook feuert nicht?** → `claude -d hooks --debug-file /tmp/claude-debug.log` und nach "Failed to load hooks" suchen. Häufigster Bug: invalide Event-Property in hooks.json.

**Tool-Input ist leer im Hook?** → Hook auf stdin-JSON-Parsing umstellen statt env-vars.

**Sub-Script nicht gefunden?** → `${CLAUDE_PLUGIN_ROOT}` in hooks, `$(dirname "${BASH_SOURCE[0]}")` in scripts die sich selbst aufrufen.

**.env-Variablen nicht in Hook sichtbar?** → Hook muss selbst sourcen: `[ -f "$CLAUDE_PROJECT_DIR/.env" ] && { set -a; source "$CLAUDE_PROJECT_DIR/.env"; set +a; }`.

## Operator-Identitäten

| Person  | Operator-String | GitHub               |
|---------|-----------------|----------------------|
| Patrick | `patrick`       | @patrick-kornmueller |
| Justin  | `justin`        | @JustinGoermez       |

Beide gleichberechtigt, beide Admin im Plugin-Repo + Apps-Repo. Im App-Workflow setzt `CURRENT_OPERATOR=patrick` oder `justin` in der jeweiligen `.env` der App fest wer gerade arbeitet.

## Working Agreement

Siehe `docs/WORKING_AGREEMENT.md`. Kern:

- **Conventional Commits + Ticket-ID** (per git-Hook enforced, installiert sich seit v2.0 selbst)
- **DECISIONS.md ist Append-Only** (keine History-Rewrites; von Claude direkt gepflegt, nicht von Hooks)
- **Layer-Eskalation** (3+ Fails → Solver-Subagent; Fail #4 ohne Solver → echter Hard-Block, exit 2)
- **Plugin-Files nicht direkt in der App editieren** (`pre-edit-guards.sh` blockt)

## Wichtige NICHTs

- ❌ **Nicht** im Plugin-Cache (`~/.claude/plugins/cache/...`) editieren — wird beim nächsten Update überschrieben
- ❌ **Nicht** `PreCommit`/`PrePush` in `hooks.json` einfügen — kills das ganze Hook-System
- ❌ **Nicht** App-spezifische Tokens oder Identifier in den Plugin-Code packen — der Repo ist public
- ❌ **Nicht** `npm run build` o.ä. im Plugin-Repo — es ist kein Build-Tool, nur Konventionen-Distribution
