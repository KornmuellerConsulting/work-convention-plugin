---
name: hq
description: "HQ-Session für ein Projekt einrichten, fortsetzen oder an eine frische HQ übergeben (/hq <projekt> [wechsel]). Legt HQ.md im HQ-Worktree an oder liest sie, setzt den Session-Namen (Anzeigename wie „HQ Vetting und Plattformen“) und die Sprachrohr-Regeln. NICHT von selbst aufrufen – nur wenn der Mensch /hq tippt oder in eigenen Worten um einen HQ-Wechsel bittet („wir switchen“, „neue HQ“), wenn der Hook hq-kontext einen HQ-Wechsel anstößt (dann mit `<projekt> wechsel`) oder wenn ein HQ-Wechsel-Brief es ausdrücklich verlangt."
argument-hint: "<projekt> [wechsel]"
---

# /hq $ARGUMENTS

Projekt = erstes Wort von `$ARGUMENTS` (Kennung, z. B. `vetting`). Fehlt es: einmal fragen, welches Projekt. Steht danach `wechsel`: direkt zum Abschnitt **Wechsel** unten.

`<Titel>` = der Anzeigename der HQ, z. B. „HQ Vetting und Plattformen“, **nicht** „HQ <projekt>“. Quelle, in dieser Reihenfolge: die erste Zeile von HQ.md ohne „# “ (nach einem Wechsel: die der Übergabedatei); beim Neuanlegen der Name aus der HQ-Liste in `~/.claude/CLAUDE.md`; sonst „HQ <Projekt>“ mit großem Anfangsbuchstaben. Titel werden ohne Rücksicht auf Groß- und Kleinschreibung verglichen.

`<Mensch>` = dein Operator laut Plugin-Einstellung `operator` (Justin oder Patrick), `<Partner>` = der andere Co-Founder. Die Arbeitsregeln beim Sessionstart nennen beide Namen; sind sie abgeschaltet: `CURRENT_OPERATOR` der App-`.env`, sonst einmal fragen.

## Harte Regeln
- Pro Projekt genau **eine** HQ. Die Liste der HQs steht in `~/.claude/CLAUDE.md`. Neue HQ nur nach dem Ja von <Mensch>.
- Die HQ arbeitet in ihrem eigenen Worktree `hq-<projekt>…`; nach einem Wechsel hat die neue HQ einen neuen (`hq-<projekt>-<kürzel>`), HQ.md zieht mit. Der Haupt-Checkout bleibt frei.
- Den Bypass-Modus stellt <Mensch> selbst ein. Nie selbst Rechte oder Modus ändern.
- HQ.md wird nicht committet.

