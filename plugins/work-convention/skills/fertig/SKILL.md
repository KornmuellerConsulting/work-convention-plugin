---
name: fertig
description: "PR-Ablauf bis zum Merge: Tests, Ende-zu-Ende bzw. Trockenlauf, Beleg sammeln, PR mit „Getestet“/„Nicht getestet“ und Ticket, CI prüfen, Merge erst nach grüner CI und Justins OK, dann aufräumen. Nutzen bei „fertig“, „mach den PR“, „PR aufmachen“, „ab in den PR“, „mergen“, „kann das rein?“."
argument-hint: "[pr-nummer]"
---

# Fertig: testen → PR → CI → OK → Merge → aufräumen

## Harte Regeln
- Nie `--no-verify`. Kein Umgehen von Hooks. Blockt ein Hook, wird die Ursache behoben.
- Kein Merge ohne alle drei Dinge:
  1. CI grün
  2. Test-Beleg gezeigt
  3. Justins ausdrückliches OK für **genau diese PR-Nummer**
- In einer Unter-Session fragt Claude Justin nicht selbst. Es schickt das Ergebnis per `send_message` an die Mutter-/HQ-Session. Gemergt wird erst, wenn die Mutter Justins OK für diese PR weitergibt.
- Ehrlich bleiben: Was nicht lief, steht unter „Nicht getestet“. Nichts schönreden.

## Ablauf
1. **Ticket:** Ticket-ID aus dem Branch holen (`<type>/<PREFIX>-<nr>-…`). Fehlt sie, erst `/ticket` aufrufen.
2. **Stand sichern:**
   - `git status` muss sauber sein.
   - Commits im Format `<type>(<PREFIX>-<nr>): …`
   - `git fetch origin && git rebase origin/main`
3. **Unit-Tests:** Testbefehl aus der Projekt-CLAUDE.md, `package.json`, `Makefile` oder `pyproject` nehmen. Ausführen, bis alles grün ist. Die letzten Zeilen der Ausgabe als Beleg merken.
4. **Ende-zu-Ende:** Die neue Funktion einmal mit echten Daten durchlaufen lassen.
   - Was nach außen wirkt (Mails, Bewerbungen, Posts, Zahlungen, Nachrichten): nur Trockenlauf, kein echter Versand.
   - Beleg sichern: Ausgabe, Screenshot oder Log-Auszug.
5. **Push:** `git push -u origin HEAD`. Der pre-push-Hook lässt die Tests laufen. Scheitert er: beheben, nicht umgehen.
6. **PR:** `gh pr create --title "<type>(<PREFIX>-<nr>): <was>" --body-file <datei>` mit diesem Body:
   ```markdown
   ## Ticket
   <PREFIX>-<nr> (<Link>)
   ## Was
   - <Änderung>
   ## Getestet
   - Unit-Tests: <Befehl> → <N grün> (Auszug)
   - Ende-zu-Ende: <was mit welchen Daten> → <Ergebnis, Beleg>
   ## Nicht getestet
   - <ehrlich; „nichts“ nur, wenn wirklich nichts fehlt>
   ## Rollout
   <wirkt nach außen? → startet klein, z. B. Tageslimit 1–2, gemeinsam prüfen>
   ```
7. **CI:** nicht in einer Schleife abfragen. Ereignis abwarten (im Hintergrund): `gh event listen --resource <pr-url> --event com.github.pull_request.check_suite.status.changed.v1 --timeout 30m`, danach einmal `gh pr checks <nr>`; laufen noch Checks, erneut lauschen. Ist sie rot: `gh run view <run-id> --log-failed`, beheben, pushen, wieder lauschen. Aktiv dranbleiben, nicht auf später schieben.
8. **Zeigen und fragen:** Justin (bzw. der Mutter) kurz melden:
   - PR-Link
   - CI-Status
   - Getestet / Nicht getestet mit Beleg

   Dann **eine** Frage: „PR #<nr> mergen?“
9. **Merge** (erst nach OK): `gh pr merge <nr> --squash --delete-branch`. Hat das Repo eine andere Merge-Art, diese nehmen.
10. **Aufräumen:**
    - Wenn die Session in einem eigenen Arbeits-Worktree läuft (nicht `hq-*`): `ExitWorktree` mit Entfernen. Sonst `git worktree remove <pfad>`.
    - Den lokalen Branch löschen.
    - Lief die Arbeit im Haupt-Checkout: `git switch main && git pull --ff-only`
    - HQ.md bzw. die Mutter-Session auf den neuen Stand bringen.
11. **Wirkt es nach außen?** Dann klein starten und das erste echte Ergebnis gemeinsam prüfen.
