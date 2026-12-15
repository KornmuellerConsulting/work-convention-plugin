# MIGRATE-027 – v4 P0 Messen und Sofort-Deckel 300k (Belege)

Stand 2026-12-14, gemessen zwischen 22:55 und 23:59 UTC auf dem MacBook Pro (Claude Code 2.1.332 im Terminal, 2.1.345 in der Desktop-App). Dieselben Ergebnisse stehen gekürzt im Spezifikations-Doc „Work-Plugin v4: Effizienz-Umbau ohne Qualitätsverlust“ (Claude Doc, privat), im Abschnitt „P0-Ergebnisse“ vor dem Anhang. Er wurde am 14.12. ab 23:16 UTC eingefügt, Bestehendes blieb unverändert. Belege liegen im Ordner [`MIGRATE-027/`](MIGRATE-027/). Weil das Repo öffentlich ist, stehen dort nur Summen und gekürzte Auszüge: keine Prompts, keine Benutzerpfade, keine Connector-Namen, keine Tageszeilen und keine Limit-Ablesungen mit Zeitstempel. Session-IDs und Prüfsummen sind gekürzt. Die Tageswerte bleiben lokal und lassen sich mit den genannten Befehlen nachrechnen. Die Werkzeuge sind `plugins/work-convention/scripts/verbrauch.py` und `verbrauch-tagebuch.sh`.

## 1. Baseline je Rolle (09.–14.12., API-Preis-Äquivalent)

`python3 plugins/work-convention/scripts/verbrauch.py bericht --von 2026-12-09 --bis 2026-12-14` → [`baseline-09-14.json`](MIGRATE-027/baseline-09-14.json)

| Kennzahl | Spezifikation | Gemessen | Abweichung |
|---|---|---|---|
| Opus-Anteil an den Kosten | 99,5 % | 99,5 % | 0 |
| Kontext je Anfrage, Haupt-Sessions, Median | 353k | 351k (P90 764k, Max. 977k) | −0,6 % |
| Startlast, erste Anfrage je Haupt-Session, Median | ~100k | 102k (HQ 109k, Unter-Session 109k, Sonstiges 64k, Subagent 29k) | +2 % |
| Kosten HQ / Unter-Session / Subagent / Sonstiges | 22 / 43 / 27 / 8 % | 23,3 / 41,7 / 26,8 / 8,2 % | +1,3 / −1,3 / −0,2 / +0,2 Prozentpunkte |
| Cache-Lesen am Preis | 56 % | 56,1 % | 0 |
| Kosten über 400k Kontext | 42 % | 41,3 % | −0,7 Prozentpunkte |

Alle Werte liegen innerhalb von ±5 % mit einer Ausnahme: Der HQ-Anteil ist relativ 6 % höher. Grund ist die Rollenzuordnung, deren Methode die Spezifikation nicht festhält. Das Skript nimmt als HQ jede Session, deren Desktop-Titel mit „HQ“ beginnt oder deren Ordner `-hq-` enthält. Unter-Session ist, was laut App-Metadaten (`spawnedFrom`) von einer anderen Session gestartet wurde. Subagent ist alles unter `subagents/`, der Rest zählt als Sonstiges. Abgelöste HQs nach `/hq … wechsel` zählen so weiter als HQ. Die Summe beträgt 5.123 $ in 6 Tagen, über 293 Haupt-Sessions und 49.863 Anfragen. Der 14.12. war bei der Messung noch nicht zu Ende, deshalb weichen Median und Anteile um Zehntel von der Spezifikation ab, die um 20:35 UTC gemessen hat.

### Tor-Läufe auf GitHub (abnahme.yml)

[`tor-laeufe.tsv`](MIGRATE-027/tor-laeufe.tsv), [`tor-laeufe-kosten.txt`](MIGRATE-027/tor-laeufe-kosten.txt) (aus `gh run view --log`, Feld `total_cost_usd`)

| Kennzahl | Wert |
|---|---|
| Läufe ab 09.12. | 11 (2 success, 6 failure, 1 cancelled, 2 startup_failure) |
| Läufe mit Modellaufruf | 4, zusammen 8,25 $ |
| Ein voller Lauf (Security + Prüfung) | 1,73–2,29 $, 33–46 Züge, Jobzeit rund 5–7 min |
| Anteil an der Woche | rund 0,16 % des lokalen Verbrauchs |