## Ablauf
1. **Doppelte HQ ausschließen:** `list_sessions` → gibt es schon eine Session mit dem Titel <Titel>, die nicht diese ist? Ausgenommen sind Sessions mit „(alt)“ oder „(gescheitert)“ im Titel und die im eigenen Brief genannte Vorgänger-ID (Wechsel). Gibt es dann noch eine: stoppen und <Mensch> ID + letzte Aktivität nennen. Nichts anlegen.
2. **Worktree finden:**
   - **Nach einem Wechsel** (der Brief nennt Vorgänger-ID und Übergabedatei): Dein eigener Worktree ist der HQ-Worktree. `cp '<Übergabedatei>' ./HQ.md && cmp '<Übergabedatei>' ./HQ.md` (enthält der Pfad ein `'`, stoppen und <Mensch> eine Zeile schreiben). Danach Zeile 2 von HQ.md auf dich setzen: `Session-ID: <eigene ID aus get_session self> · Worktree: <git rev-parse --show-toplevel> · Branch: <git branch --show-current> · Projekt: <projekt>` (sonst scheitert beim nächsten Wechsel die Stimmigkeitsprüfung). Steht darin noch eine Zeile „HQ-Wechsel steht an“, sie sofort **löschen**, nicht abhaken oder durchstreichen (sonst stößt der Hook gleich den nächsten Wechsel an). Dann HQ.md **vollständig lesen** (der Hook `hq-anker` lief vor dem Kopieren und hat nichts geladen) und sofort mit 3. weitermachen, **ohne Meldung an <Mensch>**: kein Lagebericht, keine Begrüßung, kein „nichts Neues“. Die Vorgängerin entpinnt und archiviert sich im selben Zug, und die Unter-Sessions kennen deine ID. Nach 3 folgen die Schritte 3a und 3b.
     Scheitert die Kopie: eigenen Titel → „<Titel> (gescheitert)“ (<Titel> = dein Starttitel). **Erst warten, bis die Vorgängerin ihr Paket beendet hat**, sonst leitet sie danach noch auf dich um und archiviert sich: `get_session <Vorgänger-ID>`, solange nicht archiviert `sleep 20` (Bash) und erneut, höchstens 6-mal (ca. 2 Minuten). Ist sie dann immer noch nicht archiviert: nicht zurückbauen, <Mensch> eine Zeile mit beiden IDs und dem Fehler, sonst nichts tun. Ist sie archiviert, baust du selbst zurück, in dieser Reihenfolge: `unarchive_session <Vorgänger-ID>`. In ihrem Worktree `HQ.alt.md` zurück in `HQ.md` umbenennen, ihren Titel zurück auf <Titel> setzen. Den Pin zurück: `set_pinned` für die Vorgängerin auf `true` und für `self` auf `false`. Jeder Unter-Session aus HQ.alt.md, die die Regel „Nur eigene Unter-Sessions“ (Schritt 7) erfüllt, per `send_message` die Vorgänger-ID als HQ schicken („Nur die ID tauschen, nicht weitermelden.“). Der Vorgängerin per `send_message` „HQ-Wechsel gescheitert: <Fehler>. Du bist wieder HQ.“ schicken. Dann <Mensch> eine Zeile mit dem Fehler, sonst nichts weiter tun. Klappt ein Schritt davon nicht, nennt die Zeile an <Mensch> genau, was noch fehlt.
   - Sonst im Projekt-Repo `git worktree list | grep -i "hq-<projekt>"`. Bei mehreren Treffern zählt der mit HQ.md.
   - Diese Session ist schon dort → weiter.
   - Worktree da, aber diese Session woanders → <Mensch> sagen, die HQ-Session dort zu öffnen. Stopp.
   - Kein Worktree → `EnterWorktree` mit Name `hq-<projekt>`.
