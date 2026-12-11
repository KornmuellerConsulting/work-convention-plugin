---
name: fertig
description: "PR-Ablauf bis zum Merge: Tests, Ende-zu-Ende bzw. Trockenlauf, Beleg sammeln, PR mit „Getestet“/„Nicht getestet“ und Ticket, CI prüfen, dann Merge-Tor /abnahme (bestandene Abnahme = Ja zum Merge; Ja des Menschen nur vor dem Scharfschalten), dann aufräumen. Nutzen bei „fertig“, „mach den PR“, „PR aufmachen“, „ab in den PR“, „mergen“, „kann das rein?“."
argument-hint: "[pr-nummer]"
---

# Fertig: testen → PR → CI → Abnahme → Merge → aufräumen

## Harte Regeln
- Nie `--no-verify`. Kein Umgehen von Hooks. Blockt ein Hook, wird die Ursache behoben.
- Kein Merge ohne **bestandene Abnahme** (`/abnahme`) für genau den aktuellen Commit – die Wache blockt `gh pr merge` sonst. Die Abnahme prüft Akzeptanzkriterien, Tests, Beleg und Sicherheit; ihr BESTANDEN ist das OK.
- Die bestandene Abnahme (plus Security, wo nötig) ist das Ja zum Merge, auch für Plugin- und Prod-Code. Ein Ja des Menschen braucht es nur **vor dem Scharfschalten** (der erste echte Versand oder Post bzw. das Hochsetzen von Limits, echte Zahlungen oder Trades, eine Prod-Migration, die Daten unwiderruflich löscht oder umschreibt); das blockt den Merge nicht. Ausnahme: Schaltet schon der Merge scharf (Auto-Deploy, Migration in CI, Bot oder Cron zieht den Ziel-Branch), setzt die Abnahme `freigabe_noetig: true` („Merge = Scharfschalten“), und das Ja kommt vor dem Merge. Ein roter Security-Befund vor dem Merge braucht kein Ja: beheben, pushen, neue Abnahme mit Security. Zum Menschen nur, was sich vor dem Merge nicht beheben lässt (Abwägung, schon live, geleaktes Geheimnis).
- **Wer baut, prüft nie sich selbst:** PR und SHA an die HQ (= Mutter-Session) melden. Die HQ prüft mit `/abnahme`, mergt und fragt bei Freigabe-Fragen den Menschen selbst; bei Nein kommen die Befunde zurück zum Bauer. Pflichtsatz in jedem Brief an eine Unter-Session: „Du mergst nie selbst – deine Mutter nimmt ab.“ **Ohne HQ** (Einzelsession, kein Brief mit HQ-ID): `/abnahme <nr>` selbst ausführen. Er startet Abnahme und Security als Subagenten mit frischem Kontext; nie im eigenen Kontext abnehmen. **Im Zweifel gilt: mit HQ, zuerst an die startende Session melden.**
- **Gebündelt durchs Merge-Tor** (11.12.2026): ein Commit je Ticket. Ein Bündel schließt, sobald 5 Änderungen erreicht sind, eine davon dringend ist oder gerade nichts Weiteres in Arbeit ist, das noch dazukommen soll (Arbeitsblock oder Session fertig). **Nie auf künftige Arbeit warten:** Dann geht es raus, auch mit 1 oder 2 Änderungen. Ein einzelner Commit ist ein normaler PR, Squash erlaubt. Mehrere fertige, lokal grüne Änderungen gehen als **ein Sammel-PR** durch eine Abnahme, einen Merge ohne Squash und einen Versionssprung. Einzeln laufen nur Reparaturen von Kaputtem und Änderungen mit Außenwirkung. Im PR-Text je Ticket „Getestet“ und „Nicht getestet“.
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
6. **PR:** `gh pr create --title "<type>(<PREFIX>-<nr>): <was>" --body-file <datei>` (oder `--body-file - <<'EOF'`) mit diesem Body. Erwähnt ein Commit- oder PR-Text den PR-Merge-Befehl, nur so übergeben: `git commit -F - <<'EOF'` bzw. `gh pr create|edit|comment --body-file - <<'EOF'` (bzw. aus einer Datei). `"$(cat <<'EOF' … )"` mit Erwähnung blockt die Merge-Wache:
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
8. **Abnahme:** Als Bauer PR, SHA, CI-Status und „Getestet / Nicht getestet“ per `send_message` an die HQ (= Mutter-Session) – fertig; bei Nein nachbessern, pushen, neu melden. Nur als HQ (für den PR einer Unter-Session oder eines Agenten): `/abnahme <nr>`. Ohne HQ: `/abnahme <nr>` für den eigenen PR, die Prüfung machen die Subagenten.
9. **Merge** (nur die HQ, ohne HQ die Session selbst; nur nach BESTANDEN, bei unbehebbarem rotem Security-Befund oder „Merge = Scharfschalten“ zusätzlich nach Freigabe): Einzel-PR `gh pr merge <nr> --squash --delete-branch --match-head-commit <sha>`, Sammel-PR `gh pr merge <nr> --merge --delete-branch --match-head-commit <sha>` (kein Squash; PR-Nummer und Commit ausgeschrieben, sonst blockt die Wache). Hat das Repo eine andere Merge-Art, diese nehmen. Bei NICHT BESTANDEN: Befunde beheben, pushen, neue Abnahme.
10. **Aufräumen:**
    - Wenn die Session in einem eigenen Arbeits-Worktree läuft (nicht `hq-*`): `ExitWorktree` mit Entfernen. Sonst `git worktree remove <pfad>`.
    - Den lokalen Branch löschen.
    - Lief die Arbeit im Haupt-Checkout: `git switch main && git pull --ff-only`
    - HQ.md bzw. die HQ (= Mutter-Session) auf den neuen Stand bringen.
11. **Scharfschalten?** Wirkt es unumkehrbar nach außen, erst nach dem Ja des Menschen scharf schalten, dann klein starten und das erste echte Ergebnis gemeinsam prüfen.