Das Tor läuft mit `CLAUDE_CODE_OAUTH_TOKEN`, zählt also auf das Abo-Wochenlimit. Bei heutigem Umfang fällt das nicht ins Gewicht. P5 (weniger Tor-Läufe) spart deshalb vor allem Wartezeit, kaum Kontingent.

## 2. Die 13 offenen Fragen

| # | Frage | Antwort | Beleg |
|---|---|---|---|
| 1 | Bleibt die Session-ID bei /clear, kommen Meldungen der Unter-Sessions danach an? | **App-ID ja, CLI-ID nein. Meldungen kommen an.** Die App-ID, die Verknüpfung und das Modell bleiben, die CLI-Session-ID wechselt (ed9ea969 → f222bebf). Die SendMessage des Kindes und das App-Ereignis „hat seinen Turn beendet“ erreichten die geleerte Eltern-Session, die das Kind danach weiter als verknüpfte Session führt. Details in 2.1. | [`fragen-ausgaben.md`](MIGRATE-027/fragen-ausgaben.md) (Frage 1), T1–T8 vom 11.12. |
| 2 | Wirken `model` und `autoCompactWindow` aus `settings.local.json` in der Desktop-App? | **`model`: nein. `autoCompactWindow`: ja.** Die App startet jede Session mit festem `--model=… --effort=…` und `--project-config-root=<Haupt-Checkout>`, und das Flag schlägt die Einstellung. `autoCompactWindow` aus `.claude/settings.local.json` schlägt den globalen Wert, auch der Top-Level-Schlüssel gegen globale `modelSettings`. Für Worktree-Sessions gilt die Datei im Haupt-Checkout, ohne `--project-config-root` gälte der Worktree. Ersatzweg für `model`: `start_session(model)` bzw. `set_session_model`. | [`frage2-7-autocompact.txt`](MIGRATE-027/frage2-7-autocompact.txt), Startflags der App-Prozesse (`ps`) |
| 3 | Wirken `start_session(model)` und `set_session_model`, kippt Letzteres den globalen Standard? | **`start_session(model)`: ja.** 5 Unter-Sessions mit `model: sonnet` liefen nachweislich auf Sonnet (94 bzw. 137 Sonnet-Antworten im Transkript), die Test-HQ mit `model: haiku` auf Haiku. **`set_session_model` kippt den Standard nicht:** Das Modell der App-Sessions kommt aus der Modellwahl der App (je Nutzer gespeichert, laut `get_settings`) und wird als `--model` übergeben. Gemessen am 14.12. um 23:24 UTC: `set_session_model(Test-HQ, claude-sonnet-5-5)` stellte die Session um (die App-Metadaten zeigen danach `claude-sonnet-5-5`). `~/.claude/settings.json` blieb dabei unverändert: SHA-1 `49f027d1…` vorher und nachher, `model: opus`. | [`fragen-ausgaben.md`](MIGRATE-027/fragen-ausgaben.md) (Frage 3) |
| 4 | Kann ein PreToolUse-Hook `start_session` ohne `model` abfangen? | **Ja.** Der Hook feuert auf `mcp__ccd_session__start_session` und bekommt `tool_input.model` bzw. `title`. Exit 2 blockt: „PreToolUse:mcp__ccd_session__start_session hook error: … start_session ohne model geblockt“ (Test-HQ, 23:10:43 UTC). | [`fragen-ausgaben.md`](MIGRATE-027/fragen-ausgaben.md) (Frage 4), Zusammenfassung in 2.2 |
| 5 | Lässt sich das MCP-Profil auf neue Worktrees anwenden? | **Ja, über den Haupt-Checkout.** `deniedMcpServers` in `.claude/settings.local.json` nimmt die genannten claude.ai-Connectoren heraus (5 von 10 übrig). `ENABLE_CLAUDEAI_MCP_SERVERS=false` nimmt alle heraus (0). Da die App jede Worktree-Session mit `--project-config-root=<Haupt-Checkout>` startet, gilt eine Datei dort für alle Worktrees des Repos. Gemessen headless mit dem App-Binary. In der App selbst bestätigt das P2 mit `/context`. | [`frage5-mcp-denied.txt`](MIGRATE-027/frage5-mcp-denied.txt) |
| 6 | Warum werden trotz Tool-Search 30–34k MCP-Definitionen geladen? | **Die App lädt ihre eigenen Werkzeuge immer voll**, nicht aufgeschoben. Das sind Browser-Pane (21 Werkzeuge), Artifacts (7), Docs (3), Sitzungs- und Turn-Werkzeuge (6), Visualize (2), Terminal und Simulator (2). Dazu kommen die Namensliste aller aufgeschobenen Werkzeuge (rund 330 Namen) und die Server-Anweisungen (16.600 Zeichen). `get_usage` meldet am Start 26.407 Tokens „MCP tools“, mit nachgeladenen Werkzeugen 31.281. Hebel: Browser-Werkzeuge in den App-Einstellungen aus, wo sie nicht gebraucht werden (die Entscheidung trifft Justin); ungenutzte Connectoren je Repo über `deniedMcpServers` (Frage 5) aus. | [`fragen-ausgaben.md`](MIGRATE-027/fragen-ausgaben.md) (Frage 6), `get_settings` browser_tools=On |
| 7 | Woher kommt die Compact-Grenze bei rund 970k? | **Aus `~/.claude/settings.json`:** `modelSettings.<modell>.autoCompactWindow: 1000000` für alle 10 Modelle, seit der Einrichtung des MacBook am 09.12. Die App kompaktiert bei 97 % des Fensters, also bei 970k. Ohne Eintrag gälte „auto“: 400k, Compact bei rund 367k. Behoben am 14.12. um 23:04 UTC durch die HQ: alle Einträge stehen auf 300000. | `get_usage` (contextWindow 1000000, autoCompactsAtPercent 97), [`frage2-7-autocompact.txt`](MIGRATE-027/frage2-7-autocompact.txt) |
| 8 | Welche Cache-Dauer wirkt in Haupt-Session und Subagenten? | **Haupt-Sessions 1 h, Subagenten 5 min.** Gemessen: 100 % des Cache-Schreibens bei HQ, Unter-Session und Sonstiges als `ephemeral_1h`, bei Subagenten 0 %, also alles 5 min. Mit 5 min verfällt ein Subagenten-Cache schon bei einer kurzen Pause, mit 1 h bleibt der Haupt-Cache stündlich warm. | [`baseline-09-14.json`](MIGRATE-027/baseline-09-14.json) `cache_schreiben_1h_pct` |
| 9 | Löst `send_message` UserPromptSubmit aus? | **Ja**, in App-Version 2.1.345 auch für App-Ereignisse. Protokolliert: `<cross-session-message from=…>` (HQ, 23:08:22 und 23:11:16), `<system-reminder>` von verknüpften Sessions (23:10:34, 23:11:52), `<task-notification>` (23:11:27). Ersatzweg: Die Ruhe-Wache (P4) muss diese Präfixe erkennen und durchlassen. Wie empfindlich das ist, zeigt ein Vorfall im Test: Ein Test-Hook blockte eine echte Nachricht an die HQ, weil sie den Testmarker enthielt. | [`fragen-ausgaben.md`](MIGRATE-027/fragen-ausgaben.md) (Frage 9), Zusammenfassung in 2.2 |
| 10 | Hat ein Haiku-Subagent Bash, im Vorder- und im Hintergrund? | **Ja, beides.** Ausgaben „P0-HAIKU-VORDERGRUND 2026-12-14T23:11:22Z“ und „P0-HAIKU-HINTERGRUND 2026-12-14T23:11:24Z“. Jeder Haiku-Subagent (general-purpose) startete mit rund 72k Tokens. P2 muss die Agent-Hüllen also schlank machen, sonst frisst die Startlast den Preisvorteil. | [`fragen-ausgaben.md`](MIGRATE-027/fragen-ausgaben.md) (Frage 10) |
| 11 | Verhindert ein Block in UserPromptSubmit den Neuaufbau des Zwischenspeichers? | **Ja.** Headless: Der geblockte Prompt hatte `num_turns 0`, `total_cost_usd 0` und 0 Tokens, der Kontrollprompt 57.680 Cache-Schreib-Tokens. Desktop: Die geblockte Nachricht an die HQ (23:08:22) erzeugte nur einen Systemeintrag „UserPromptSubmit operation blocked by hook“ und keine Antwort des Modells. | [`frage11-ups-block-headless.txt`](MIGRATE-027/frage11-ups-block-headless.txt) |
| 12 | Liefert `transcript_path` die Kontextgröße zuverlässig? | **Ja.** Die letzte `usage` im Transkript (Eingabe + Cache-Lesen + Cache-Schreiben) ergab 248.194, `get_usage` im selben Moment 248.333. Das sind 0,06 % Abweichung, eine Anfrage Verzug. | [`fragen-ausgaben.md`](MIGRATE-027/fragen-ausgaben.md) (Frage 12) |
| 13 | Zählt das Wochenlimit proportional zum API-Preis? | **Für Opus ja, innerhalb von ±7 %.** Über längere Abschnitte kostet ein Prozentpunkt 29,8 $, 26,0 $ und 28,3 $ (5, 12 und 62 Punkte). Kurze Abschnitte mit 1 Punkt sind wegen der ganzzahligen Prozentwerte unbrauchbar. Eine volle Woche entspricht also rund 2.800 $ API-Äquivalent. Ob Sonnet im selben Verhältnis zählt, ist offen: Bisher laufen 99,5 % Opus. Das Tagebuch misst es ab P1. | `verbrauch.py proportion` (die Rohwerte mit Zeitstempeln bleiben lokal, siehe oben) |

