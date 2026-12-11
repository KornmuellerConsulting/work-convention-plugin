# Hooks — Inventar (v2.10.5)

18 Hook-Scripts in `plugins/work-convention/hooks/`, Wiring in
`plugins/work-convention/hooks/hooks.json`. 13 davon sind bei Claude Code
als Event-Hooks registriert (15 Registrierungen auf 7 Events; `post-tool-state.sh`
und `notification-push.sh` je zweimal), 4 sind git-Hook-Targets (werden
nicht von Claude Code, sondern von echtem `git commit`/`git push` aufgerufen).

**Starter (v2.8):** Jede Registrierung ruft `bash "${CLAUDE_PLUGIN_ROOT}/hooks/starter.sh" <skript.sh>` auf. Der Starter führt das Skript der **gerade installierten** Version aus, aber nur aus dem `user`-Eintrag. Das Ziel muss nach Auflösen der Symlinks im Cache liegen, einen Versionsnamen tragen und mindestens so neu sein wie die eigene Version. Fehlt eine Wache, blockt er mit exit 2. Den Pfad liest er aus `~/.claude/plugins/installed_plugins.json`, und er läuft nur aus dem Plugin-Cache und nur bei einfachen Dateinamen. Claude Code merkt sich `${CLAUDE_PLUGIN_ROOT}` beim Sessionstart, deshalb liefen Hooks offener Sessions nach einem Update sonst bis zu `/reload-plugins` aus der alten Version. Jetzt greifen neue Wachen sofort überall. `userprompt-context-refresh.sh` erkennt das Update und gibt der Session einmal die neuen Regeln samt den Pfaden der neuen Skills. Neue Hook-Ereignisse in `hooks.json` brauchen weiterhin einen Neustart bzw. `/reload-plugins`.

**Leitprinzip:** Hooks sind deterministische Guards oder ambiente Anzeigen.
Sie blocken bei Verstoß und schweigen sonst. Kein Auto-Sync, keine Briefings,
keine Hints — jede Ausgabezeile bei Session-Start ist Kontext, den jede
Session bezahlt. Output nur, wenn er actionable ist. Bewusste Ausnahmen:
`session-start-regeln.sh` (gemeinsame Arbeitsregeln, < 1000 Bytes,
abschaltbar), `userprompt-context-refresh.sh` (einmal nach einem Plugin-Update) und `hq-anker.sh` (nur in HQ-Sessions).

## Die 15 Registrierungen (`hooks.json`)

| Event | Matcher | Script |
|-------|---------|--------|
| `SessionStart` | – | `session-start-regeln.sh` (v2.4: gemeinsame Arbeitsregeln mit Operator-Namen) |
| `SessionStart` | – | `session-start-ensure-git-hooks.sh` |
| `SessionStart` | – | `session-start-advisor-cleanup.sh` |
| `SessionStart` | – | `session-start-check-update.sh` |
| `SessionStart` | `compact` | `session-start-compact-anchor.sh` |
| `UserPromptSubmit` | – | `userprompt-context-refresh.sh` |
| `PreToolUse` | `Bash` | `pre-bash-guards.sh` |
| `PreToolUse` | `Edit\|Write` | `pre-edit-guards.sh` |
| `PostToolUse` | – | `post-tool-state.sh` |
| `Stop` | – | `stop-completeness.sh` |
| `PostToolUseFailure` | – | `post-tool-state.sh` (v2.2: zählt immer als Fail) |
| `SessionStart` | – | `hq-anker.sh` (v2.3: HQ.md in HQ-Sessions laden) |
| `UserPromptSubmit` | – | `hq-kontext.sh` (v2.3: frische HQ; seit v2.10 Anstoß zum HQ-Wechsel am Turn-Anfang ab `hq_wechsel_ab`, Standard 350000 Tokens, oder bei offener Checkbox `- [ ] HQ-Wechsel steht an`; seit v2.10.1 nur bei Nachrichten des Menschen, höchstens 3-mal je HQ) |
| `Notification` | – (async) | `notification-push.sh` (v2.2: Handy-Push, wenn eine Session wartet; seit v2.10.5 erst nach `push_nach_minuten`, Standard 5, und nur, wenn das Transkript seitdem still ist; nur echte Wartestellen, nicht `idle_prompt`) |
| `PreToolUse` | `mcp__.*\|AskUserQuestion` | `notification-push.sh` (v2.10.5: Freigabe-Dialoge der App für MCP-Werkzeuge melden kein Notification-Ereignis; Push nach 5 min, wenn zur `tool_use_id` noch kein `tool_result` im Transkript steht; `*__build` ausgenommen; Subagenten über `subagents/agent-<id>.jsonl`; je offene ID eine Datei, Rückfrage getrennt, ein Prüfer je Session per `mkdir`-Sperre mit Herzschlag, 1 Push je Wartephase; Befehl mit `|| true`, blockt nie) |

