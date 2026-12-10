---
name: abnahme
description: Merge-Tor – unabhängige Abnahme eines Pull Requests vor dem Merge. Nutze IMMER, bevor ein PR gemergt wird, und bei „ist das fertig?“, „kann das rein?“, „abnehmen“, „prüf den PR“. Ohne BESTANDEN für genau den aktuellen Commit blockiert die Wache `gh pr merge`.
argument-hint: "<pr-nummer>"
---

# /abnahme <pr>

Die bestandene Abnahme ist das OK für den Merge. Ausnahme: Außenwirkung (Bewerbungen, Mails, Posts, Zahlungen, Produktions-Deploy/-Migration), roter Security-Befund und Änderungen an Hooks, Skills, Agents oder Skripten des Work-Plugins (wirken sofort in allen Sessions) brauchen zusätzlich die ausdrückliche Freigabe des Menschen. In HQ-Projekten startet die **HQ** die Abnahme und mergt; Unter-Sessions bauen und öffnen nur den PR.

## Ablauf
1. **PR lesen:** `gh pr view <pr> --json number,url,title,body,headRefOid,baseRefName,files`. Merke `SHA=headRefOid`. Repo: `gh repo view --json nameWithOwner -q .nameWithOwner` → `REPO`. **Läuft die Session nicht im Ziel-Repo:** bei allen `gh`-Befehlen `-R <owner/repo>` angeben (auch beim Merge).
2. **Ticket und Akzeptanzkriterien holen:** Ticket-ID aus PR-Titel/Branch (`<PREFIX>-<nr>`), Ticket lesen (ClickUp-MCP bzw. `gh issue view`). Abschnitt „Akzeptanzkriterien“ / „Fertig heißt“. **Fehlen sie:** aus Auftrag und Ticket selbst formulieren, ins Ticket eintragen, im Bericht als „nachgetragen“ zeigen und weiter abnehmen.
3. **CI:** `gh pr checks <pr>`. Laufen noch Checks: auf das Ereignis warten (`gh event listen --resource <pr-url> --event com.github.pull_request.check_suite.status.changed.v1 --timeout 30m`, im Hintergrund), nicht in einer Schleife abfragen. Rot → NICHT BESTANDEN.
4. **Beleg:** Fehlt ein Ende-zu-Ende-Beleg bzw. Trockenlauf für diesen Commit → zuerst Agent `tester` beauftragen.
5. **Risiko:** Berührt der Diff Auth/Rechte, Geheimnisse, Migrationen, Server-/Edge-Funktionen, Zahlungen oder Produktion → zuerst Agent `security-reviewer`.
6. **Abnahme:** Agent `abnahme` mit PR, SHA, Kriterien, Diff (`gh pr diff <pr>`), Belegen beauftragen. Er liefert einen JSON-Block.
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
10. **Bericht** (kurz): Ergebnis, Kriterien-Tabelle (erfüllt/nicht), Befunde, was nicht geprüft wurde. Bei BESTANDEN: mergen (`gh pr merge <pr> --squash --delete-branch --match-head-commit <sha>`, außerhalb des Repos mit `-R <owner/repo>`, sofern das Repo nichts anderes vorgibt; direkt aufrufen und alle Werte ausschreiben – keine Variablen, kein `eval`/`bash -c`, sonst blockt die Wache), Worktree/Branch aufräumen. Bei NICHT BESTANDEN: Befundliste an die Session zurück, die gebaut hat (Sprachrohr-Regel), Status `failure`.

## Harte Regeln
- Nie die Abnahme selbst „großzügig“ auslegen; nie BESTANDEN ohne selbst ausgeführte Tests.
- Nie `--admin`, nie `--no-verify`, nie Regeln umgehen. Kein Merge ohne gespeichertes Urteil.