### 2.1 Frage 1: /clear und Meldungen der Unter-Sessions

Belegt aus T1–T8 (MIGRATE-026, 11.12., Wegwerf-HQ auf Haiku):
- Nach `clear_session` bleiben App-Session-ID, Titel, Pin, Verknüpfung (`parentSessionId`), Worktree, Modell und Denkstufe. Die CLI-Session-ID wechselt bei jedem Clear, z. B. 00969f4b → af787650 → 3b000f03. SessionStart meldet in der App „startup“, nicht „clear“.
- Nachrichten an die geleerte Session kommen vor und nach dem Clear an.
- Ein Clear wird abgelehnt, solange ein Turn oder Hintergrundarbeit läuft.

**Direkter Test am 14.12., 23:25–23:27 UTC:** Test-HQ `local_2da247e0` (Eltern-Session) mit Kind `local_4e1714fd` („P0-Kind B“, Haiku).
1. Vor dem Clear: CLI-ID der Test-HQ `ed9ea969…`, Verknüpfung des Kindes auf `local_2da247e0`.
2. `clear_session(local_2da247e0)` → „Cleared session … (folder, model and settings kept)“. Danach `list_events`: 0 Nachrichten, `cliSessionId` vorerst leer, App-ID und Verknüpfung unverändert.
3. ECHO an das Kind. Das Kind schickt den Text per SendMessage an seine Eltern-Session.
4. In der geleerten Test-HQ, jetzt unter der neuen CLI-ID `f222bebf…`, kam zuerst die `<cross-session-message from="local_4e1714fd…">` mit dem ECHO-Text an. Danach folgte das App-Ereignis „The session "P0-Kind B …" you started … finished a turn“ mit `<side-sessions-event>`. In der Notiz „Linked sessions now“ steht das Kind weiter.

