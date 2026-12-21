# MIGRATE-037 – Einfrier-Stand nach v4 (Belege)

Stand 2026-12-21. Das Repo ist öffentlich: Es stehen nur Summen, Zähler und Links. Keine Pfade, keine Prompts, keine Rohdaten.

Ticket: [#53](https://github.com/KornmuellerConsulting/work-convention-plugin/issues/53). Entscheidungen von Justin vom 21.12.2026, die hier gelten:

- [#38](https://github.com/KornmuellerConsulting/work-convention-plugin/issues/38) ist ohne Ersatz geschlossen.
- [#50](https://github.com/KornmuellerConsulting/work-convention-plugin/issues/50) (Runner) und [#51](https://github.com/KornmuellerConsulting/work-convention-plugin/issues/51) (Tor in allen privaten Repos) zählen nicht zum Einfrier-Stand. Sie kommen danach als Ausrollen, #50 bei der HQ Server-Umzug.
- [#57](https://github.com/KornmuellerConsulting/work-convention-plugin/issues/57) (Tor-Härtung) kommt nach dem Einfrieren auf eine Reparaturliste.

## K1 – Abschlusskriterien aus #53

Gemeint ist: „erfüllt“ nur mit Link auf den PR oder Beleg. Alles andere steht als „nicht erfüllt“ mit Grund und Ticket.

### 1. Alle v4-Tickets gemergt

| Ticket | Stand | Beleg |
|---|---|---|
| P1b (apps#1919) | erfüllt, gemergt 18.12. | [apps#1919](https://github.com/KornmuellerConsulting/apps/pull/1919) |
| #46 (MIGRATE-030, P2 Startlast) | erfüllt, gemergt 18.12. | [#54](https://github.com/KornmuellerConsulting/work-convention-plugin/pull/54) |
| #49 (MIGRATE-033, P5 Vor-Tor) | erfüllt, gemergt 18.12.; Nachbesserungen [#56](https://github.com/KornmuellerConsulting/work-convention-plugin/pull/56), [#58](https://github.com/KornmuellerConsulting/work-convention-plugin/pull/58), [#64](https://github.com/KornmuellerConsulting/work-convention-plugin/pull/64) | [#54](https://github.com/KornmuellerConsulting/work-convention-plugin/pull/54) |
| #47, #48, #52 (Bündel P3, P4, MIGRATE-036) | erfüllt, gemergt 19.12. | [#55](https://github.com/KornmuellerConsulting/work-convention-plugin/pull/55) |
| #50 (MIGRATE-034, Runner) | **nicht erfüllt, bewusst nicht Teil des Einfrier-Stands** (Entscheidung Justin, 21.12.). Kommt als Ausrollen nach dem Einfrieren, bei der HQ Server-Umzug. | Ticket #50 bleibt offen |
| #51 (MIGRATE-035, Tor für übrige private Repos) | **nicht erfüllt, bewusst nicht Teil des Einfrier-Stands** (Entscheidung Justin, 21.12.). Kommt als Ausrollen nach dem Einfrieren. | Ticket #51 bleibt offen |

### 2. Endmessung gegen die Baseline

**Nicht erfüllt.** Grund: Die Endmessung läuft über 6 Tage nach dem Merge des Bündels (#55, 19.12. 17:32 UTC), also frühestens bis 25.12. Heute liegt nur ein Zwischenwert vor (Abschnitt „K2“). Ticket: #53.

### 3. Kanarien-Auswertung

**Nicht erfüllt.** Das Protokoll steht in `docs/MODEL_ROUTING.md` (Abschnitt „Kanarien-Protokoll für Sonnet“, Schwellen über die ersten 15 Sonnet-Tickets). Eine Auswertung liegt im Repo und in den Tickets nicht vor, die Zählung je Ticket führt die HQ Work-Plugin in ihrer HQ.md (nicht im Repo). Als Sonnet-Bau-Tickets sind in #45 fünf vorgesehen (P2, P5, P3, P4, #52); die Schwelle von 15 ist nicht erreicht. Ticket: #53 (Auswertung nach Erreichen der Schwelle, danach als Beleg hier eintragen).

### 4. Messungen

| Messung | Stand | Beleg |
|---|---|---|
| #47 K6: eine Woche, `sleep` unter 50-mal, Bash-Anteil der Haupt-Sessions unter 25 % | **nicht erfüllt.** Grund: Die Woche nach dem Merge (19.12.) endet am 26.12.; im Ticket steht kein Messergebnis. Ticket: #47 (geschlossen, Messung hängt an #53). | [#47](https://github.com/KornmuellerConsulting/work-convention-plugin/issues/47) |
| #49 K6: Tor-Läufe je gemergtem Ticket über 10 Tickets | **nicht erfüllt.** Grund: Im Ticket steht keine Zählung, ich habe sie nicht nachgerechnet. Ticket: #49 (geschlossen, Messung hängt an #53). | [#49](https://github.com/KornmuellerConsulting/work-convention-plugin/issues/49) |
| #46 K5: Nachher-Zahl der globalen CLAUDE.md | **nicht erfüllt, nicht belegt.** Weder in #46 noch in #53 steht eine Nachher-Zahl. Ticket: #46 (geschlossen), Zahl nachliefern unter #53. | [#46](https://github.com/KornmuellerConsulting/work-convention-plugin/issues/46) |
| #46 K5: Startlast frische Bau-Session höchstens 45k | erfüllt mit Einschränkung: 43,6k, aber nur ohne Fremd-Plugins (Messung 18.12., vorher 33,0k nach Summe aus input, cache_creation und cache_read). Nicht neu gemessen. | [Kommentar in #54](https://github.com/KornmuellerConsulting/work-convention-plugin/issues/54) |
| #46 K5: Startlast frische HQ höchstens 50k | **nicht erfüllt.** Stand 18.12.: 56–59k (Angabe aus #53, seitdem nicht neu gemessen). Ticket: #53. | [#53](https://github.com/KornmuellerConsulting/work-convention-plugin/issues/53) |

## K2 – Endmessung (Zwischenwert) gegen die Baseline

Die Endmessung selbst steht aus (siehe K1, Punkt 2). Heute gibt es zwei Zahlenreihen. Keine davon ist die Endmessung, deshalb wird **keine Ersparnis behauptet**.

### Baseline (MIGRATE-027, 09.–14.12.)

Quelle: [`MIGRATE-027/baseline-09-14.json`](MIGRATE-027/baseline-09-14.json), gemessen mit `plugins/work-convention/scripts/verbrauch.py bericht`.

### Zwischenmessung 19.–21.12. (gleiches Skript, gleiche Rollenzuordnung)

Aufruf: `verbrauch.py bericht --von 2026-12-19 --bis 2026-12-21` auf Justins Mac (UTC-Grenzen). Der Zeitraum ist **kürzer** als die Baseline (3 Kalendertage statt 6), enthält den 19.12. vor dem Merge des Bündels (17:32 UTC), den 21.12. nur bis 21:20 UTC und zwei Wochenendtage. Deshalb sind nur Anteile, Mediane und Kosten je Anfrage vergleichbar, nicht der Gesamtbetrag.

| Größe | Baseline 09.–14.12. | Zwischenmessung 19.–21.12. | Differenz |
|---|--:|--:|--:|
| Anfragen | 49.863 | 12.423 | nicht vergleichbar (Zeitraum) |
| Sessions | 293 | 74 | nicht vergleichbar (Zeitraum) |
| Kosten gesamt (API-Äquivalent) | 5.123,08 $ | 958,21 $ | nicht vergleichbar (Zeitraum) |
| Kosten je Anfrage | 0,1027 $ | 0,0771 $ | −24,9 % |
| Anteil Opus (Kosten) | 99,5 % | 68,1 % | −31,4 Punkte |
| Anteil Sonnet (Kosten) | 0,4 % | 31,9 % | +31,5 Punkte |
| Anteil Haiku (Kosten) | 0,1 % | 0,1 % | 0 |
| Median-Kontext je Anfrage (Haupt) | 351k | 224k | −127k |
| P90-Kontext (Haupt) | 764k | 259k | −505k |
| Höchster Kontext (Haupt) | 977k | 307k | −670k |
| Anfragen über 400k Kontext | 41,3 % | 0,0 % | −41,3 Punkte |
| Anteil HQ / Unter-Session / Subagent / Sonstiges | 23,3 / 41,7 / 26,8 / 8,2 % | 28,3 / 42,0 / 26,2 / 3,6 % | – |
| Startlast Haupt (Median) | 102k | 101k | −1k |
| Startlast HQ (Median) | 109k | 116k | +7k |

Die Kosten sind ein API-Preis-Äquivalent nach den Preisen im Skript (Annahme, nicht amtlich).

### Verbrauchsbericht v3.4.1 (Tokens, nicht Dollar)

Der Bericht des Plugins zu v3.4.1 (24 Stunden, 19.12. 20:35 UTC bis 20.12. 20:35 UTC, Justin, 21 Sessions) zählt Tokens und keine Dollar. Er hat weder Kosten noch Median-Kontext noch Rollen, ist also **keine** vergleichbare Zahl zur Baseline.

| Teil | input | output | cache-read | cache-write |
|---|--:|--:|--:|--:|
| gesamt | 5.756 | 2.054.643 | 517.939.251 | 14.158.548 |
| Haupt-Sessions | 4.830 | 1.365.290 | 455.222.703 | 10.618.293 |
| Subagents | 926 | 689.353 | 62.716.548 | 3.540.255 |

Token-Anteil je Modell (Summe 534.158.198): Opus 22,6 %, Sonnet 76,9 %, Haiku 0,5 %. Das ist ein Anteil an Tokens, nicht an Kosten, und liegt nicht neben dem Kostenanteil der Baseline (99,5 % Opus).

### Was fehlt

- Die Endmessung über 6 Tage nach dem Merge des Bündels (frühestens bis 25.12.) und ihre Differenz zur Baseline.
- Eine Baseline im Format des Verbrauchsberichts (Tokens je 24 h): Weder #47 noch #49 noch #45 nennen eine solche Zahl. Vergleichbar ist deshalb nur `verbrauch.py bericht`.

## K4 – Kanarien-Auswertung und Messungen aus #47 und #49

- Kanarien-Protokoll: `docs/MODEL_ROUTING.md`, Abschnitt „Kanarien-Protokoll für Sonnet“. **Eine Auswertung gibt es noch nicht** (siehe K1, Punkt 3).
- [#47](https://github.com/KornmuellerConsulting/work-convention-plugin/issues/47) und [#49](https://github.com/KornmuellerConsulting/work-convention-plugin/issues/49) sind verlinkt. **Beide enthalten kein Messergebnis** für ihr K6 (siehe K1, Punkt 4).
- Die Tor-Kosten der Läufe stehen als Summen in [`MIGRATE-027/tor-laeufe-kosten.txt`](MIGRATE-027/tor-laeufe-kosten.txt) (Stand vor v4, kein Beleg für #49 K6).

## Geschlossene Lücke: opus-tests-Tags

**Erfüllt.** Justin hat am 21.12.2026 zugestimmt. Das Tag-Ruleset „opus-tests“ (ID 29860920, Ziel `refs/tags/opus-tests/*`, Regeln creation, update, deletion) ist aktiv und hat keine Ausnahme (`bypass_actors` leer; am 21.12. per API abgelesen). Gegenprobe bestanden: Mit dem Session-Token schlägt das Anlegen von `opus-tests/PROBE-001` fehl (HTTP 422; Angabe der HQ Work-Plugin, vom Bau nicht wiederholt).

Neue `opus-tests`-Tags setzt die HQ ab jetzt nur nach Justins Ja. Dafür schaltet sie die Ausnahme im Ruleset vorübergehend ein und danach wieder aus.

## Bekannte Restrisiken beim Einfrieren

1. **apps hat auf main keinen Schutz, und das ist Absicht, solange #51 offen ist.** Grund: Die Datenbrücke (JOBR-260), das Stellen-Radar (JOBR-012) und Ingest (INGEST-023) pushen seit dem 19.12. direkt auf main, mit Justins Konto; Patricks Stellen-Gespräche (JOBR-029) pushen mit seinem. Ein Schutz auf main würde alle diese Pushes stoppen. Voraussetzung für den Schutz ist, dass diese Daten auf eigene Branches statt auf main gehen. Das gehört zu #51.
2. Die übrigen gelben Punkte stehen in [#57](https://github.com/KornmuellerConsulting/work-convention-plugin/issues/57) (Prüfer-Skript gegen `main`, `tests-main` ohne Kopf-Code, YAML strukturiert prüfen) und werden dort nach dem Einfrieren als Reparatur bearbeitet.
