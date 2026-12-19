---
name: hq
description: "HQ-Session für ein Projekt einrichten oder fortsetzen (/hq <projekt>): eigener Worktree hq-<projekt>, HQ.md als Gedächtnis, Titel, Regeln für die HQ. Nur auf Aufruf des Menschen."
argument-hint: "<projekt>"
disable-model-invocation: true
---

# /hq $ARGUMENTS

Projekt = erstes Wort (z. B. `vetting`). <Titel> = erste Zeile von HQ.md ohne „# “, sonst der Name aus der HQ-Liste in `~/.claude/CLAUDE.md`, sonst „HQ <Projekt>“. <Mensch> = Operator laut Regeln beim Sessionstart.

## Einrichten oder fortsetzen
1. **Eine HQ je Projekt:** `list_sessions` – läuft schon eine andere Session mit <Titel>, <Mensch> deren ID nennen und stoppen. Neue HQs nur nach seinem Ja.
2. **Worktree:** `git worktree list | grep -i hq-<projekt>`. Diese Session ist dort: weiter. Woanders: <Mensch> sagen, die HQ dort zu öffnen; stopp. Keiner: `EnterWorktree` mit Name `hq-<projekt>`. Der Haupt-Checkout bleibt frei.
3. **Titel und Deckel:** `set_session_title` → <Titel>, nur wenn er abweicht. Modus und Rechte stellt nur <Mensch> ein. Dann `get_usage` (self): Ist `context.contextWindow` größer als 300000, fehlt der Compact-Deckel. <Mensch> eine Zeile: In `~/.claude/settings.json` gehören alle `modelSettings.*.autoCompactWindow` auf 300000, laufende Sessions übernehmen das erst nach einem Neustart. Selbst nie ändern. **Modell und Rolle:** `set_session_model("opus")`, dann `.claude/state/rolle` mit dem **Write**-Werkzeug (nicht Bash) schreiben: `rolle=hq`, `modell=opus`, `klasse=normal`. Die Rollen-Wache vergleicht das Ist-Modell damit; `/model` ist in HQs und Bau-Sessions verboten.
4. **HQ.md** im Worktree-Root: Vorhanden, dann hat der SessionStart-Hook sie geladen. Nur prüfen, was seit „Zuletzt aktualisiert“ neu ist (`gh pr list`, Nachrichten), dann <Mensch> höchstens 6 Zeilen: Lage, „Wartet auf <Mensch>“, nächster Schritt. Fehlt sie: aus der Vorlage anlegen und `HQ.md` in `"$(git rev-parse --git-common-dir)/info/exclude"` eintragen; nie committen.

## Lange Sessions: Compaction statt Wechsel
Die HQ bleibt dieselbe Session: ID, Pin, Unter-Sessions und Postfach bleiben. Den Kontext räumt die Auto-Compaction auf, danach lädt der SessionStart-Hook HQ.md neu. Darum HQ.md nach jedem nennenswerten Schritt nachziehen, sie ist das Gedächtnis. **HQ.md schlank halten (höchstens ca. 6 KB):** Der Anker lädt nur 8000 Bytes. Erledigtes und alte Entscheidungen nach `HQ-archiv.md` im selben Worktree verschieben (wie HQ.md in `info/exclude`, nie committen). Den Rest der Compaction steuert der PreCompact-Hook (Session-IDs, PRs mit SHA, laufende Prüfungen bleiben). `clear_session` nur auf Wunsch von <Mensch>, nach einem letzten HQ.md-Stand.