**Ergebnis: Ja.** Meldungen und Turn-Ende-Ereignisse von Unter-Sessions erreichen die Eltern-Session auch nach /clear. Der Ersatzweg wird nicht gebraucht. Für P4 bleibt eines zu beachten: Die geleerte Session kennt den Zusammenhang nicht mehr. Ohne HQ.md hält sie eine Meldung für zusammenhanglos, die Test-HQ antwortete „Er enthält keinen Auftrag“. Nach /clear muss HQ.md also neu geladen werden, bevor Meldungen verarbeitet werden.

**Nebenbefund Karten unter Remote Control:** Den Weg über eine Karte versperrte die App zunächst. Aus einem Turn, den eine Session-Nachricht ausgelöst hat, startet sie keine Session, sie lässt dann nur Karten vorschlagen. In einer Session mit aktivem Remote Control schlägt sie aber auch keine Karte vor. Die Werkzeugantwort nennt diesen Grund selbst: „Nothing was proposed. The user is working over Remote Control and may not see a session card“. Das gilt auch, wenn der Mensch am Mac sitzt, und auch mit neuem Titel und `name` („P0-Kind B“) ohne zuvor zurückgezogene Karte. Gestartet wurde das Kind schließlich in einem Turn, den Justin in der Test-HQ selbst getippt hat (`initiation: user_asked`). **Folge für P4:** Eine HQ mit aktivem Remote Control kann in Turns, die Nachrichten ausgelöst haben, weder Sessions starten noch Karten vorschlagen.

