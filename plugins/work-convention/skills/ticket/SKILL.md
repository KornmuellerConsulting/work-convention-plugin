---
name: ticket
description: "Neues Ticket mit richtigem Präfix anlegen, Nummer sicher reservieren (Branches, PR-Titel, Issues prüfen) und den Branch <type>/<PREFIX>-<nr>-<slug> pushen. Bei „neues Ticket“, „Ticket anlegen“, „Branch für …“ und wenn noch keine Ticket-ID da ist."
argument-hint: "[type] <titel>"
---

# Ticket anlegen und Nummer reservieren

Es gab schon doppelte Nummern. Darum: erst prüfen, dann sofort pushen.

## Ablauf
1. **Präfix bestimmen** (das erste, was zutrifft):
   - `APP_PROJECT_PREFIX` in `${CLAUDE_PROJECT_DIR}/.env`
   - die Projekt-CLAUDE.md
   - das häufigste Präfix in `git log --format=%s -100`

   Ist es danach unklar: einmal fragen.
2. **Type:** `feat`, `fix`, `chore`, `docs`, `refactor`, `test`, `perf` oder `style`. Aus `$ARGUMENTS` oder aus dem Inhalt ableiten.
3. **Höchste vergebene Nummer finden** (`P` = Präfix):
   ```bash
   git fetch --prune origin -q
   { git branch -r; git log --all --format=%s;
     gh pr list --state all --limit 1000 --json title,headRefName --jq '.[]|.title+" "+.headRefName';
     gh issue list --state all --limit 1000 --json title --jq '.[].title';
   } | grep -oE "\b$P-[0-9]+" | sed "s/$P-//" | sort -n | tail -1
   ```
   Nutzt das Projekt ClickUp (steht in der Projekt-CLAUDE.md oder im Memory): dort ebenfalls nach `P-` suchen.
   Neue Nummer = Maximum + 1.
4. **Branch sofort reservieren:**
   ```bash
   git switch -c <type>/<P>-<nr>-<slug> origin/main
   git push -u origin HEAD
   ```
   - `slug`: kurz, klein geschrieben, mit Bindestrichen, ohne Umlaute.
   - Scheitert der Push, weil es den Branch schon gibt: Nummer + 1 und Schritt 4 wiederholen.
5. **Akzeptanzkriterien (Pflicht, schreibt Claude selbst):** Aus dem Auftrag immer selbst 2–6 prüfbare Punkte formulieren – Verhalten, Daten, Grenzen und was ausdrücklich NICHT dazu gehört. Nicht vorher nachfragen. Ohne Kriterien kann `/abnahme` später nicht bestehen.
6. **Ticket anlegen** (Kriterien als eigener Abschnitt „Akzeptanzkriterien“ in die Beschreibung):
   - Wenn das Projekt ClickUp nutzt: ClickUp-Task über MCP in der Liste des Projekts anlegen, Titel `<P>-<nr>: <titel>`.
   - Sonst: `gh issue create --title "<P>-<nr>: <titel>" --body "<Ziel, Kontext, ## Akzeptanzkriterien>"`
7. **Melden:** Ticket-ID mit Link, Branch-Name und die **Akzeptanzkriterien als Liste** – mit dem Satz „Sag Bescheid, wenn etwas nicht passt.“ Weiterarbeiten, nicht auf Antwort warten. Kommt Widerspruch: Kriterien im Ticket anpassen und kurz bestätigen. In einer HQ: unter „Offene Punkte“ in HQ.md eintragen und die Bau-Session mit `start_session(model: "claude-sonnet-5-5")` starten (Brief mit Rolle-Datei, siehe /hq).

## Harte Regeln
- Vorher prüfen, ob das Ticket schon gemergt ist: `git log --grep "<P>-<nr>" origin/main`. Gibt es Treffer, kein neues Ticket und nicht noch einmal bauen.
- Keine Nummer ohne die Prüfung aus Schritt 3.
- Zwischen Prüfung und Push nichts anderes tun.
- Commits auf dem Branch: `<type>(<P>-<nr>): …`
