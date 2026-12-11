---
name: aufraeumen
description: "Claude-Sessions und Seitenleiste aufräumen: Bestand aufnehmen (lokale Sessions, Konto-Kopien auf claude.ai/code, geplante Aufgaben), Lagebild zeigen, Plan in Gruppen vorlegen, nur nach Ja je Gruppe archivieren/löschen. Nutzen bei „Seitenleiste ist voll“, „Sessions aufräumen“, „Claude ordnen“, „ich hab keinen Überblick mehr über meine Sessions“."
disable-model-invocation: true
---

# Sessions und Seitenleiste aufräumen

Gilt für Justin und Patrick. Jeder räumt die eigenen Rechner und das eigene Konto auf.

## Harte Regeln
- Erst nur lesen. Archivieren oder löschen nur nach ausdrücklichem **Ja je Gruppe**. Ein Ja zur einen Gruppe gilt nicht für eine andere.
- Nichts selbst entscheiden. Unklare Fälle werden gefragt, nicht eingeordnet.
- Das **Auto-Archiv bleibt aus.** Die Einstellungen `auto_archive_*` nicht einschalten. Einzige Ausnahme: `/hq <projekt> wechsel` archiviert die abgelöste HQ selbst.
- Archivieren ist der Standard, weil es sich rückgängig machen lässt. Löschen nur bei Gesichertem (siehe Tabelle).
- Wird etwas abgelehnt: nicht umgehen, sondern fragen.
- Das eigene Claude-Fenster nie per computer-use bedienen. Die Konto-Liste läuft über Claude in Chrome.

## Wichtig zu wissen
- **Die Seitenleiste hat zwei Quellen:**
  - `list_sessions` zeigt nur die lokalen Sessions **dieses Rechners**.
  - Die Seitenleiste zeigt zusätzlich die **Konto-Kopien** von claude.ai/code: Cloud-Sessions und die Remote-Control-Spiegel jeder lokalen Session.
  - Wird lokal gelöscht, bleibt der Spiegel als „Offline“ stehen. Ohne den Konto-Schritt bleibt die Leiste also voll.
- **Lokale Sessions** räumt jeder Rechner selbst auf. Die **Konto-Kopien** kann jeder Rechner über Chrome aufräumen.

## Ablauf
1. **Regeln lesen:** In `~/.claude/projects/*/memory/MEMORY.md` die Einträge zu Sessions und Sprachrohr beachten. In `~/.claude/CLAUDE.md` steht die Liste der HQ-Sessions.
2. **Bestand aufnehmen (nur lesen):**
   - **Lokal:** `list_sessions` mit `limit: 500`, für die Zählung zusätzlich mit `include_archived: true`. Im Scratchpad mit Python auswerten: Titel, Status, PR-Status, letzte Aktivität, `startedBy`, `pinned`.
   - **Konto:** In Chrome `https://claude.ai/code` öffnen. Mit `javascript_tool` so lange auf „N weitere in Letzte Elemente anzeigen“ klicken, bis nichts mehr kommt. Dann alle `a[href^="/code/session_"]` einsammeln. Die Endung des Labels sagt, was der Eintrag ist:
     - `Cloud` (evtl. `· Gemergt`) = Cloud-Session
     - `apps · Offline` bzw. `Remote Control · Offline` = toter Spiegel
     - `· Verbunden` oder `Läuft` = lebt gerade
     - ohne Endung = angepinnt
   - **Automatik:**
     - `list_scheduled_tasks`
     - `CronList`
     - unter Windows zusätzlich `schtasks /Query /FO LIST /V`, gefiltert nach Claude und Projektnamen
   - **Rest:** `get_settings` (nur lesen), `list_sections`, `list_artifacts`, Plugins in `~/.claude/settings.json`
3. **Einordnen:**

   | Gruppe | Was | Vorschlag |
   |---|---|---|
   | Bleibt immer | angepinnt, Titel „HQ …“, läuft/`working`, offene PR, „Verbunden“, in den letzten 24 h aktiv | nichts |
   | Gesichert | Auto-Läufe (geplante Aufgabe, Bot, Wache), Session mit gemergter PR | löschen (lokal) oder archivieren |
   | Rest lokal | alles andere | archivieren |
   | Konto „Offline“ | tote Spiegel | archivieren |
   | Konto „Cloud“ | alte Cloud-Sessions, auch gemergte | archivieren |
   | Unklar | gehört zu keinem Projekt, sieht wichtig aus | fragen |