### 2.2 Hook-Protokoll (Zusammenfassung)

Testhooks in `.claude/settings.local.json` des Haupt-Checkouts, vom 14.12. 23:08 bis zum Testende. Sie protokollierten Ereignis, Zeit, Session-ID, Werkzeug, `model` und Titel. Das Protokoll selbst bleibt lokal, weil es Prompt-Anfänge enthält.

| Zeit (UTC) | Session | Ereignis | Befund |
|---|---|---|---|
| 23:08:14 | diese Session | PreToolUse `start_session` mit `model` | Hook sieht `tool_input.model` und `title` (Frage 4) |
| 23:08:22 | HQ | UserPromptSubmit auf `<cross-session-message …>` | Session-Nachricht löst UserPromptSubmit aus. Der Marker-Block hielt sie an, ohne Modellanfrage (Fragen 9 und 11) |
| 23:10:34 | Test-HQ | SessionStart `startup`, danach UserPromptSubmit auf `<system-reminder>` | Der Brief einer gestarteten Session läuft durch UserPromptSubmit |
| 23:10:43 | Test-HQ | PreToolUse `start_session` ohne `model` | per Exit 2 geblockt (Frage 4) |
| 23:10:46 | Test-HQ | PreToolUse `start_session` mit `model: claude-haiku-5-5` | durchgelassen |
| 23:10:51, 23:11:52 | diese Session, HQ | UserPromptSubmit auf `<system-reminder>` (Ereignis einer verknüpften Session) | auch App-Ereignisse lösen ihn aus (Frage 9) |
| 23:11:27 | diese Session | UserPromptSubmit auf `<task-notification>` (2×) | auch Meldungen von Hintergrund-Agenten (Frage 9) |

## 3. Sofort-Deckel 300k

