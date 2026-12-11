---
name: abnahme
description: Merge-Tor – unabhängige Abnahme eines Pull Requests vor dem Merge. Nutze IMMER, bevor ein PR gemergt wird, und bei „ist das fertig?“, „kann das rein?“, „abnehmen“, „prüf den PR“. Ohne BESTANDEN für genau den aktuellen Commit blockiert die Wache `gh pr merge`.
argument-hint: "<pr-nummer>"
---

# /abnahme <pr>

Die bestandene Abnahme ist das OK für den Merge. Ausnahme: Außenwirkung (Bewerbungen, Mails, Posts, Zahlungen, Produktions-Deploy/-Migration), roter Security-Befund und Änderungen an Hooks, Skills, Agents oder Skripten des Work-Plugins (wirken sofort in allen Sessions) brauchen zusätzlich die ausdrückliche Freigabe des Menschen.

Die **bauende Session** startet Abnahme (`work-convention:abnahme`) und Security-Review (`work-convention:security-reviewer`) selbst, im Hintergrund, jeden Agenten in einem eigenen Scratch-Ordner. Sie bessert Befunde nach und speichert Urteil und Status. Freigabe und Merge bleiben im eigenen Projekt: in der bauenden Session, wenn sie direkt für den Menschen arbeitet, sonst bei der HQ dieses Projekts, nie in einer fremden HQ.

## Ablauf
1. **PR lesen:** `gh pr view <pr> --json number,url,title,body,headRefOid,baseRefName,files`. Merke `SHA=headRefOid`. Repo: `gh repo view --json nameWithOwner -q .nameWithOwner` → `REPO`. **Läuft die Session nicht im Ziel-Repo:** bei allen `gh`-Befehlen `-R <owner/repo>` angeben (auch beim Merge).
2. **Ticket und Akzeptanzkriterien holen:** Ticket-ID aus PR-Titel/Branch (`<PREFIX>-<nr>`), Ticket lesen (ClickUp-MCP bzw. `gh issue view`). Abschnitt „Akzeptanzkriterien“ / „Fertig heißt“. **Fehlen sie:** aus Auftrag und Ticket selbst formulieren, ins Ticket eintragen, im Bericht als „nachgetragen“ zeigen und weiter abnehmen.
3. **CI:** `gh pr checks <pr>`. Laufen noch Checks: auf das Ereignis warten (`gh event listen --resource <pr-url> --event com.github.pull_request.check_suite.status.changed.v1 --timeout 30m`, im Hintergrund), nicht in einer Schleife abfragen. Rot → NICHT BESTANDEN.
4. **Beleg:** Fehlt ein Ende-zu-Ende-Beleg bzw. Trockenlauf für diesen Commit → zuerst Agent `tester` beauftragen.
5. **Abnahme und Security parallel:** Agent `abnahme` (PR, SHA, Kriterien, Diff `gh pr diff <pr>`, Belege; liefert einen JSON-Block) und Agent `security-reviewer` (PR, SHA, Diff) im Hintergrund starten, jeden mit eigenem Scratch-Ordner (`mktemp -d`) als einzigem Arbeitsort. Ein roter Security-Befund heißt `freigabe_noetig: true`.
6. **Befunde:** Selbst nachbessern, pushen, für den neuen Commit 5 wiederholen.
7. **Urteil speichern** (gilt nur für genau diesen Commit; neuer Push = neue Abnahme):
   ```bash
   SLUG=$(printf '%s' "$REPO" | tr '[:upper:]' '[:lower:]' | sed 's#/#__#')
   Z="$HOME/.claude/work-convention/abnahme/$SLUG"; mkdir -p "$Z"
   # JSON des Agenten nach "$Z/$SHA.json" schreiben (zentral – findet die Wache aus jedem Ordner)
   # Läuft die Session im Ziel-Repo, zusätzlich:
   D="$(git rev-parse --path-format=absolute --git-common-dir)/abnahme"; mkdir -p "$D"; cp "$Z/$SHA.json" "$D/"
   ```
8. **GitHub-Status setzen** (Pflicht-Prüfung „abnahme“ im Ruleset):
   ```bash
   gh api "repos/<owner>/<repo>/statuses/$SHA" -f state=<success|failure> -f context=abnahme -f description="<1 Zeile Ergebnis>"
   ```
   `success` nur bei BESTANDEN **und** (kein `freigabe_noetig` oder Freigabe liegt vor). Die Wache verlangt diesen Status zusätzlich zur Urteilsdatei.
9. **Freigabe bei Außenwirkung:** Ist `freigabe_noetig: true`, dem Menschen die Befunde zeigen und ausdrücklich fragen. Nur nach seinem Ja für **genau diesen PR**: `echo "<operator> $(date -u +%FT%TZ)" > "$Z/$SHA.freigabe"` (und ggf. nach `$D/`), dann Status `success`.
10. **Bericht** (kurz): Ergebnis, Kriterien-Tabelle (erfüllt/nicht), Befunde, was nicht geprüft wurde. Bei BESTANDEN: mergen, wenn diese Session direkt für den Menschen arbeitet (in einer Unter-Session stattdessen PR, SHA und Urteil an die HQ melden; die HQ gibt frei und mergt) (`gh pr merge <pr> --squash --delete-branch --match-head-commit <sha>`, außerhalb des Repos mit `-R <owner/repo>`, sofern das Repo nichts anderes vorgibt; direkt aufrufen und alle Werte ausschreiben – keine Variablen, kein `eval`/`bash -c`, sonst blockt die Wache), Worktree/Branch aufräumen. Bei NICHT BESTANDEN: Status `failure`, selbst nachbessern (Schritt 6).

## Harte Regeln
- Nie die Abnahme selbst „großzügig“ auslegen; nie BESTANDEN ohne selbst ausgeführte Tests.
- Nie `--admin`, nie `--no-verify`, nie Regeln umgehen. Kein Merge ohne gespeichertes Urteil.
