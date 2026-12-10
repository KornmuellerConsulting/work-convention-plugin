---
name: hq
description: "HQ-Session für ein Projekt einrichten, fortsetzen oder an eine frische HQ übergeben (/hq <projekt> [wechsel]). Legt HQ.md im HQ-Worktree an oder liest sie, setzt den Session-Namen (Anzeigename wie „HQ Vetting und Plattformen“) und die Sprachrohr-Regeln. NICHT von selbst aufrufen – nur wenn der Mensch /hq tippt, wenn der Hook hq-kontext einen HQ-Wechsel anstößt (dann mit `<projekt> wechsel`) oder wenn ein HQ-Wechsel-Brief es ausdrücklich verlangt."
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
   - **Nach einem Wechsel** (der Brief nennt Vorgänger-ID und Übergabedatei): Dein eigener Worktree ist der HQ-Worktree. `cp "<Übergabedatei>" ./HQ.md && cmp "<Übergabedatei>" ./HQ.md`. Steht darin noch eine Zeile „HQ-Wechsel steht an“, sie sofort **löschen**, nicht abhaken oder durchstreichen (sonst stößt der Hook gleich den nächsten Wechsel an). Dann HQ.md **vollständig lesen** (der Hook `hq-anker` lief vor dem Kopieren und hat nichts geladen) und sofort mit 3. weitermachen, **ohne Meldung an <Mensch>**: kein Lagebericht, keine Begrüßung, kein „nichts Neues“. Die Vorgängerin archiviert sich im selben Zug, und die Unter-Sessions kennen deine ID. Scheitert die Kopie: eigenen Titel → „<Titel> (gescheitert)“ (<Titel> = dein Starttitel). **Erst warten, bis die Vorgängerin ihr Paket beendet hat**, sonst leitet sie danach noch auf dich um und archiviert sich: `get_session <Vorgänger-ID>`, solange nicht archiviert `sleep 20` (Bash) und erneut, höchstens 6-mal (ca. 2 Minuten). Ist sie dann immer noch nicht archiviert: nicht zurückbauen, <Mensch> eine Zeile mit beiden IDs und dem Fehler, sonst nichts tun. Ist sie archiviert, baust du selbst zurück, in dieser Reihenfolge: `unarchive_session <Vorgänger-ID>`. In ihrem Worktree `HQ.alt.md` zurück in `HQ.md` umbenennen, ihren Titel zurück auf <Titel> setzen. Den Pin zurück: `set_pinned` für die Vorgängerin auf `true` und für `self` auf `false`. Jeder Unter-Session aus HQ.alt.md per `send_message` die Vorgänger-ID als HQ schicken („Nur die ID tauschen, nicht weitermelden.“). Der Vorgängerin per `send_message` „HQ-Wechsel gescheitert: <Fehler>. Du bist wieder HQ.“ schicken. Dann <Mensch> eine Zeile mit dem Fehler, sonst nichts weiter tun. Klappt ein Schritt davon nicht, nennt die Zeile an <Mensch> genau, was noch fehlt.
   - Sonst im Projekt-Repo `git worktree list | grep -i "hq-<projekt>"`. Bei mehreren Treffern zählt der mit HQ.md.
   - Diese Session ist schon dort → weiter.
   - Worktree da, aber diese Session woanders → <Mensch> sagen, die HQ-Session dort zu öffnen. Stopp.
   - Kein Worktree → `EnterWorktree` mit Name `hq-<projekt>`.
3. **Identität:** `get_session` mit `self` → eigene Session-ID merken. `set_session_title` → <Titel> (nur wenn er abweicht).
4. **HQ.md** im Worktree-Root:
   - Gibt es sie: Der Hook `hq-anker` hat sie beim Start schon geladen (nach einem Wechsel: in Schritt 2 gelesen) – nicht neu lesen, kein `/lagebild`, nicht das ganze Memory durchgehen. Nur prüfen, ob seit „Zuletzt aktualisiert“ neue PRs/Übergaben kamen (`gh pr list`, Nachrichten). Dann <Mensch> in höchstens 6 Zeilen: Lage, „Wartet auf <Mensch>“, nächster Schritt. **Nach einem Wechsel entfällt diese Meldung.** Gemeldet wird nur, was seit der Übergabe wirklich neu ist und nur <Mensch> kann.
   - Gibt es sie nicht: aus der Vorlage unten anlegen. Danach `echo HQ.md >> "$(git rev-parse --git-common-dir)/info/exclude"` (nur wenn noch nicht drin). Ziel bei <Mensch> erfragen, falls es nicht klar ist.
5. Offene Punkte sofort angehen (Jetzt statt später).

