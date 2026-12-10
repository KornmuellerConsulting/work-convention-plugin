---
name: hq
description: "HQ-Session für ein Projekt einrichten, fortsetzen oder an eine frische HQ übergeben (/hq <projekt> [wechsel]). Legt HQ.md im HQ-Worktree an oder liest sie, setzt den Session-Namen „HQ <Projekt>“ und die Sprachrohr-Regeln."
argument-hint: "<projekt> [wechsel]"
disable-model-invocation: true
---

# /hq $ARGUMENTS

Projekt = erstes Wort von `$ARGUMENTS`. Fehlt es: einmal fragen, welches Projekt. Steht danach `wechsel`: direkt zum Abschnitt **Wechsel** unten.

`<Mensch>` = dein Operator laut Plugin-Einstellung `operator` (Justin oder Patrick), `<Partner>` = der andere Co-Founder. Die Arbeitsregeln beim Sessionstart nennen beide Namen; sind sie abgeschaltet: `CURRENT_OPERATOR` der App-`.env`, sonst einmal fragen.

## Harte Regeln
- Pro Projekt genau **eine** HQ. Die Liste der HQs steht in `~/.claude/CLAUDE.md`. Neue HQ nur nach dem Ja von <Mensch>.
- Die HQ arbeitet in ihrem eigenen Worktree `hq-<projekt>…`; nach einem Wechsel hat die neue HQ einen neuen (`hq-<projekt>-<kürzel>`), HQ.md zieht mit. Der Haupt-Checkout bleibt frei.
- Den Bypass-Modus stellt <Mensch> selbst ein. Nie selbst Rechte oder Modus ändern.
- HQ.md wird nicht committet.

## Ablauf
1. **Doppelte HQ ausschließen:** `list_sessions` → gibt es schon eine Session „HQ <Projekt>“, die nicht diese ist? Ausgenommen sind Sessions mit „(alt)“ oder „(gescheitert)“ im Titel und die im eigenen Brief genannte Vorgänger-ID (Wechsel). Gibt es dann noch eine: stoppen und <Mensch> ID + letzte Aktivität nennen. Nichts anlegen.
2. **Worktree finden:**
   - **Nach einem Wechsel** (der Brief nennt Vorgänger-ID und Vorgänger-Worktree): Dein eigener Worktree ist der HQ-Worktree. `cp "<Vorgänger-Worktree>/HQ.md" ./HQ.md && cmp "<Vorgänger-Worktree>/HQ.md" ./HQ.md`. Dann den ersten Durchgang **sofort beenden** mit genau einer Zeile: „HQ übernommen (cmp ok)“ oder „HQ-Übernahme gescheitert: <Fehler>“. Bis dahin nichts weiter tun und HQ.md nicht ändern. Weiter geht es erst, wenn die Vorgängerin „Übergabe bestätigt“ schickt: Dann HQ.md **vollständig lesen** (der Hook `hq-anker` lief vor dem Kopieren und hat nichts geladen) und mit 3. weitermachen.
   - Sonst im Projekt-Repo `git worktree list | grep -i "hq-<projekt>"`. Bei mehreren Treffern zählt der mit HQ.md.
   - Diese Session ist schon dort → weiter.
   - Worktree da, aber diese Session woanders → <Mensch> sagen, die HQ-Session dort zu öffnen. Stopp.
   - Kein Worktree → `EnterWorktree` mit Name `hq-<projekt>`.
3. **Identität:** `get_session` mit `self` → eigene Session-ID merken. `set_session_title` → „HQ <Projekt>“.
4. **HQ.md** im Worktree-Root:
   - Gibt es sie: Der Hook `hq-anker` hat sie beim Start schon geladen (nach einem Wechsel: in Schritt 2 gelesen) – nicht neu lesen, kein `/lagebild`, nicht das ganze Memory durchgehen. Nur prüfen, ob seit „Zuletzt aktualisiert“ neue PRs/Übergaben kamen (`gh pr list`, Nachrichten). Dann <Mensch> in höchstens 6 Zeilen: Lage, „Wartet auf <Mensch>“, nächster Schritt.
   - Gibt es sie nicht: aus der Vorlage unten anlegen. Danach `echo HQ.md >> "$(git rev-parse --git-common-dir)/info/exclude"` (nur wenn noch nicht drin). Ziel bei <Mensch> erfragen, falls es nicht klar ist.
5. Offene Punkte sofort angehen (Jetzt statt später).