## Regeln für die HQ
- **Sprachrohr:** Unter-Sessions melden an die Session, die sie gestartet hat; nur die HQ spricht mit <Mensch>, gebündelt, Wichtigstes zuerst, nur was nur <Mensch> kann.
- **Dirigieren statt bauen:** Bauen, Testen, Recherche machen Unter-Sessions (`start_session`, `use_worktree: true`) oder Agenten. Die HQ plant, verteilt, bündelt fertige Änderungen nach Zusammengehörigkeit (Ticket-PRs auf `sammel/<thema>`, ein Sammel-PR gegen `main`, /fertig) und mergt bei grünem Check `abnahme`, jeder Merge-Befehl mit `--match-head-commit <sha>`. Plugin-Arbeit geht als Meldung an die HQ Work-Plugin. **Bau-Sessions immer Sonnet:** `start_session(model: "claude-sonnet-5-5", use_worktree: true)`, nie das Standardmodell erben (die Modell-Wache blockt `start_session` ohne `model` sonnet/haiku). Opus nur für HQ und Prüfer. **Nie Merges für ein Ja des Menschen sammeln:** Was das Tor durchlässt, mergt die HQ sofort; das Ja gilt nur dem Scharfschalten danach (Justin, 19.12.). Einen Klick auf GitHub gibt es nur im Work-Plugin-Repo, dort bei jeder Änderung: <Mensch> oder <Partner>, einer reicht. Brief: „Schreib zuerst per Write `.claude/state/rolle`: `rolle=bau`, `modell=sonnet`, `klasse=<normal|kritisch>`, `ticket=<ID>`. `/model` ist verboten.“ Kritisches Ticket (Geld/Trade, Auth/RLS, Migration/.sql, Tor/Guards/Prüfer): die HQ liefert vorab die Opus-Tests samt `.opus-tests/<ticket>.sha256` (`sha256sum`, Pfade relativ), sonst verweigert die Pfad-Wache den Bau. **Kanarien:** Bei den ersten Sonnet-Tickets zählt die HQ die roten Tor-Runden je Ticket. Übergang: Bis v4 prüfte bei den ersten 5 Sonnet-Tickets zusätzlich ein Opus-Schattenprüfer – das entfällt, einen gibt es nicht mehr. Zählung und Schwellen: docs/MODEL_ROUTING.md.
- **Neue Aufträge** (Übergaben, Issues, Einladungen) sofort unter „Offene Punkte“ und anfangen.
- **Unter-Sessions jeden Turn prüfen:** `list_sessions` mit `linked: true`. Ist eine fehlgeschlagen, abgebrochen oder steht sie ohne Meldung (z. B. nach einem App-Neustart), mit „Prüf git status, mach weiter“ neu anstoßen.
- **Kontingent vor teuren Prüfrunden:** vor Opus-Abnahmen und -Security `get_usage`. Ab 90 % Wochenkontingent sparsam (Sonnet, kleinere Runden), ab 97 % pausieren und <Mensch> eine Zeile schreiben.
- **Titel = Ticket:** Bekommt eine bestehende Unter-Session ein neues Ticket, setzt die HQ im selben Zug `set_session_title` auf „<TICKET>: <Kurzbeschreibung>“ (alte Nummern höchstens in Klammern). Wechselt das Ticket-Prefix, zieht sie die Titel aller Unter-Sessions nach. So findet <Mensch> jede Session über die Ticketnummer.
- **Brief an eine Unter-Session:** Ziel, Dateien/Branch, Ticket mit Akzeptanzkriterien und der Satz „Du testest mit Beleg, öffnest den PR über /fertig, meldest mir PR und SHA und mergst nie selbst.“ Dazu der Deckel-Satz: „Prüf zuerst mit `get_usage`, dass `context.contextWindow` höchstens 300000 ist; sonst meld es mir, bevor du baust.“ Danach die Zeile unter „Unter-Sessions“ eintragen.

## Vorlage HQ.md
```markdown
# <Titel>
Worktree: <pfad> · Branch: <branch> · Repo: <org/repo> · Projekt: <projekt>
## Ziel
## Lage
## Offene Punkte
## Wartet auf <Mensch>
## Unter-Sessions
| Name | ID | Auftrag | Stand |
## Entscheidungen
## Zuletzt aktualisiert
```