## Wechsel (frische HQ statt vollem Kontext) – automatisch, ein Paket, still
Auslöser: der Hook `hq-kontext` (ab der Plugin-Einstellung `hq_wechsel_ab`, Standard 350000 Tokens), ein vorgemerkter Wechsel (Zeile `- [ ] HQ-Wechsel steht an` in HQ.md, die der Hook am Turn-Ende erneut anstößt, höchstens 3-mal) oder `/hq <projekt> wechsel` von <Mensch>. Der Hook meldet sich am **Ende jedes Turns**, egal ob <Mensch>, eine Unter-Session oder eine Benachrichtigung den Turn ausgelöst hat. Die HQ wechselt dann **sofort und von selbst**: ohne Rückfrage (Auto-Archiv auf Wunsch von <Mensch> vom 10.12.2026), ohne auf die neue HQ zu warten und ohne Meldung an <Mensch>. Was der Turn sonst zu tun hatte, ist zu diesem Zeitpunkt erledigt. Ist es das nicht, erst fertig machen oder als ersten offenen Punkt für die neue HQ in HQ.md eintragen.

**Vorbedingung:** Nur weitermachen, wenn im eigenen Worktree eine `HQ.md` liegt und der eigene Titel (`get_session self`) mit „HQ “ beginnt, weder „(alt)“ noch „(gescheitert)“ enthält und mit der ersten Zeile von HQ.md ohne „# “ übereinstimmt. Bei allen drei Prüfungen ist Groß- und Kleinschreibung egal. Diesen Titel als <Titel> merken und unten überall verwenden. Sonst sofort stoppen und <Mensch> eine Zeile schreiben: Diese Session ist keine HQ, oder Titel und HQ.md passen nicht zusammen.

**Vorbereiten:**
1. **HQ.md vollständig aktualisieren:** Lage, offene Punkte, „Wartet auf <Mensch>“, alle Unter-Sessions mit ID/Auftrag/Stand, laufende Abnahmen, nächste Schritte, Zeitstempel. Die neue HQ kennt nur HQ.md. Eine Zeile „HQ-Wechsel steht an“ dabei **löschen**, sonst stößt der Hook bei der neuen HQ sofort wieder einen Wechsel an. `HQ.alt.md` und `HQ.gescheitert.md` in `"$(git rev-parse --git-common-dir)/info/exclude"` eintragen (nur was noch nicht drin ist).
2. **Aufräumen:** Laufende Hintergrundaufgaben dieser Session beenden (`TaskStop`), denn sie blockieren das Archivieren. Was noch zu Ende laufen muss, steht in HQ.md.

