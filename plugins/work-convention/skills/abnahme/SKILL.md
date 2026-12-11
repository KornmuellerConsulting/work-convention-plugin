---
name: abnahme
description: Merge-Tor – Abnahme eines Pull Requests vor dem Merge. Nutze IMMER, bevor ein PR gemergt wird, und bei „ist das fertig?“, „kann das rein?“, „abnehmen“, „prüf den PR“. Liest das Urteil des GitHub-Checks abnahme; nur in Repos ohne diesen Workflow prüft er lokal mit frischen Subagenten.
argument-hint: "<pr-nummer>"
---

# /abnahme <pr>

Die Abnahme macht GitHub: Der Workflow `abnahme.yml` (aus `main`, nicht fälschbar) prüft jeden neuen Commit eines PRs – Stufe 1 deterministisch (CI grün, Gitleaks über alle Commits, Belege im PR-Text), Stufe 2 Claude mit frischem Kontext gegen die Akzeptanzkriterien, bei Code zusätzlich Security. Sein grüner Check `abnahme` ist das Ja zum Merge. Wer gebaut hat, prüft nie selbst und mergt nicht, wenn eine Mutter-Session da ist.

## Ablauf
1. `gh pr checks <pr> --required` (außerhalb des Repos mit `-R <owner/repo>`). Laufen noch Checks: einmal `gh pr checks <pr> --required --watch` im Hintergrund.
2. **`abnahme` grün:** Merge erlaubt – Einzel-PR `gh pr merge <pr> --squash --delete-branch --match-head-commit <sha>`, Sammel-PR **immer** `--merge` (nie Squash: ein Commit je Ticket bleibt einzeln rücknehmbar). PRs aus Forks nie mergen. Danach dem Menschen gebündelt melden, was vor dem Scharfschalten sein Ja braucht (Abschnitt „Scharfschalten braucht ein Ja“ der Zusammenfassung).
3. **`abnahme` rot:** Zusammenfassung lesen (`gh run view <run-id>` des Jobs „pruefung“; Abschnitte Kriterien, Befunde, Nicht geprüft). Befunde an den Bauer (`send_message`) bzw. selbst beheben, pushen; der neue Commit wird neu geprüft. Kein zweiter Weg am Tor vorbei.
4. **`freigabe` wartet:** Nur der Mensch gibt frei (Actions → Run → „Review deployments“). Mit Grund melden: „Merge = Scharfschalten“, Änderung am Tor (`.github/`, Prüf-Agents) oder unbehebbarer Security-Befund.
5. **Repo ohne Tor-Workflow** (kein `.github/workflows/abnahme.yml`, z. B. apps – nur in diesem Fall): Übergangsweg, **fälschbar wie vor v3**, denn eine Session setzt den Status. Erst selbst deterministisch prüfen: Tests des Repos laufen lassen und `gitleaks git --log-opts=<basis>..<sha>`, beide Ausgaben festhalten. Dann `work-convention:abnahme` und, bei Code/Außenwirkung, `work-convention:security-reviewer` als Subagenten mit frischem Kontext (nur lesend), mit PR, SHA, Kriterien, Diff (`gh pr diff`), Belegen und den Test- und gitleaks-Ausgaben. Bei BESTANDEN und grüner Security: `gh api repos/<owner>/<repo>/statuses/<sha> -f state=success -f context=abnahme -f description="lokal, ohne Tor-Workflow"`, sonst `failure` und Befunde zurück. Im Bericht an den Menschen „lokal abgenommen, ohne Tor-Workflow“ nennen und den Workflow für das Repo vorschlagen (docs/MERGE_TOR.md, „Für andere Repos“).

## Harte Regeln
- Nie `--admin`, nie `--no-verify`, nie Merge per API. Einen Status von Hand nur im Übergangsweg (Schritt 5), nie in einem Repo mit Tor-Workflow.
- Ein roter Security-Befund heißt beheben und neu prüfen lassen, kein Ja des Menschen; zu ihm nur, was sich vor dem Merge nicht beheben lässt.
