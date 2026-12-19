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
3. **Titel und Deckel:** `set_session_title` → <Titel>, nur wenn er abweicht. Modus und Rechte stellt nur <Mensch> ein. Dann `get_usage` (self): Ist `context.contextWindow` größer als 300000, fehlt der Compact-Deckel. <Mensch> eine Zeile: In `~/.claude/settings.json` gehören alle `modelSettings.*.autoCompactWindow` auf 300000 (Obergrenze; Ziel-Deckel der HQ 250000, einer Bau-Session 200000, per `/autocompact` bzw. `autoCompactWindow`), laufende Sessions übernehmen das erst nach einem Neustart. Selbst nie ändern. **Modell und Rolle:** `set_session_model("opus")`, dann `.claude/state/rolle` mit dem **Write**-Werkzeug (nicht Bash) schreiben: `rolle=hq`, `modell=opus`, `klasse=normal`. Die Rollen-Wache vergleicht das Ist-Modell damit; `/model` ist in HQs und Bau-Sessions verboten.
4. **HQ.md** im Worktree-Root: Vorhanden, dann hat der SessionStart-Hook sie geladen. Nur prüfen, was seit „Zuletzt aktualisiert“ neu ist (`gh pr list`, Nachrichten), dann <Mensch> höchstens 6 Zeilen: Lage, „Wartet auf <Mensch>“, nächster Schritt. Fehlt sie: aus der Vorlage anlegen und `HQ.md` in `"$(git rev-parse --git-common-dir)/info/exclude"` eintragen; nie committen.

## Lange Sessions: Compaction und Neuaufbau
Die HQ bleibt dieselbe Session: ID, Pin, Unter-Sessions und Postfach bleiben. Den Kontext räumt die Auto-Compaction auf, danach lädt der SessionStart-Hook HQ.md neu. Darum HQ.md nach jedem nennenswerten Schritt nachziehen, sie ist das Gedächtnis. **HQ.md schlank halten (höchstens ca. 6 KB):** Der Anker lädt nur 8000 Bytes. Erledigtes und alte Entscheidungen nach `HQ-archiv.md` im selben Worktree verschieben (wie HQ.md in `info/exclude`, nie committen). Den Rest der Compaction steuert der PreCompact-Hook (Session-IDs, PRs mit SHA, laufende Prüfungen bleiben). **Neuaufbau löst die HQ selbst aus, nie <Mensch>:** Bei Themenende oder nach mehr als 60 min Pause zieht sie HQ.md nach, lässt `hq-stand.sh` laufen (Maschinenteil: PRs mit SHA, Herzschlag der Unter-Sessions) und ruft den Skill `hq-wechsel` (`clear_session`, danach lädt der Hook HQ.md neu; App-Session-ID bleibt, CLI-ID wechselt, Beleg docs/belege/MIGRATE-032.md). Der Skill läuft nur mit der Marke der Ruhe-Wache (Kontext ab 240k, 250000 ist der Deckel der HQ) oder in einem Turn von <Mensch>.