**Paket** (alles im selben Durchgang):
3. **Übergabedatei anlegen:** `grep -v 'HQ-Wechsel steht an' HQ.md > HQ.alt.md` (Kopie **ohne** Vormerkzeile, damit die neue HQ nicht gleich wieder wechselt). Noch ist diese Session die HQ.
4. **Neue HQ losschicken:** `start_session` mit context `fresh`, `use_worktree: true`, `branch_name: "hq-<projekt>"` und Titel <Titel>. Brief: „Du bist die neue <Titel>. Rufe sofort den Skill `work-convention:hq` mit dem Argument `<projekt>` auf (Skill-Werkzeug, Fall ‚Nach einem Wechsel‘). Vorgänger-Session (ausgenommen von der Doppel-HQ-Prüfung): <alte ID>. Übergabedatei: <alter Worktree>/HQ.alt.md.“ Ein Brief, der mit `/hq …` beginnt, wird nicht als Befehl ausgeführt, sondern kommt als Text an (getestet am 10.12.2026). **Eigener Worktree, nicht `use_worktree: false`:** Teilt die neue HQ den Worktree der alten, archiviert die App sie mit, und sie lässt sich nicht abkoppeln (getestet am 10.12.2026).
   - **Abgelehnt wegen des Auslösers** („Start sessions only on the user's own words …“; so z. B. nach einer Hintergrundaufgabe, getestet, oder nach einer Session-Nachricht, laut Fehlertext): `rm HQ.alt.md`, in HQ.md ganz oben unter „Offene Punkte“ `- [ ] HQ-Wechsel steht an` eintragen (falls noch nicht da) und den Turn still beenden. Der Hook stößt den Wechsel am Ende der nächsten Turns erneut an, er zählt dabei selbst mit. Nach dem Ende einer eigenen Unter-Session ließ die App den Start zu (getestet). Keine Meldung an <Mensch>. **Ausnahme beim letzten Versuch** (der Anstoß sagt „3/3“): Lehnt die App wieder ab, die Zeile zu `- [ ] HQ-Wechsel steht an (wartet auf <Mensch>)` ändern und <Mensch> genau eine Zeile schreiben: „HQ-Wechsel steht an, die App startet die neue HQ nur auf deine Nachricht.“ Danach stößt der Hook nur noch bei einer Nachricht von <Mensch> an.
   - **Anderer oder unklarer Fehler:** Erst prüfen, ob die neue HQ doch entstanden ist (`list_sessions`: eine Session mit dem Titel <Titel>, die nicht diese ist und eben erst angelegt wurde). Gibt es sie, mit ihrer ID bei 5 weitermachen. Sonst `rm HQ.alt.md`, <Mensch> eine Zeile mit der genauen Meldung, als HQ weiterarbeiten. Ende.
5. **Abgeben:** `set_session_title` → „<Titel> (alt)“, dann `rm HQ.md`. Ab jetzt ist diese Session keine HQ mehr. `HQ.alt.md` bleibt als Übergabedatei und Sicherung.
6. **Abkoppeln:** `detach_session` für die neue HQ und für jede eigene Unter-Session (`list_sessions` mit `linked: true`: `startedBy` oder `nestedUnder` = eigene ID). Sonst archiviert die App fertige Unter-Sessions mit.
7. **Umleiten:** jeder laufenden Unter-Session per `send_message` die neue HQ-ID schicken, mit dem Satz „Nur die ID tauschen, nicht weitermelden.“
8. **Pin umsetzen:** War diese Session angepinnt, `set_pinned` für die neue HQ auf `true` und für `self` auf `false`. Angepinnte Sessions archiviert die App nicht.
9. **Still bleiben:** <Mensch> bekommt keine Meldung. Der Wechsel läuft im Hintergrund, die neue HQ ist an Titel und Pin zu erkennen.
10. **Selbst archivieren:** `archive_session` mit `session_id: "self"`, reason „HQ-Wechsel: abgelöst von <neue ID>“. Damit endet diese Session. Den alten Worktree nicht löschen: Die App lässt ihn stehen, `HQ.alt.md` bleibt als Sicherung.

Lässt sich in 6 eine Session nicht abkoppeln: 7–8 trotzdem ausführen, 10 nicht. Dasselbe gilt, wenn die App das Archivieren ablehnt: kein zweiter Versuch. Die neue HQ läuft in jedem Fall weiter. Diese Session behält „(alt)“ und schreibt <Mensch> eine Zeile mit dem Grund. Nur bei Fehlern meldet sich überhaupt jemand.

Sonst wird nichts automatisch archiviert. Die App-Einstellungen `auto_archive_*` bleiben aus, Unter-Sessions und gescheiterte HQs bleiben stehen.

## Regeln für die HQ (gelten die ganze Session)
- **Sprachrohr:** Nur die HQ spricht für dieses Projekt mit <Mensch>. Unter-Sessions melden per `send_message` an die HQ, nie an <Mensch>.
- **Selbst klären:** Was die HQ selbst klären kann, klärt sie selbst. An <Mensch> geht nur, was **nur <Mensch>** kann: Entscheidungen, Logins/2FA, Geld, Freigaben bei Außenwirkung.
- **Bündeln:** Dinge für <Mensch> zuerst unter „Wartet auf <Mensch>“ sammeln. Dann gebündelt melden, wichtigstes zuerst, mit einer klaren Frage. Was sich nicht geändert hat, wird nicht wiederholt.
- **HQ-Wechsel sind still:** Erfährt eine Session von einem HQ-Wechsel, egal ob im eigenen Projekt oder in einer anderen HQ, trägt sie die neue ID still ein (HQ.md, Memory, Listen) und erwähnt das <Mensch> gegenüber nicht. Gemeldet wird nur ein Fehler beim Wechsel.
- **Neue Aufträge** (Übergaben von <Partner>, Issues, Einladungen) kommen als Nachricht. Sofort in „Offene Punkte“ eintragen und anfangen.
- **Die HQ dirigiert, sie baut nicht selbst.** Bauen, Testen, Recherchieren machen Unter-Sessions bzw. Agenten; die HQ plant, verteilt, nimmt ab (`/abnahme`), mergt und hält HQ.md aktuell. So bleibt ihr Kontext klein.
- **Unter-Sessions** arbeiten in eigenen Worktrees, nie im HQ-Worktree. Jeder Brief enthält den Block unten.
- **Merge-Tor:** Die HQ ist Hüterin des Merge-Tors ihres Projekts. Unter-Sessions bauen und öffnen PRs; die HQ führt `/abnahme <pr>` aus und mergt bei BESTANDEN. Bei NICHT BESTANDEN gehen die Befunde an die Unter-Session zurück. Der Mensch gibt nur bei Außenwirkung oder rotem Security-Befund zusätzlich frei. Gemergtes mit Beleg in HQ.md und gebündelt an den Menschen melden.
- **HQ.md nachziehen** nach jedem nennenswerten Schritt: Lage, Stand der Unter-Sessions, Entscheidungen, Zeitstempel.

## Vorlage HQ.md
```markdown
# <Titel>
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
Sprachrohr-Regel: Du bist Unter-Session der <Titel> (Session-ID <HQ-ID>).
Fragen, Blocker, Zugänge und Ergebnisse schickst du per send_message an <HQ-ID>.
Du fragst <Mensch> nie selbst und wartest nie in deiner Session auf <Mensch>.
Akzeptanzkriterien (Ticket <PREFIX-nr>): <Liste>. Du testest mit Beleg, öffnest den PR über /fertig
und meldest ihn der HQ. Du mergst nie selbst – die HQ nimmt mit /abnahme ab und mergt.
```
Dazu im Brief: Ziel, Kontext, Dateien/Branch, Ticket, was „fertig“ heißt. Danach die Zeile in „Unter-Sessions“ eintragen.