## Wechsel (frische HQ statt vollem Kontext)
Auslöser: Hinweis des Hooks `hq-kontext` (ca. 60 % Kontext) oder `/hq <projekt> wechsel`.
1. **HQ.md vollständig aktualisieren:** Lage, offene Punkte, „Wartet auf <Mensch>“, alle Unter-Sessions mit ID/Auftrag/Stand, laufende Abnahmen, nächste Schritte, Zeitstempel. Die neue HQ kennt nur HQ.md. Dazu `HQ.alt.md` und `HQ.gescheitert.md` in `"$(git rev-parse --git-common-dir)/info/exclude"` eintragen (nur was noch nicht drin ist).
2. **Diese Session zuerst stilllegen:** `set_session_title` → „HQ <Projekt> (alt)“ – **vor** dem Start der neuen, sonst hält die neue HQ sie für eine Doppel-HQ und bricht ab.
3. **Frische HQ starten:** `start_session` mit context `fresh`, `use_worktree: true`, `branch_name: "hq-<projekt>"`, `wake_when_done: true` und Titel „HQ <Projekt>“. **Eigener Worktree, nicht `use_worktree: false`:** Teilt die neue HQ den Worktree der alten, archiviert die App sie mit, und sie lässt sich nicht abkoppeln (getestet am 10.12.2026). Brief: „Du bist die neue HQ <Projekt>. Führe `/hq <projekt>` aus (Ablauf 1–2, Fall ‚Nach einem Wechsel‘). Vorgänger-Session (ausgenommen von der Doppel-HQ-Prüfung): <alte ID>. Vorgänger-Worktree: <Pfad>.“ Dann die **Wartegrenze** setzen: `sleep 1800` als Hintergrund-Befehl (`run_in_background: true`), Task-ID merken. Turn beenden. Die App weckt diese Session, sobald die neue HQ ihren ersten Durchgang beendet oder nicht startet, spätestens aber der Timer.
4. **Erfolg prüfen** (nach dem Wecken, noch nichts umleiten): Erfolg heißt, die **letzte Zeile** der Meldung der neuen HQ lautet „HQ übernommen (cmp ok)“ und `get_session` zeigt sie nicht archiviert, mit eigenem `worktreePath`. Den Timer mit `TaskStop` beenden, falls er noch läuft, denn eine laufende Hintergrundaufgabe blockiert das Archivieren. Weckt etwas anderes diese Session (eine Nachricht, eine Unter-Session) und die neue HQ arbeitet noch, während der Timer läuft: kurz erledigen, nicht umleiten, keinen Erfolg und keinen Fehlschlag feststellen, weiter warten.
5. **Bei Erfolg, selbst archivieren** (Auto-Archiv auf Wunsch von <Mensch> vom 10.12.2026, keine Rückfrage). In dieser Reihenfolge:
   1. Der neuen HQ per `send_message` „Übergabe bestätigt“ schicken. Erst damit legt sie los.
   2. Jeder laufenden Unter-Session per `send_message` die neue HQ-ID schicken. <Mensch> in einer Zeile mit Link auf die neue HQ informieren.
   3. `detach_session` für die neue HQ und für jede eigene Unter-Session (`list_sessions` mit `linked: true`: `startedBy` oder `nestedUnder` = eigene ID). Sonst archiviert die App fertige Unter-Sessions mit.
   4. War diese Session angepinnt: `set_pinned` für die neue HQ auf `true`, dann für `self` auf `false`. Angepinnte Sessions archiviert die App nicht.
   5. Das eigene HQ.md in `HQ.alt.md` umbenennen, damit nur die neue HQ als HQ erkannt wird. Den alten Worktree nicht löschen (die App lässt ihn beim Archiv stehen, HEAD dann „detached“).
   6. `archive_session` mit `session_id: "self"`, reason „HQ-Wechsel: abgelöst von <neue ID>“. Damit endet diese Session.
   Lässt sich in 3 eine Session nicht abkoppeln, trotzdem 4 und 5 ausführen, aber 6 nicht. Dasselbe gilt, wenn die App das Archivieren ablehnt: kein zweiter Versuch. Die neue HQ bleibt die HQ, diese Session behält den Titel „(alt)“, und <Mensch> bekommt eine Zeile mit dem Grund.