## Regeln für die HQ
- **Sprachrohr:** Unter-Sessions melden an die Session, die sie gestartet hat; nur die HQ spricht mit <Mensch>, gebündelt, Wichtigstes zuerst, nur was nur <Mensch> kann.
- **Dirigieren statt bauen:** Bauen, Testen, Recherche machen Unter-Sessions (`start_session`, `use_worktree: true`) oder Agenten. Die HQ plant, verteilt, bündelt fertige Änderungen nach Zusammengehörigkeit (Ticket-PRs auf `sammel/<thema>`, ein Sammel-PR gegen `main`, /fertig) und mergt bei grünem Check `abnahme`, jeder Merge-Befehl mit `--match-head-commit <sha>`. Plugin-Arbeit geht als Meldung an die HQ Work-Plugin. **Bau-Sessions immer Sonnet:** `start_session(model: "claude-sonnet-5-5", use_worktree: true)`, nie das Standardmodell erben (die Modell-Wache blockt `start_session` ohne `model` sonnet/haiku). Opus nur für HQ und Prüfer. **Nie Merges für ein Ja des Menschen sammeln:** Was das Tor durchlässt, mergt die HQ sofort; das Ja gilt nur dem Scharfschalten danach (Justin, 19.12.). Einen Klick auf GitHub gibt es nur im Work-Plugin-Repo, dort bei jeder Änderung: <Mensch> oder <Partner>, einer reicht. Brief: „Schreib zuerst per Write `.claude/state/rolle`: `rolle=bau`, `modell=sonnet`, `klasse=<normal|kritisch>`, `ticket=<ID>`, und `.claude/state/kriterien.md` (die Akzeptanzkriterien des Tickets, wörtlich). `/model` ist verboten.“ Kritisches Ticket (Geld/Trade, Auth/RLS, Migration/.sql, Tor/Guards/Prüfer): die HQ liefert vorab die Opus-Tests samt `.opus-tests/<ticket>.sha256` (`sha256sum`, Pfade relativ), sonst verweigert die Pfad-Wache den Bau. **Kanarien:** Bei den ersten Sonnet-Tickets zählt die HQ die roten Tor-Runden je Ticket, kein Opus-Schattenprüfer mehr. Zählung und Schwellen: docs/MODEL_ROUTING.md.
- **Kritiker vor jedem Plan:** Vor jedem Plan oder Umbau, der vorgelegt wird, läuft ein Kritiker-Subagent (Opus, frischer Kontext) und sucht, was <Mensch> bemängeln würde: Sicherheit, Qualität, Tokens und Minuten, Stau, Mehraufwand. Funde sind eingearbeitet, bevor <Mensch> den Plan sieht. Keine Fragen nach Vorlieben, deren Antwort „perfekt und sparsam“ ist; nur Fakten fragen, die nur <Mensch> kennt. Offenes oder Unbelegtes steht im Plan unter „Nicht belegt“. **Live prüfen, eng antworten:** Behauptungen über Zugang oder Zustand live prüfen, nicht aus alten Dokumenten (HQ.md, Memory, Tickets). Enge Frage eng beantworten, keine Fragenblöcke mit 3 oder mehr Optionen.
- **Haupt-Checkout und Wartende:** Nie im Haupt-Checkout den Branch wechseln oder detachen. Wartet eine Unter-Session auf eine Freigabe, die nur <Mensch> geben kann, meldet sie das spätestens nach 5 Minuten; die HQ gibt es sofort weiter. **Sichtbar und belegt:** Arbeitsstränge laufen als sichtbare Sessions (jeder Strang eine Session). Beleg auf anderem Rechner: Meldeweg bauen (Unter-Session dort, Brief, Postfach), statt <Mensch> nachsehen zu lassen. Uhrzeiten per `date`, nie schätzen. Neue Aufträge (Übergaben, Issues, Einladungen) sofort unter „Offene Punkte“ und anfangen.
- **Unter-Sessions über den Herzschlag prüfen:** `scripts/hq-stand.sh` schreibt PRs mit SHA und die Herzschlag-Stände (`scripts/herzschlag.sh` der Unter-Sessions, bei anderen Rechnern PR und Branch) in HQ.md; `list_sessions` mit `linked: true` nur bei Verdacht. Ist eine fehlgeschlagen, abgebrochen oder steht sie ohne Meldung (z. B. nach einem App-Neustart), mit „Prüf git status, mach weiter“ neu anstoßen.
- **Kontingent vor teuren Prüfrunden:** vor Opus-Abnahmen und -Security `get_usage`. Ab 90 % Wochenkontingent sparsam (Sonnet, kleinere Runden), ab 97 % pausieren und <Mensch> eine Zeile schreiben. **GitHub-Limit:** Alle Sessions teilen 5000 Abfragen pro Stunde; Läufe nur mit `gh run watch <id> -i 60 --exit-status` beobachten, nie im Sekundentakt (die Wache blockt es) – auch Unter-Sessions im Brief so anweisen. **Titel = Ticket:** Bekommt eine bestehende Unter-Session ein neues Ticket, setzt die HQ im selben Zug `set_session_title` auf „<TICKET>: <Kurzbeschreibung>“ (alte Nummern höchstens in Klammern). Wechselt das Ticket-Prefix, zieht sie die Titel aller Unter-Sessions nach. So findet <Mensch> jede Session über die Ticketnummer.
- **Brief an eine Unter-Session:** Ziel, Dateien/Branch, Ticket mit Akzeptanzkriterien und der Satz „Du testest mit Beleg, öffnest den PR über /fertig, meldest mir PR und SHA und mergst nie selbst.“ Dazu der Deckel-Satz: „Prüf zuerst mit `get_usage`, dass `context.contextWindow` höchstens 300000 ist; sonst meld es mir, bevor du baust. Dein Deckel ist 200000 (`/autocompact`); Stand und Wartepunkte meldest du mit `scripts/herzschlag.sh`.“ Danach die Zeile unter „Unter-Sessions“ eintragen.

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
