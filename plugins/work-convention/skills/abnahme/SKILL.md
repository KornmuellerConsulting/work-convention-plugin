---
name: abnahme
description: Merge-Tor – unabhängige Abnahme eines Pull Requests vor dem Merge. Nutze IMMER, bevor ein PR gemergt wird, und bei „ist das fertig?“, „kann das rein?“, „abnehmen“, „prüf den PR“. Ohne BESTANDEN für genau den aktuellen Commit blockiert die Wache `gh pr merge`.
argument-hint: "<pr-nummer>"
---

# /abnahme <pr>

**Die bestandene Abnahme, plus bestandene Security, wo sie nötig ist, ist das Ja zum Merge** (Regel vom 11.12.2026, PLUGIN-032). Das gilt auch für Hooks, Skills, Agents und Skripte des Work-Plugins und für Prod-Code; gemergter Code lässt sich zurücknehmen. Ein Ja des Menschen braucht es nur noch **vor dem Scharfschalten** von etwas, das unumkehrbar nach außen wirkt: der erste echte Versand oder Post bzw. das Hochsetzen von Limits, echte Zahlungen oder Trades, eine Prod-Migration, die Daten unwiderruflich löscht oder umschreibt. Das meldet die Abnahme als `scharfschalten_ja`, ohne den Merge zu blocken. **Ein roter Security-Befund vor dem Merge braucht kein Ja** (Regel vom 11.12.2026): Nein, Befunde an den Bauer, nach dem Fix laufen Security und Abnahme für den neuen Commit erneut; ist die Wiederprüfung grün, ist die bestandene Abnahme das OK. Zum Menschen geht nur, was sich vor dem Merge nicht beheben lässt: eine Abwägung (Risiko bewusst tragen), etwas schon Gemergtes oder Live-Gegangenes, ein geleaktes Geheimnis.

**Wer baut, prüft nie sich selbst** (Regel vom 11.12.2026). Der Bauer (Unter-Session oder Agent) meldet PR und SHA an seine HQ (= Mutter-Session). Die HQ startet `work-convention:abnahme` und `work-convention:security-reviewer`, jeden in einem eigenen Scratch-Ordner, und sagt Ja oder Nein. Bei Nein gehen die Befunde zurück an den Bauer. Bei Ja speichert sie Urteil und Status und mergt. Braucht es ein Ja (vor dem Merge: unbehebbarer Security-Befund oder „Merge = Scharfschalten“; danach: `scharfschalten_ja`), fragt sie den Menschen selbst. Projekt-Arbeit wird nicht an eine andere HQ weitergereicht. **Plugin-Arbeit** (Work-Plugin) geht als Meldung an die HQ Work-Plugin, die baut, abnimmt und mergt; gibt es keine, Rückfall wie `/gelernt` 5a. Wer Unter-Sessions startet oder Agenten bauen lässt, ist ihre HQ.

**Zwei Wege, je nachdem, ob die Session eine HQ hat** (Regel vom 11.12.2026, PLUGIN-031). Wer gebaut hat, nimmt sich nie im eigenen Kontext ab.
- **Mit HQ** (Unter-Session: ihr Brief nennt die Sprachrohr-Regel mit einer HQ-ID): wie oben. PR und SHA an die HQ, die HQ prüft und mergt.
- **Ohne HQ** (Einzelsession: kein solcher Brief, z. B. <Partner> oder <Mensch> ohne HQ): Die Session, die gebaut hat, startet `work-convention:abnahme` und `work-convention:security-reviewer` selbst als Subagenten, jeden mit eigenem Scratch-Ordner und frischem Kontext. Sie gibt ihnen nur PR, SHA, Kriterien und Diff (dazu vorhandene Belege), nicht ihre eigene Einschätzung. Bei Nein behebt sie die Befunde und startet für den neuen SHA neue Subagenten. Bei Ja speichert sie Urteil und Status und mergt selbst. Freigabe-Fragen stellt sie dem Menschen selbst.
Erkannt wird das am Brief, es gibt keine Einstellung dafür. **Im Zweifel gilt: mit HQ, zuerst an die startende Session melden.** (Brief nicht mehr sichtbar, etwa nach einer Compaction, aber die Session wurde gestartet; PLUGIN-034.) Die Merge-Wache prüft nur Urteil und Status, nicht, wer sie geschrieben hat.

