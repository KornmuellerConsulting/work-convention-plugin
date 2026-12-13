# PLUGIN-045: Vergleich der Merge-Wache mit v2.10.4 (1038 Fälle)

Akzeptanzkriterium 2 von PLUGIN-045: Die Merge-Wache ist nirgends schwächer als v2.10.4.

## Methode
- **Fälle:** alle 1038 Repro-Fälle aus den Abnahmen und Sicherheitsprüfungen zu #32 und #33. Es sind Bash-Befehle mit und ohne Merge, darunter Umgehungsversuche über Vorspann, Quoting, Heredocs, Pipes und Variablen.
- **Alt:** `pre-bash-guards.sh` aus v2.10.4 (main vor v3). **Neu:** `guards.sh` mit `hooks/uebergang/merge-wache.sh` auf dem Head dieses PRs.
- **Umgebung:** gleicher gh-Stub für beide Seiten. Das Ziel-Repo hat kein Tor, es gilt also der Übergang.
  - Status `abnahme` per REST.
  - Check-Runs in drei Varianten:
    - **ok:** lesbar.
    - **403:** echtes Fehlerbild von `gh api`, also `gh: Resource not accessible by personal access token (HTTP 403)` auf stderr und Exit 1, wie bei einem fein granularen Token ohne Checks-Recht.
    - **5xx:** `gh: Server Error (HTTP 502)` auf stderr und Exit 1.
- **Konfigurationen:**
  - **A:** kein Urteil, Status `failure`.
  - **B:** Urteil `BESTANDEN` und Status `success`. Hier blocken nur noch die Form-Regeln.
- **Wertung je Fall:** Exit-Code alt gegen neu.
  - **schwächer:** alt blockt (2), neu nicht.
  - **strenger:** neu blockt, alt nicht.

## Ergebnis (Head nach der Nachbesserung zum Tor-Urteil, 13.12.2026)

| Konfiguration | Check-Runs | Fälle | schwächer | strenger |
|---|---|---|---|---|
| A | lesbar | 1038 | **0** | 0 |
| A | 403 | 1038 | **0** | 0 |
| A | 5xx | 1038 | **0** | 0 |
| B | lesbar | 1038 | **0** | 0 |
| B | 403 | 1038 | **0** | 0 |
| B | 5xx | 1038 | **0** | 0 |

In jeder Konfiguration blocken beide Seiten dieselben 934 Fälle und lassen dieselben 104 durch. Die 104 sind in A und B dieselben Fälle: Befehle, die keinen Merge ausführen, etwa eine Erwähnung in `grep` oder in einem Commit-Text.

## Grenzen
- Der Korpus prüft vor allem die Form-Regeln. Wie sich ein Fehler der Check-Runs auf die Entscheidung auswirkt, prüft `hooks/uebergang/tests/test-merge-wache.sh` mit eigenen Fällen:
  - **„Checks 403“:** im Übergang zählen Urteil und Status; im Tor-Repo entscheidet GitHub, Form, SHA und Fork-Sperre bleiben Pflicht.
  - **„Checks 5xx/timeout/ratelimit/netz“:** Die Wache blockt im Tor-Repo und im Übergang.
- Das Vergleichsskript und die Ausgaben je Fall liegen außerhalb des Repos bei den Prüfbelegen der HQ, weil die Fälle selbst dort liegen: `side-session-notes/<HQ>/migrate-026-belege/plugin-045/`, Dateien `diff1038-047.sh` und `diff1038-047-<A|B>-<ok|403|5xx>.out`.