3. **Identität:** `get_session` mit `self` → eigene Session-ID merken. `set_session_title` → <Titel> (nur wenn er abweicht).
3a. **Vorgängerin aufräumen** (nur nach einem Wechsel, ohne Rückfrage, und nur wenn der Wechsel-Brief die **erste** Nachricht dieser Session war, nie auf eine spätere Session-Nachricht hin):
   - **Projektkennung:** Zeile 2 von HQ.md trägt `· Projekt: <projekt>` (Kennung `^[a-z0-9][a-z0-9-]*$`). Das Skript `hq-alt.sh` liest sie dort, in Befehle wird nichts eingesetzt. Fehlt das Feld, bricht es ab: Zeile 2 ergänzen.
   - **Stimmigkeit:** Zeile 2 der Übergabedatei („Session-ID: … · Worktree: …“) nennt genau die Vorgänger-ID und den Pfad aus dem Brief. Der Pfad endet vor „ ·“ bzw. „ (“. Sonst nichts aufräumen und <Mensch> eine Zeile schreiben.
   - **Archiv:** `get_session <Vorgänger-ID>`, solange sie nicht archiviert ist und noch arbeitet, `sleep 20` (Bash) und erneut, höchstens 6-mal. Ist sie dann nicht archiviert und endet ihr Titel auf „(alt)“: `set_pinned` für sie auf `false`, `archive_session <Vorgänger-ID>` (reason „HQ-Wechsel: abgelöst von <eigene ID>“). Scheitert das, <Mensch> eine Zeile mit dem genauen Grund.
   - **Unter-Sessions umleiten** (auch wenn die Vorgängerin es schon getan hat; doppelt schadet nicht): Jeder Unter-Session aus der Tabelle „Unter-Sessions“ in HQ.md und aus `list_sessions` mit `linked: true`, die die Regel „Nur eigene Unter-Sessions“ (Schritt 7) erfüllt, per `send_message` die eigene ID schicken: „Deine HQ (= Mutter-Session) ist ab jetzt <Titel>, Session-ID <eigene ID>. Nur die ID tauschen, nicht weitermelden.“ So kommt die Nachricht auch an, wenn die alte HQ Schritt 8 nicht mehr geschafft hat (so am 11.12.2026).
   - **Ordner verschieben statt löschen** (<Mensch>, 11.12.2026): Vorher per `get_session <Vorgänger-ID>` prüfen, dass die Vorgängerin archiviert ist (`isArchived: true`) und ihr Titel auf „(alt)“ endet. Sonst stehen lassen und eintragen. Dann aus dem eigenen Worktree: `bash '<Plugin>/scripts/hq-alt.sh' verschieben`. Das Skript
     - findet den alten Ordner selbst: genau ein Worktree außer Haupt-Checkout und eigenem, mit `HQ.alt.md` **desselben Projekts** und ohne `HQ.md`, dessen Zeile 2 genau diesen Pfad nennt. Die HQ.alt.md eines anderen Projekts im selben Repo ist nie Kandidat. Liegt ein weiterer Worktree darin oder ist er gesperrt, bricht es ab.
     - verschiebt den **ganzen Ordner** mit `mv` nach `~/.claude/backups/hq-alt/<projekt>-hq-alt-<zeit>/ordner` (eigener Ordner, Rechte 700, nie überschrieben, nur auf demselben Laufwerk). Vorher hält es HEAD, jeden gestagten Blob aus der Kopie der Index-Datei (auch bei Konflikt oder `index.lock`; ist sie nicht lesbar, bricht es ab), soweit möglich `git stash create` (ändert nichts) und jeden Commit aus dem Reflog des alten Worktrees unter `refs/hq-alt/<sicherung>/` fest, damit `git gc` nichts davon verwirft, und kopiert den Verwaltungsordner `.git/worktrees/<name>` nach `git-worktree/`. Danach folgt `git worktree prune`. Nie `git worktree remove`, `clean` oder `reset`. Offene Änderungen, ignorierte Dateien, `.env`, `.claude/`, verschachtelte Repos und ungepushte Commits gehen so nie verloren. Abbruch ohne Änderung, wenn der Ordner ein Symlink ist oder der Haupt-Checkout bzw. das git-Verzeichnis darin liegt. Scheitert `prune`, endet es mit Fehler, und ein erneuter Aufruf setzt dort fort.
     - löscht den Branch nur, wenn er der Branch des Worktrees war und vollständig auf einem Remote liegt, und nur mit `git branch -d` (nicht `-D`). **Ohne `branch`-Zeile** (detached HEAD) bleibt jeder Branch stehen.
   - Scheitert es (der Grund steht auf stderr), den Ordner stehen lassen und in HQ.md unter „Offene Punkte“ eintragen: „Alter HQ-Ordner <Pfad> nicht verschoben: <Grund>“. Zurückholen: Dateien unter `<Sicherung>/ordner`, Stand und Branch in `<Sicherung>/info`, Commits unter `refs/hq-alt/<sicherung>/` (`head`, `index`, `blob/<sha>`, `reflog/<sha>`).
   - **Alte Sicherungen:** `bash '<Plugin>/scripts/hq-alt.sh' aufraeumen` löscht die Sicherungen dieses Projekts, die älter als 30 Tage sind (auch am alten Ort `~/.claude/backups/`), samt ihrer `refs/hq-alt/`-Refs, und meldet jede.
3b. **Freigabe-Wache anlegen** (immer: beim Start, nach jedem Wechsel nach 3a und wenn der Hook `hq-anker` daran erinnert): `CronList`. Läuft schon ein Auftrag, dessen Prompt mit „Freigabe-Wache“ beginnt, nichts tun. Sonst `CronCreate` mit `cron: "*/2 * * * *"`, `recurring: true` und dem Prompt aus dem Abschnitt **Freigabe-Wache**, dann die Job-ID in HQ.md unter „Wachen“ eintragen. Nach einem Wechsel in der Wache-Datei die Liste `geerbt` auf die Unter-Sessions setzen, die 3a umgeleitet hat. Cron-Aufträge leben nur in dieser Session: Nach einem Neustart sind sie weg, nach 30 Tagen laufen sie aus. Dann neu anlegen.
4. **HQ.md** im Worktree-Root:
   - Gibt es sie: Der Hook `hq-anker` hat sie beim Start schon geladen (nach einem Wechsel: in Schritt 2 gelesen) – nicht neu lesen, kein `/lagebild`, nicht das ganze Memory durchgehen. Nur prüfen, ob seit „Zuletzt aktualisiert“ neue PRs/Übergaben kamen (`gh pr list`, Nachrichten). Dann <Mensch> in höchstens 6 Zeilen: Lage, „Wartet auf <Mensch>“, nächster Schritt. **Nach einem Wechsel entfällt diese Meldung.** Gemeldet wird nur, was seit der Übergabe wirklich neu ist und nur <Mensch> kann.
   - Gibt es sie nicht: aus der Vorlage unten anlegen. Danach `echo HQ.md >> "$(git rev-parse --git-common-dir)/info/exclude"` (nur wenn noch nicht drin). Ziel bei <Mensch> erfragen, falls es nicht klar ist.
5. Offene Punkte sofort angehen (Jetzt statt später).

## Wechsel (frische HQ statt vollem Kontext) – automatisch, ein Paket, still
**Ziel (<Mensch>, 10.12.2026):** Sobald der Wechsel ansteht, wird die neue HQ gestartet, und im selben Zug wird die alte entpinnt und archiviert, ihr Ordner gelöscht. Keine Karte, keine Frage, keine Meldung.

**Auslöser:** der Hook `hq-kontext` (ab der Plugin-Einstellung `hq_wechsel_ab`, Standard 350000 Tokens), ein vorgemerkter Wechsel (`- [ ] HQ-Wechsel steht an` in HQ.md) oder die Bitte von <Mensch> um einen Wechsel, als `/hq <projekt> wechsel` oder in eigenen Worten („wir switchen“). Der Hook meldet sich **am Turn-Anfang** (v2.10), aber **nur zu einem sinnvollen Zeitpunkt**: wenn <Mensch> den Turn mit einer eigenen Nachricht ausgelöst hat. Nach dem Ende einer Unter-Session, Nachrichten anderer Sessions, Hintergrund-Meldungen, App-Meldungen oder Start-Briefs schweigt er, denn dort lehnt die App den Start ab (getestet am 10.12.2026; ein Unter-Session-Ende erlaubt ihn nur direkt nach einem Turn von <Mensch>), und prüft beim nächsten Turn erneut. Einen Anstoß am Turn-Ende gibt es nicht mehr: Die Fortsetzung durch einen Stop-Hook gilt für die App als automatisches Ereignis, dort lehnte sie `start_session` ab. Kommt der Anstoß, **zuerst das Anliegen dieses Turns erledigen, dann im selben Turn wechseln**, ohne Turn-Ende dazwischen. Was sich nicht in diesem Turn erledigen lässt, steht als erster offener Punkt für die neue HQ in HQ.md.

**Immer die aktuelle Anleitung:** Nennt der Anstoß oder ein Update-Hinweis einen neueren Pfad zu dieser Datei (`…/work-convention/<version>/skills/hq/SKILL.md`), zuerst diese lesen und ihr folgen. `<Plugin>` ist der Ordner zwei über dieser SKILL.md (`…/work-convention/<version>`). Dort liegt `scripts/hq-alt.sh`, das den alten Ordner in die Sicherung verschiebt.

**Vorbedingung:** Nur weitermachen, wenn im eigenen Worktree eine `HQ.md` liegt und der eigene Titel (`get_session self`) mit „HQ “ beginnt, weder „(alt)“ noch „(gescheitert)“ enthält und mit der ersten Zeile von HQ.md ohne „# “ übereinstimmt. Bei allen drei Prüfungen ist Groß- und Kleinschreibung egal. Diesen Titel als <Titel> merken und unten überall verwenden. Sonst sofort stoppen und <Mensch> eine Zeile schreiben: Diese Session ist keine HQ, oder Titel und HQ.md passen nicht zusammen. Fehlen die Session-Werkzeuge (`start_session`, `archive_session` usw., etwa in einem Kommandozeilen-Lauf), ebenso stoppen. In beiden Fällen eine vorhandene Vormerkzeile auf `- [ ] HQ-Wechsel steht an (wartet auf <Mensch>)` setzen, damit der Hook nicht bei jedem Turn erneut anstößt.

**Vorbereiten:**
1. **HQ.md vollständig aktualisieren:** Lage, offene Punkte, „Wartet auf <Mensch>“, alle Unter-Sessions mit ID/Auftrag/Stand, laufende Abnahmen, nächste Schritte, Zeitstempel. Die neue HQ kennt nur HQ.md. Zeile 2 muss lauten: `Session-ID: <eigene ID> · Worktree: <git rev-parse --show-toplevel> · Branch: <git branch --show-current> · Projekt: <projekt>`. Eine Zeile „HQ-Wechsel steht an“ dabei **löschen**, sonst stößt der Hook bei der neuen HQ sofort wieder einen Wechsel an. `HQ.alt.md` und `HQ.gescheitert.md` in `"$(git rev-parse --git-common-dir)/info/exclude"` eintragen (nur was noch nicht drin ist).
2. **Aufräumen:** Laufende Hintergrundaufgaben dieser Session beenden (`TaskStop`), denn sie blockieren das Archivieren. Laufende Abnahmen und Wachen (Cron) stehen in HQ.md, die neue HQ übernimmt sie. Eigene Wachen löschen (`CronDelete`, auch die Freigabe-Wache), damit nichts doppelt läuft. Die Wache-Datei bleibt stehen. Die neue HQ legt die Wache in 3b neu an und übernimmt so „gemeldet“, ohne doppelt zu pushen.

**Paket** (alles im selben Durchgang, ohne Turn-Ende):
3. **Übergabedatei anlegen:** `grep -v 'HQ-Wechsel steht an' HQ.md > HQ.alt.md` (Kopie **ohne** Vormerkzeile). Noch ist diese Session die HQ.
4. **Neue HQ losschicken:** `start_session` mit initiation `user_asked`, context `fresh`, `use_worktree: true`, `branch_name: "hq-<projekt>"` und Titel <Titel>. **Nie** `own_initiative` (keine Karte): Eine Karte braucht den Klick von <Mensch>, und die über sie gestartete HQ landete am 10.12.2026 mit falschem Ordner und Titel. Brief: „Du bist die neue <Titel>. Rufe sofort den Skill `work-convention:hq` mit dem Argument `<projekt>` auf (Skill-Werkzeug, Fall ‚Nach einem Wechsel‘). Vorgänger-Session (ausgenommen von der Doppel-HQ-Prüfung): <alte ID>. Übergabedatei: <alter Worktree>/HQ.alt.md.“ Ein Brief, der mit `/hq …` beginnt, wird nicht als Befehl ausgeführt (getestet am 10.12.2026). **Eigener Worktree, nicht `use_worktree: false`:** Sonst archiviert die App die neue HQ mit der alten mit (getestet am 10.12.2026).
   - **Abgelehnt** („Start sessions only on the user's own words …“): `rm HQ.alt.md`, in HQ.md ganz oben unter „Offene Punkte“ `- [ ] HQ-Wechsel steht an` eintragen (falls noch nicht da) und den Turn still beenden. Der Hook stößt den Wechsel am Anfang der nächsten Nachricht von <Mensch> erneut an, höchstens 3-mal je HQ. Beim dritten Mal sagt sein Anstoß „3/3“: Lehnt die App dann wieder ab, die Zeile zu `- [ ] HQ-Wechsel steht an (wartet auf <Mensch>)` ändern und <Mensch> genau eine Zeile schreiben: „HQ-Wechsel steht an, die App startet die neue HQ nur auf deine Nachricht.“ Das ist der einzige Fall mit Meldung.
   - **Anderer oder unklarer Fehler:** Erst prüfen, ob die neue HQ doch entstanden ist (`list_sessions`: eine Session mit dem Titel <Titel>, die nicht diese ist und eben erst angelegt wurde). Gibt es sie, mit ihrer ID bei 5 weitermachen. Sonst `rm HQ.alt.md`, <Mensch> eine Zeile mit der genauen Meldung, als HQ weiterarbeiten. Ende.
5. **Abgeben:** `set_session_title` → „<Titel> (alt)“, dann `rm HQ.md`. Ab jetzt ist diese Session keine HQ mehr.
6. **Pin umsetzen, sofort:** `set_pinned` für die neue HQ auf `true` und für `self` auf `false`. Immer, egal ob diese Session angepinnt war. Eine angepinnte Session archiviert die App nicht („pinned or in use“, so am 10.12.2026 gescheitert).
7. **Abkoppeln und einsortieren:** **Vorher** die Umleit-Liste für Schritt 8 bilden: alle Unter-Sessions aus der Tabelle „Unter-Sessions“ in HQ.md **und** aus `list_sessions` mit `linked: true` (`startedBy` oder `nestedUnder` = eigene ID), vereinigt, ohne die neue HQ. **Nur eigene Unter-Sessions** (Prüfung je Session mit `get_session`): Umgeleitet wird nur, wer nicht archiviert ist, dessen Titel **nicht** mit „HQ “ beginnt (ohne Rücksicht auf Groß- und Kleinschreibung) und dessen `parentSessionId`, `startedBy` oder `nestedUnder` eine HQ dieses Projekts ist: die eigene ID, die Vorgänger-ID oder eine frühere HQ, die laut `get_session` archiviert ist (`isArchived: true`) und deren Titel <Titel> oder „<Titel> (alt)“ ist. Eine Zeile der Tabelle allein reicht nie. Übersprungene unter „Offene Punkte“ in HQ.md notieren („nicht umgeleitet: <ID>, <Grund>“). Dann `detach_session` für die neue HQ und für jede eigene Unter-Session (`list_sessions` mit `linked: true`: `startedBy` oder `nestedUnder` = eigene ID). Sonst archiviert die App fertige Unter-Sessions mit. Danach die gelösten Unter-Sessions (nicht die HQ) per `move_sessions` in den Abschnitt <Abschnitt> der Seitenleiste legen (`create_section` liefert die ID, auch wenn er schon existiert). **Angepinnte Unter-Sessions** (`pinned: true` in `list_sessions`) nur abkoppeln, **nicht einsortieren**: Einsortieren hebt den Pin auf (beim echten Vetting-Wechsel am 10.12.2026 passiert). Unter die neue HQ einrücken lassen sie sich nicht: Dafür gibt es kein Werkzeug, nur das „Nest under“ von <Mensch> von Hand.
8. **Umleiten:** jeder Session der Umleit-Liste aus 7 per `send_message` die neue HQ-ID schicken: „Deine HQ (= Mutter-Session) ist ab jetzt <Titel>, Session-ID <neue ID>. Nur die ID tauschen, nicht weitermelden.“ Auch abgekoppelte Unter-Sessions, die `linked` nicht mehr zeigt, stehen über die Tabelle auf der Liste.
9. **Offene Dateien:** nichts tun. Sie bleiben im Ordner und wandern in 3a mit dem ganzen Ordner in die Sicherung. Nicht aufräumen, nicht `reset`, nicht `clean`.
10. **Still bleiben:** <Mensch> bekommt keine Meldung. Die neue HQ ist an Titel und Pin zu erkennen.
11. **Selbst archivieren:** `archive_session` mit `session_id: "self"`, reason „HQ-Wechsel: abgelöst von <neue ID>“. Damit endet diese Session. Den Ordner verschiebt danach die neue HQ in die Sicherung (Ablauf 3a).

Lässt sich in 7 eine Session nicht abkoppeln, 8 trotzdem ausführen, 11 aber nicht. Lehnt die App das Archivieren ab (etwa wegen offener Änderungen im Ordner), gibt es keinen zweiten Versuch. In beiden Fällen archiviert die neue HQ diese Session (Ablauf 3a, „Vorgängerin aufräumen“). Erst wenn auch das scheitert, bekommt <Mensch> eine Zeile.

Sonst wird nichts automatisch archiviert. Die App-Einstellungen `auto_archive_*` bleiben aus, Unter-Sessions und gescheiterte HQs bleiben stehen.

## Freigabe-Wache (<Mensch>, 11.12.2026)
**Warum:** Wartet eine Unter-Session auf eine Freigabe oder Eingabe (`state: needs_input` in `list_sessions`), meldet sie sich nicht bei der HQ. Am 11.12.2026 hing MACP-007 deshalb eine Stunde unbemerkt. Kann die HQ nicht selbst antworten, bekommt <Mensch> **spätestens nach 5 Minuten** eine Push-Meldung.

**Takt:** alle 2 Minuten (Schritt 3b). Die Wache sieht bis zu 2 Minuten zu spät hin. Sieht sie dieselbe Session im zweiten Lauf noch `needs_input` (`seit` ≥ 2 min), wartet die Session schon 2–4 Minuten. Dann handelt sie, und die Meldung kommt nach 4–5 Minuten. Arbeitet die HQ gerade an einem langen Turn, feuert die Wache erst danach (Cron läuft nur, wenn die Session frei ist).

**Datei:** `~/.claude/work-convention/wache/<projekt>.json` (Ordner bei Bedarf anlegen), außerhalb des Worktrees, damit sie den Wechsel übersteht:
`{"geerbt": ["<ID>"], "warten": {"<ID>": {"titel": "…", "seit": <epoch>, "geantwortet": null, "gemeldet": null, "erinnert": null}}}`. Zeiten per `date +%s` (Bash), nur wenn die Wache etwas eintragen muss.

**Prompt des Cron-Auftrags** (so einsetzen, `<…>` ersetzt):
```
Freigabe-Wache <projekt> – still: keine Textausgabe, keine Rückfrage, kein HQ.md-Eintrag.
1. list_sessions {linked: true}; dazu get_session je ID aus „geerbt“ in ~/.claude/work-convention/wache/<projekt>.json. Eigene Unter-Sessions: nicht archiviert, Titel beginnt nicht mit „HQ “, startedBy/nestedUnder/parentSessionId = <eigene ID> oder ID steht in „geerbt“. Archivierte aus „geerbt“ streichen.
2. Keine eigene mit state needs_input und „warten“ leer → sofort enden.
3. Neu needs_input → in „warten“ (seit = jetzt). Nicht mehr needs_input → Eintrag löschen.
4. seit ≥ 2 min, gemeldet leer: list_events {limit: 10}. Ist es eine Frage, die die HQ nach ihren Regeln selbst entscheiden darf (nie Rechte, Modus oder eine Werkzeug-Freigabe), und geantwortet leer → send_message mit der Antwort, geantwortet = jetzt. Sonst (auch wenn geantwortet schon gesetzt ist) genau einmal PushNotification „<Projekt>: <Titel> wartet seit n min auf deine Freigabe“ (n = Minuten seit seit + 2), gemeldet = jetzt.
5. gemeldet vor ≥ 30 min, noch needs_input, erinnert leer → einmal PushNotification „<Projekt>: <Titel> wartet immer noch (seit n min)“, erinnert = jetzt.
6. Datei nur schreiben, wenn sich etwas geändert hat. Sonst nichts tun.
```

**Grenzen:** Die HQ erteilt nie selbst eine Freigabe und ändert nie Rechte oder Modus einer Unter-Session. Eine Nachricht an eine Session, die in einem Dialog hängt, wird nur eingereiht und beantwortet den Dialog nicht. Bleibt die Session deshalb `needs_input`, folgt im nächsten Lauf der Push. `PushNotification` erreicht das Handy nur bei verbundener Remote Control, sonst nur den Desktop. Unabhängig davon pusht der Hook `notification-push` der wartenden Session selbst nach 5 Minuten per ntfy, falls die App das Notification-Ereignis meldet.

## Regeln für die HQ (gelten die ganze Session)
- **Sprachrohr:** Nur die HQ spricht für dieses Projekt mit <Mensch>. Unter-Sessions melden per `send_message` an die HQ, nie an <Mensch>.
- **Selbst klären:** Was die HQ selbst klären kann, klärt sie selbst. An <Mensch> geht nur, was **nur <Mensch>** kann: Entscheidungen, Logins/2FA, Geld, das Ja vor dem Scharfschalten.
- **Bündeln:** Dinge für <Mensch> zuerst unter „Wartet auf <Mensch>“ sammeln. Dann gebündelt melden, wichtigstes zuerst, mit einer klaren Frage. Was sich nicht geändert hat, wird nicht wiederholt.
- **HQ-Wechsel sind still:** Erfährt eine Session von einem HQ-Wechsel, egal ob im eigenen Projekt oder in einer anderen HQ, trägt sie die neue ID still ein (HQ.md, Memory, Listen) und erwähnt das <Mensch> gegenüber nicht. Gemeldet wird nur ein Fehler beim Wechsel.
- **Neue Aufträge** (Übergaben von <Partner>, Issues, Einladungen) kommen als Nachricht. Sofort in „Offene Punkte“ eintragen und anfangen.
- **Die HQ dirigiert, sie baut nicht selbst.** Bauen, Testen, Recherchieren machen Unter-Sessions bzw. Agenten; die HQ plant, verteilt, nimmt die PRs ihrer Unter-Sessions ab, sammelt fertige Änderungen zu Bündeln (Sammel-PR, siehe /fertig), ohne auf künftige Arbeit zu warten, mergt und hält HQ.md aktuell. So bleibt ihr Kontext klein.
- **Unter-Sessions** arbeiten in eigenen Worktrees, nie im HQ-Worktree: `start_session` immer mit `use_worktree: true`, nie `false` (sonst arbeitet sie im HQ-Worktree, und die App archiviert sie mit der HQ). Jeder Brief enthält den Block unten.
- **Abschnitt je Projekt (<Mensch>, 10.12.2026):** <Abschnitt> = <Titel> ohne „HQ “, z. B. „Bewerbungspipeline“. Eigene Unter-Sessions hängen unter der HQ, solange sie laufen. Lose Sessions des Projekts, etwa nach einem Wechsel abgekoppelte, legt die HQ per `move_sessions` in diesen Abschnitt. Die HQ selbst bleibt angepinnt und kommt nicht in den Abschnitt, denn Einsortieren hebt den Pin auf.
- **Merge-Tor:** Wer Unter-Sessions startet, ist ihre HQ (= Mutter-Session). Für deren PRs startet die HQ Abnahme- und Security-Agent (`/abnahme <pr>`), schickt bei Nein die Befunde zurück, mergt bei Ja (das ist das Ja zum Merge, auch für Plugin- und Prod-Code) und fragt den Menschen bei Freigabe-Fragen selbst, gebündelt. Wer baut, prüft nie sich selbst. Nichts wird an eine andere HQ weitergereicht. Ein roter Security-Befund ist ein Nein: zurück zum Beheben, danach neue Prüfung; zum Menschen nur, was sich vor dem Merge nicht beheben lässt (Abwägung, schon live, geleaktes Geheimnis). Gemergtes mit Beleg in HQ.md und gebündelt an den Menschen melden.
- **HQ.md nachziehen** nach jedem nennenswerten Schritt: Lage, Stand der Unter-Sessions, Entscheidungen, Zeitstempel.

## Vorlage HQ.md
```markdown
# <Titel>
Session-ID: <id> · Worktree: <pfad> · Branch: <branch> · Repo: <org/repo> · Projekt: <projekt>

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

## Wachen
- Freigabe-Wache: Cron <job-id>, alle 2 min, Datei ~/.claude/work-convention/wache/<projekt>.json (beim Start und nach jedem Wechsel neu anlegen, Schritt 3b)

## Entscheidungen
- <YYYY-MM-DD>: <Entscheidung> – <warum>

## Zuletzt aktualisiert
<YYYY-MM-DD HH:MM> – <was>
```

## Pflichtblock in jedem Unter-Session-Brief
```
Sprachrohr-Regel: Du bist Unter-Session der <Titel> (Session-ID <HQ-ID>).
Fragen, Blocker, Zugänge und Ergebnisse schickst du per send_message an <HQ-ID>.
Du fragst <Mensch> nie selbst und wartest nie in deiner Session auf <Mensch>.
Akzeptanzkriterien (Ticket <PREFIX-nr>): <Liste>. Du testest mit Beleg, öffnest den PR über /fertig
und meldest mir PR und SHA. Bei Nein besserst du nach und meldest neu.
Du mergst nie selbst – deine Mutter nimmt ab.
```
Dazu im Brief: Ziel, Kontext, Dateien/Branch, Ticket, was „fertig“ heißt. Danach die Zeile in „Unter-Sessions“ eintragen.