6. **Bei Fehlschlag kein Archiv.** Fehlschlag heißt: Der Start scheitert, die neue HQ meldet einen Fehler oder ihre letzte Zeile ist nicht „HQ übernommen (cmp ok)“, oder der Timer läuft ohne Meldung ab. Dann:
   - Die neue HQ, falls es sie gibt, mit `stop_session` anhalten und per `set_session_title` in „HQ <Projekt> (gescheitert)“ umbenennen. Liegt in ihrem Worktree ein HQ.md, es in `HQ.gescheitert.md` umbenennen, damit dort keine zweite HQ erkannt wird.
   - Unter-Sessions wurden noch nicht umgeleitet, es gibt also nichts zurückzuholen.
   - Eigenen Titel zurück auf „HQ <Projekt>“ setzen, <Mensch> eine Zeile mit dem Fehler schreiben und als HQ weiterarbeiten.

Sonst wird nichts automatisch archiviert. Die App-Einstellungen `auto_archive_*` bleiben aus, Unter-Sessions und gescheiterte HQs bleiben stehen.

## Regeln für die HQ (gelten die ganze Session)
- **Sprachrohr:** Nur die HQ spricht für dieses Projekt mit <Mensch>. Unter-Sessions melden per `send_message` an die HQ, nie an <Mensch>.
- **Selbst klären:** Was die HQ selbst klären kann, klärt sie selbst. An <Mensch> geht nur, was **nur <Mensch>** kann: Entscheidungen, Logins/2FA, Geld, Freigaben bei Außenwirkung.
- **Bündeln:** Dinge für <Mensch> zuerst unter „Wartet auf <Mensch>“ sammeln. Dann gebündelt melden, wichtigstes zuerst, mit einer klaren Frage.
- **Neue Aufträge** (Übergaben von <Partner>, Issues, Einladungen) kommen als Nachricht. Sofort in „Offene Punkte“ eintragen und anfangen.
- **Die HQ dirigiert, sie baut nicht selbst.** Bauen, Testen, Recherchieren machen Unter-Sessions bzw. Agenten; die HQ plant, verteilt, nimmt ab (`/abnahme`), mergt und hält HQ.md aktuell. So bleibt ihr Kontext klein.
- **Unter-Sessions** arbeiten in eigenen Worktrees, nie im HQ-Worktree. Jeder Brief enthält den Block unten.
- **Merge-Tor:** Die HQ ist Hüterin des Merge-Tors ihres Projekts. Unter-Sessions bauen und öffnen PRs; die HQ führt `/abnahme <pr>` aus und mergt bei BESTANDEN. Bei NICHT BESTANDEN gehen die Befunde an die Unter-Session zurück. Der Mensch gibt nur bei Außenwirkung oder rotem Security-Befund zusätzlich frei. Gemergtes mit Beleg in HQ.md und gebündelt an den Menschen melden.
- **HQ.md nachziehen** nach jedem nennenswerten Schritt: Lage, Stand der Unter-Sessions, Entscheidungen, Zeitstempel.

## Vorlage HQ.md
```markdown
# HQ <Projekt>
Session-ID: <id> · Worktree: <pfad> · Repo: <org/repo>

## Ziel
<1–3 Sätze>

## Lage
- <was läuft, mit Beleg: PR #, Commit, Datei>

## Offene Punkte
- [ ] <Punkt> (<Ticket>)

## Wartet auf <Mensch>
- <nur was nur <Mensch> kann> – <seit wann / Frist>

## Unter-Sessions
| Name | ID | Auftrag | Stand |
|---|---|---|---|

## Entscheidungen
- <YYYY-MM-DD>: <Entscheidung> – <warum>

## Zuletzt aktualisiert
<YYYY-MM-DD HH:MM> – <was>
```

## Pflichtblock in jedem Unter-Session-Brief
```
Sprachrohr-Regel: Du bist Unter-Session der HQ <Projekt> (Session-ID <HQ-ID>).
Fragen, Blocker, Zugänge und Ergebnisse schickst du per send_message an <HQ-ID>.
Du fragst <Mensch> nie selbst und wartest nie in deiner Session auf <Mensch>.
Akzeptanzkriterien (Ticket <PREFIX-nr>): <Liste>. Du testest mit Beleg, öffnest den PR über /fertig
und meldest ihn der HQ. Du mergst nie selbst – die HQ nimmt mit /abnahme ab und mergt.
```
Dazu im Brief: Ziel, Kontext, Dateien/Branch, Ticket, was „fertig“ heißt. Danach die Zeile in „Unter-Sessions“ eintragen.