4. **Lagebild zeigen:** Pro Gruppe die Anzahl, 2–3 Beispiele und was danach stehen bleibt. Gibt es laut Memory ein Lagebild-Artifact, dieses mit `edit_version` auf den neuen Stand bringen. Sonst eine Tabelle im Chat.
5. **Fragen:** Gruppe für Gruppe, je **eine** klare Frage, z. B. „Soll ich die 34 lokalen Rest-Sessions archivieren?“ Dann auf das Ja warten.
6. **Ausführen** (nur die freigegebene Gruppe):
   - **Lokal archivieren:** `archive_session` mit `session_id` und `reason`. Meldet ein Hook „hook changed this call's input“, denselben Aufruf **genau** mit der gemeldeten Eingabe (inkl. `session`) wiederholen. Mehrere Aufrufe in einer Nachricht sind in Ordnung.
   - **Lokal löschen:** `delete_session` mit höchstens 25 IDs pro Aufruf. Der Nutzer bestätigt auf der Karte. Teilt sich eine Session den Worktree mit einer anderen, wird sie übersprungen. Dann archivieren.
   - **Konto archivieren:** Das Skript unten in Chrome per `javascript_tool` auf claude.ai/code ausführen. Den Filter so anpassen, dass er nur die freigegebene Gruppe trifft. Den Tab danach schließen.
   - **Geplante Aufgaben:** Alte Einmal-Termine und tote Aufträge nur mit eigenem Ja löschen.
7. **Prüfen:** Erneut `list_sessions` aufrufen und die Konto-Liste neu einsammeln. Zahlen vorher und nachher nennen. Was nicht ging, ehrlich mit Grund nennen.
8. **Abschluss:** Wie viele gelöscht, archiviert und behalten wurden. Dazu, was nur der Nutzer tun kann, z. B. den Skill auf dem anderen Rechner laufen lassen.

## Skript: Konto-Kopien archivieren
```js
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
for (let i=0;i<10;i++){const b=[...document.querySelectorAll('button')].find(e=>/weitere in Letzte Elemente anzeigen/.test(e.getAttribute('aria-label')||e.textContent)); if(!b)break; b.click(); await sleep(1000);}
const done=[],fail=[];
for (let r=0;r<80;r++){
  const a=[...document.querySelectorAll('a[href^="/code/session_"]')].find(a=>{const t=(a.getAttribute('aria-label')||a.textContent).trim(); return /(Offline|Cloud)( · Gemergt.*)?$/.test(t)&&!fail.includes(t);});
  if(!a)break;
  const label=(a.getAttribute('aria-label')||a.textContent).trim();
  const name=label.replace(/ (apps|Remote Control) · Offline$/,'').replace(/ Cloud( · .*)?$/,'');
  const btn=[...document.querySelectorAll('button')].find(b=>(b.getAttribute('aria-label')||'')==='Weitere Optionen für '+name);
  if(!btn){fail.push(label);continue;}
  btn.click(); await sleep(500);
  const item=[...document.querySelectorAll('[role="menuitem"]')].find(m=>m.textContent.trim().startsWith('Archivieren'));
  if(!item){fail.push(label);continue;}
  item.click(); await sleep(1000); done.push(label);
}
({done:done.length,fail,rest:[...document.querySelectorAll('a[href^="/code/session_"]')].map(a=>(a.getAttribute('aria-label')||a.textContent).trim())})
```

## Typische Ursachen für neue Unordnung
- **Häufig laufende geplante Aufgaben** legen bei jedem Lauf eine neue Session an. Dann vorschlagen, sie seltener laufen zu lassen.
- **Bots, die Sessions oder Worktrees starten,** können in eine Schleife geraten. Dann die Logs prüfen.
- **Remote Control beim Start** spiegelt jede Session ins Konto. Diese Spiegel bei jedem Durchgang mit aufräumen.