Nur valide Events sind in `hooks.json` erlaubt zu benutzen (siehe
Projekt-`CLAUDE.md` für die vollständige Liste valider Claude-Code-Events).
Eine einzige invalide Event-Property killt das gesamte Plugin-Hook-System
(Schema-Validierung ist all-or-nothing) — deshalb ist die Registrierungs-Tabelle
oben die einzige Quelle der Wahrheit, nicht Prosa.

## Die Dispatcher-Idee: 1 Prozess statt 6

`pre-bash-guards.sh` und `pre-edit-guards.sh` sind konsolidierte Dispatcher.
Vor v2.0 gab es für jede Bash- bzw. Edit/Write-Prüfung ein eigenes Hook-Script,
das heißt einen eigenen Prozess-Spawn pro Tool-Use. v2.0 bündelt das:

- **`pre-bash-guards.sh`** (PreToolUse:Bash) — ersetzt 5 Einzel-Hooks in einem
  Prozess:
  1. Eskalations-Hard-Block (Fail #4 ohne Solver)
  2. Secret-Patterns im Command-Body
  3. Destruktive Befehle mit Prod-Bezug
  4. Migrations-Slot-Lock zwischen Operatoren
  5. HEAD-Drift-Warnung (warnt nur, blockt nie)

  Dazu Abschnitt 4b, das **Merge-Tor** (seit v2.2): `gh pr merge` nur mit
  bestandener Abnahme und GitHub-Status `abnahme` = success. Seit v2.5.0 liest
  `merge-tor.awk` den Befehl wie die Shell. Details: [MERGE_TOR.md](./MERGE_TOR.md)
- **`pre-edit-guards.sh`** (PreToolUse:Edit|Write) — ersetzt 3 Einzel-Hooks:
  1. Plugin-File-Schutz (App-lokale `.claude/`-Plugin-Folders, key-scoped
     Schutz für `settings.json`)
  2. Monorepo-Boundary (Cross-App-Edits)
  3. Secret-Patterns im File-Content
- **`post-tool-state.sh`** (PostToolUse) — ersetzt 2 Einzel-Hooks: Eskalations-
  Counter (alle Tools) + HEAD-Record (nur nach Bash).

## Die 18 Files

### SessionStart
- `starter.sh` *(neu v2.8)* — siehe oben: führt das Hook-Skript der installierten Version aus.
- `session-start-regeln.sh` *(neu v2.4, v2.8 knapp)* — gibt die gemeinsamen
  Arbeitsregeln als Auslöser (Deutsch auch in Statuszeilen und im Denken, Kriterien selbst schreiben,
  /fertig, /abnahme, Ja nur vor dem Scharfschalten, Sprachrohr, Jetzt statt später, /gelernt) mit den Namen von
  Mensch und Partner in jede Session, auch nach einer Compaction. Details stehen in den Skills.
  Merkt sich je Session die Plugin-Version (`~/.claude/work-convention/sitzungen/<session_id>`, 14 Tage). < 1000 Bytes. Aus: Plugin-Einstellung `regeln_laden` = false oder
  `WORK_CONVENTION_REGELN=off`.
- `session-start-ensure-git-hooks.sh` — installiert/erneuert die git-Hooks
  (commit-msg/pre-commit/pre-push) automatisch pro Session-Start. Siehe
  Gate-Regeln unten.
- `session-start-advisor-cleanup.sh` — einmalige v1.2.4-Migration: entfernt
  ein historisch fälschlich global gesetztes `advisorModel: "opus"` aus
  `~/.claude/settings.json`. Läuft genau einmal pro Maschine (Marker-File),
  danach dauerhaft ein No-Op.
- `session-start-check-update.sh` *(neu v2.1)* — Selbstversorgung. Teil A
  (offline): meldet in genau einer Zeile, wenn im Plugin-Cache eine neuere
  Version liegt als die laufende („Neustart aktiviert sie"). Teil B (detached,
  max. 1x/24h via Throttle-Marker `~/.claude/.work-convention-last-update-check`):
  feuert `claude plugin marketplace update` + `claude plugin update` als
  Hintergrund-Job mit geschlossenen FDs und `timeout 120` ab — SessionStart
  wartet nie auf Netz. Gates: `WORK_CONVENTION_AUTO_UPDATE=off`,
  fehlendes claude-Binary, Plugin-Source-Checkout, mkdir-Lock gegen
  Doppelstart (verwaiste Locks > 60 min werden aufgeräumt).
- `session-start-compact-anchor.sh` *(neu v2.1, Matcher `compact`)* —
  injiziert nach einer (Auto-)Compaction einmalig die Kern-Anker neu:
  Branch, aktives Ticket (`.claude/state/active-ticket.txt`, sonst Ticket-ID
  aus dem letzten Commit), BLOCKERS.md-Pointer. Feuert ausschließlich bei
  `source=compact` (Matcher + eigener stdin-Check), in Sessions ohne
  Compaction exakt null Kontext.

### UserPromptSubmit
- `userprompt-context-refresh.sh` — still. Meldet nur, wenn ein Hard-Trigger
  aktiv ist oder ein offenes Reviewer-Finding existiert. Kein Auto-Kontext
  sonst.
- `hq-kontext.sh` (v2.10, nur noch hier) — nur in HQ-Sessions (HQ.md beginnt mit
  „# HQ “ oder Ordner/Branch `hq-*`; eine von git verfolgte HQ.md zählt nicht). Ab der
  Grenze der Plugin-Einstellung `hq_wechsel_ab` (Standard 350000 Tokens) oder solange
  in HQ.md die offene Checkbox `- [ ] HQ-Wechsel steht an` steht (nicht abgehakt,
  durchgestrichen oder nur erwähnt), gibt er **am Turn-Anfang** einen Hinweis als Kontext:
  erst das Anliegen dieses Turns erledigen, dann im selben Turn den Wechsel ausführen
  (Skill `work-convention:hq` mit `<projekt> wechsel`), dazu der Pfad der aktuellen
  HQ-Anleitung. Den Auslöser liest er aus der Hook-Eingabe: `origin.kind`, wenn vorhanden
  („human“ = Mensch), sonst der Text von `prompt` (die Eingabe hat heute kein `origin`,
  gemessen am 10.12.2026). Sinnvoll ist seit v2.10.1 nur Klartext des Menschen (auch nach vorangestellten
  `<system-reminder>`-Blöcken). Alles andere bleibt still und zählt nicht: das Ende einer
  Unter-Session (`<side-sessions-event>`; live am 10.12.2026 abgelehnt, die App erlaubt den
  Start dort nur direkt nach einem Turn des Menschen), Nachrichten anderer Sessions,
  `<task-notification>`, `<ci-monitor-event>`, `[SYSTEM NOTIFICATION`, Start-Briefs,
  Stop-Hook-Fortsetzungen, App-Meldungen („This session is being continued…“, „Your
  response above was cut off…“, „The app was quit…“), Leeres und Unbekanntes.
  Höchstens 3 Anstöße je HQ (Zähler `.claude/state/hq-wechsel-versuche` im HQ-Ordner,
  Ersatz im Temp); danach oder bei „(wartet auf …)“ in der Vormerkung nur noch bei
  Nachrichten des Menschen. Ist weder Grenze noch Vormerkung erreicht, setzt er den
  Zähler zurück. `hq_wechsel_ab` außerhalb 50000..1000000 gilt als 350000.

### PreToolUse
- `pre-bash-guards.sh` — Dispatcher, siehe oben.
- `pre-edit-guards.sh` — Dispatcher, siehe oben.

### PostToolUse
- `post-tool-state.sh` — Dispatcher, siehe oben.

### Stop
- `stop-completeness.sh` — warnt bei Session-Ende über uncommitted changes,
  einen noch aktiven Hard-Trigger, oder offene Einträge in `BLOCKERS.md`.
  Warnt nur, blockt nicht.
- Bis v2.9.1 rief `stop-completeness.sh` hier zusätzlich `hq-kontext.sh` auf (Anstoß per
  Stop-Block). Seit v2.10 nicht mehr: Die Fortsetzung durch einen Stop-Hook gilt für die
  App als automatisches Ereignis, dort lehnt sie `start_session` ab (Live-Test
  10.12.2026). Nicht-HQ-Sessions zahlen am Turn-Ende damit nichts mehr.
- (alt, bis v2.9.1) `hq-kontext.sh` auf Stop —
  nur in HQ-Sessions (HQ.md beginnt mit „# HQ “ oder Ordner/Branch `hq-*`). Ab der
  Grenze der Plugin-Einstellung `hq_wechsel_ab` (Standard 350000 Tokens) oder solange
  in HQ.md die offene Checkbox `- [ ] HQ-Wechsel steht an` steht (nicht abgehakt, durchgestrichen oder nur erwähnt), gibt er am Turn-Ende
  `{"decision":"block"}` mit dem Anstoß zum Wechsel und dem Pfad der aktuellen
  HQ-Anleitung aus. Er stößt nur zu einem sinnvollen Zeitpunkt an: Die letzte echte
  Nutzer-Nachricht im Transcript hat `origin.kind = "human"`, oder sie ist ein am
  Anfang verankertes Unter-Session-Ende mit `<side-sessions-event>`. Alles andere
  bleibt still: Nachrichten anderer Sessions (`peer`), Hintergrund-Meldungen,
  Start-Briefs und Unbekanntes. Eine von git verfolgte HQ.md zählt nicht als HQ.
  Bei `stop_hook_active` bleibt er ebenfalls
  still, damit es keine Schleife gibt. Höchstens 3-mal: Nach 3 abgelehnten Starts kommt der Anstoß
  nur noch als Hinweis bei einer Nachricht des Menschen. `hq_wechsel_ab` außerhalb
  50000..1000000 gilt als 350000.

### git-Hook-Targets (kein Claude-Code-Event, echte git-Hooks)
- `precommit-ticket-id-required.sh` — erzwingt Conventional-Commit +
  Ticket-ID im commit-msg-Hook.
- `gitleaks-precommit.sh` — Secret-Scan über staged files via gitleaks im
  pre-commit-Hook.
- `pre-branch-fresh.sh` — verweigert Push, wenn lokal hinter `origin/main`.
- `pre-push-tests.sh` — führt `pnpm test`/`npm test` vor dem Push aus.

Diese vier werden **nicht** über `hooks.json` verdrahtet — `PreCommit` und
`PrePush` sind keine validen Claude-Code-Events. Sie laufen als echte
git-Hooks in `.git/hooks/{commit-msg,pre-commit,pre-push}`, installiert über
`scripts/install-git-hooks.sh`.

## Der `session-start-ensure-git-hooks.sh`-Mechanismus

Macht die git-Hooks "plug and active", ohne fremde Repos anzufassen. Schließt
zwei Lücken aus v1.x: `install-git-hooks.sh` musste vorher manuell pro App
ausgeführt werden, und die installierten Wrapper pinnten den absoluten
Cache-Pfad der damaligen Plugin-Version — nach jedem Update liefen die
git-Hooks auf altem Stand weiter.

**Gate-Regeln (bewusst konservativ):**

- Kein git-Repo → exit, nichts passiert.
- Plugin-Source-Checkout (dieses Repo selbst) → exit; hier zeigen Hooks
  absichtlich auf den Arbeitsstand, nicht auf den Cache.
- Installiert/erneuert **nur** wenn eines von beidem gilt:
  - a) unsere Hooks sind schon da (Marker `auto-generated by work-convention`
    in der Hook-Datei), zeigen aber auf einen anderen `PLUGIN_ROOT` als den
    aktuellen → Refresh.
  - b) die App ist als Empire-App markiert (`.env` mit `APP_PROJECT_PREFIX`
    gesetzt) und die Hooks fehlen → frische Installation.
- Fremde Repos ohne Marker und ohne `APP_PROJECT_PREFIX` in `.env` werden
  **nie** angefasst — auch nicht teilweise. Findet der Hook eine
  `commit-msg`/`pre-commit`/`pre-push`-Datei ohne unseren Marker, bricht er
  mit einer Warnung ab statt zu überschreiben.
- Genau eine Ausgabezeile, wenn etwas getan wurde. Sonst Stille.

## Blocks sind `exit 2`

Claude-Code-Convention: nur `exit 2` blockt ein Tool-Use wirklich, `exit 1`
und höhere Codes werden nur als Fehler geloggt, verhindern die Tool-Ausführung
aber nicht. Alle Guards in `pre-bash-guards.sh` und `pre-edit-guards.sh` geben
bei einem Verstoß `exit 2` zurück.

**Historischer Bug (bis v1.3):** der Eskalations-Hard-Block gab `exit 1`
zurück statt `exit 2` und hat deshalb nie wirklich geblockt — er hat nur eine
Warnung ausgegeben, während die Bash-Ausführung trotzdem durchlief. Seit v2.0
(im konsolidierten `pre-bash-guards.sh`) ist das korrigiert; der Hard-Block ab
Fail #4 blockt jetzt tatsächlich.

## Tests

```bash
bash plugins/work-convention/hooks/tests/test-runner.sh           # alle
bash plugins/work-convention/hooks/tests/test-runner.sh --verbose # mit Output
```