## Ablauf
1. **PR lesen:** `gh pr view <pr> --json number,url,title,body,headRefOid,baseRefName,files`. Merke `SHA=headRefOid`. Repo: `gh repo view --json nameWithOwner -q .nameWithOwner` → `REPO`. **Läuft die Session nicht im Ziel-Repo:** bei allen `gh`-Befehlen `-R <owner/repo>` angeben (auch beim Merge).
2. **Ticket und Akzeptanzkriterien holen:** Ticket-ID aus PR-Titel/Branch (`<PREFIX>-<nr>`); beim **Sammel-PR** alle Tickets aus Titel und Commits, die Kriterien-Tabelle je Ticket, Scope-Drift ist nur, was zu keinem Ticket im Bündel gehört. Ticket lesen (ClickUp-MCP bzw. `gh issue view`). Abschnitt „Akzeptanzkriterien“ / „Fertig heißt“. **Fehlen sie:** aus Auftrag und Ticket selbst formulieren, ins Ticket eintragen, im Bericht als „nachgetragen“ zeigen und weiter abnehmen.
3. **CI:** `gh pr checks <pr>`. Laufen noch Checks: auf das Ereignis warten (`gh event listen --resource <pr-url> --event com.github.pull_request.check_suite.status.changed.v1 --timeout 30m`, im Hintergrund), nicht in einer Schleife abfragen. Rot → NICHT BESTANDEN.
4. **Beleg:** Fehlt ein Ende-zu-Ende-Beleg bzw. Trockenlauf für diesen Commit → zuerst Agent `tester` beauftragen.
5. **Abnahme und Security parallel** (die HQ; nie der Bauer im eigenen Kontext, ohne HQ startet er sie als Subagenten mit frischem Kontext): Agent `abnahme` (PR, SHA, Kriterien, Diff `gh pr diff <pr>`, Belege, keine eigene Einschätzung; liefert einen JSON-Block) und Agent `security-reviewer` (PR, SHA, Diff) im Hintergrund starten, jeden mit eigenem Scratch-Ordner (`mktemp -d`) als einzigem Arbeitsort. Ein roter Security-Befund heißt Nein (Schritt 6), kein Ja des Menschen einholen; `freigabe_noetig: true` nur, wenn er sich vor dem Merge nicht beheben lässt. Beim **Sammel-PR** ist ein Geheimnis-Scan über **alle** Commits Pflicht (`gitleaks git --log-opts=origin/main..HEAD`; ohne gitleaks `git log -p origin/main..HEAD` nach Token-Mustern durchsuchen), denn ohne Squash landen auch die Zwischen-Commits im öffentlichen main. Ein Fund heißt NICHT BESTANDEN, auch wenn der Endstand sauber ist.
6. **Nein:** Befunde an den Bauer zurück (`send_message` bzw. an den Agenten). Er bessert nach, pusht und meldet neu; ohne HQ behebt die Session selbst und startet neue Subagenten. Dann für den neuen Commit ab 1, bei einem Security-Befund mit neuem `security-reviewer`.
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
   `success` nur bei BESTANDEN **und** (kein `freigabe_noetig` oder Freigabe liegt vor). `scharfschalten_ja` ändert daran nichts. Die Wache verlangt diesen Status zusätzlich zur Urteilsdatei.
9. **Freigabe:** `freigabe_noetig: true` gibt es in zwei Fällen: ein roter Security-Befund, der sich vor dem Merge nicht beheben lässt, oder „Merge = Scharfschalten“ (siehe unten). Dann fragt die HQ den Menschen selbst: Befunde zeigen und ausdrücklich fragen. Nur nach seinem Ja für **genau diesen PR**: `echo "<operator> $(date -u +%FT%TZ)" > "$Z/$SHA.freigabe"` (und ggf. nach `$D/`), dann Status `success`.
   **Scharfschalten:** Steht etwas in `scharfschalten_ja`, wird trotzdem gemergt. **Ausnahme – Merge = Scharfschalten:** Löst schon der Merge in diesem Repo etwas Unumkehrbares aus (Auto-Deploy, Migration in CI, ein Bot oder Cron zieht den Ziel-Branch), setzt die Abnahme `freigabe_noetig: true` mit dem Grund „Merge = Scharfschalten“, und vor dem Merge braucht es das Ja des Menschen (Schritt 9). Das prüft der Agent `abnahme` aktiv (Workflows, Deploy-Konfiguration). Danach meldet die HQ (ohne HQ die Session) dem Menschen gebündelt, was vor dem Scharfschalten sein Ja braucht. Scharf geschaltet wird erst nach seinem Ja, dann klein starten.
10. **Bericht** (kurz): Ergebnis, Kriterien-Tabelle (erfüllt/nicht), Befunde, was nicht geprüft wurde. Bei BESTANDEN mergt die HQ (ohne HQ die Session selbst): Einzel-PR mit `gh pr merge <pr> --squash --delete-branch --match-head-commit <sha>`, Sammel-PR mit `gh pr merge <pr> --merge --delete-branch --match-head-commit <sha>` (kein Squash, jede Änderung bleibt einzeln rücknehmbar) (außerhalb des Repos mit `-R <owner/repo>`, sofern das Repo nichts anderes vorgibt; direkt aufrufen und alle Werte ausschreiben – keine Variablen, kein `eval`/`bash -c`, sonst blockt die Wache), Worktree/Branch aufräumen. Bei NICHT BESTANDEN: Status `failure`, Befunde an den Bauer (Schritt 6).

## Harte Regeln
- Nie die Abnahme selbst „großzügig“ auslegen; nie BESTANDEN ohne selbst ausgeführte Tests.
- Nie `--admin`, nie `--no-verify`, nie Regeln umgehen. Kein Merge ohne gespeichertes Urteil.