- **Ursache der 970k-Grenze:** siehe Frage 7.
- **Wirksam seit 2026-12-14 23:04 UTC** (15.12. 00:04 Ortszeit): In `~/.claude/settings.json` stehen alle `modelSettings.*.autoCompactWindow` auf 300000, gesetzt von der HQ, Sicherung `settings.json.vor-deckel`. Gemessene Wirkung: Neue Sessions haben `contextWindow 300000` und kompaktieren bei 89 %, also bei rund 267k. Beleg ist die Test-HQ, gestartet 23:10 UTC. Headless zeigt `/autocompact` für Haiku und Opus „300k tokens (from settings)“.
- **Neue Opus-Bau-Session (Beleg A):** `local_7bf0e61d…`, gestartet von der HQ am 14.12. um 23:34:31 UTC mit `model: claude-opus-5-5` und dem Deckel-Satz aus dem Bau-Brief. Ihr `get_usage` um 23:34:35 im Transkript: `"contextWindow": 300000`, `"autoCompactsAtPercent": 89`, `"tokensUsed": 111381`.
- **Neue Opus-HQ (Beleg B):** Die HQ Work-Plugin (`local_cb4ffdc2…`, Opus) bekam nach einem Neustart ihres Prozesses ein frisches Fenster. Mein `get_usage` darauf am 14.12. gegen 23:36 UTC: `"contextWindow": 300000`, `"autoCompactsAtPercent": 89`, `"tokensUsed": 135644`. Vor dem Neustart, um 23:22, waren es 1000000 und 97 %.
- **Neue Session auf Haiku/Sonnet:** Die Test-HQ wurde per `set_session_model` auf Sonnet umgestellt. `get_usage` um 23:22 UTC zeigt `contextWindow 300000`, `autoCompactsAtPercent 89` und 108k belegt.
- **Laufende Sessions übernehmen den Deckel nicht.** Diese Session, gestartet 22:54 UTC, stand um 23:09 weiter auf `contextWindow 1000000`. Die HQ Work-Plugin stand um 23:22 auf `1000000` bei 97 %. Sie und alle langen Sessions bekommen den Deckel erst nach einem Neustart des Session-Prozesses, also Stoppen und Fortsetzen oder einem App-Neustart. `/clear` behält den Prozess (T1–T8) und reicht deshalb voraussichtlich nicht. Das prüft P4.
- **Verankert:** `/hq` prüft beim Einrichten mit `get_usage`, ob `contextWindow` höchstens 300000 beträgt. Sonst bekommt der Mensch eine Zeile, und die HQ ändert selbst nichts. Der Bau-Brief bekommt den Satz „Prüf zuerst mit `get_usage`, dass `context.contextWindow` höchstens 300000 ist; sonst meld es mir, bevor du baust.“ Ein `healthcheck.sh` warnt, wenn ein Fenster über 300k liegt.
- **P90-Messung:** gestartet am 2026-12-14 um 23:04 UTC und nur über Sessions, die danach begonnen haben: `bash plugins/work-convention/scripts/verbrauch-tagebuch.sh p90 2026-12-14T23:04:00Z`. Das Ziel ist ein P90 unter 320k. Die Auswertung nach 24 h folgt ab 2026-12-15 23:04 UTC. Stand 23:14 UTC: 3 Sessions, 10 Anfragen, P90 108k.

## 4. get_usage-Tagebuch

- **Ablage:** `${CLAUDE_PLUGIN_DATA}/verbrauch/tagebuch.jsonl`, auf dem MacBook also `~/.claude/plugins/data/work-convention-kornmueller-empire/verbrauch/tagebuch.jsonl`. Ohne `CLAUDE_PLUGIN_DATA` schreibt es nach `~/.claude/work-convention/verbrauch/`. Der Ordner hat 0700, die Datei wird nie committet und nichts verlässt den Rechner. Das Skript enthält kein curl, gh oder nc, der Test prüft das.
- **Lauf:** `usage-bericht.sh auto` startet es asynchron beim Sessionstart, höchstens alle 20 h, ohne neuen Hook. Es trägt die abgeschlossenen UTC-Tage der letzten 7 Tage nach, nie den laufenden. Von Hand: `verbrauch-tagebuch.sh tag JJJJ-MM-TT`.
- **Format:** je Tag eine JSON-Zeile mit `tag`, `kosten_usd`, `anteil_rolle_pct`, `anteil_modell_pct`, `anteil_bestandteil_pct`, `anteil_ueber_400k_pct`, `kontext_haupt_k` (Median, P90, Max.), `startlast_k`, `cache_schreiben_1h_pct` und `plan`. `plan` sammelt alle get_usage-Ablesungen des Tages (Wochenlimit in %, Reset) aus den Transkripten. Jede Session, die `get_usage` aufruft, liefert damit einen Messpunkt, `/hq` tut das ab jetzt bei jedem Einrichten. `verbrauch.py proportion` rechnet daraus Dollar je Prozentpunkt (Frage 13).
- **Erster Lauf:** 14.12. 23:14 UTC, Tage 07.–13.12. eingetragen. Um 23:43 UTC wurde es an den Ort verlegt, den auch der Hook nutzt (`CLAUDE_PLUGIN_DATA` gesetzt), damit kein zweites Tagebuch entsteht. Das Format zeigt [`tagebuch-format.txt`](MIGRATE-027/tagebuch-format.txt), mit erfundenen Werten. Die echten Zeilen bleiben lokal, weil sie ein Nutzungsprofil ergeben.
