---
name: abnahme
description: Merge-Tor – Abnahme eines Pull Requests vor dem Merge. Nutze IMMER, bevor ein PR gemergt wird, und bei „ist das fertig?“, „kann das rein?“, „abnehmen“, „prüf den PR“. Liest das Urteil des GitHub-Checks abnahme; nur in Repos ohne diesen Workflow prüft er lokal mit frischen Subagenten.
argument-hint: "<pr-nummer>"
---

# /abnahme <pr>

Die Abnahme macht GitHub: Der Workflow `abnahme.yml` (aus `main`, nicht fälschbar) prüft jeden neuen Commit eines PRs – Stufe 1 deterministisch (CI grün, Gitleaks über alle Commits, Belege im PR-Text), Stufe 2 Claude mit frischem Kontext gegen die Akzeptanzkriterien, bei Code zusätzlich Security. Sein grüner Check `abnahme` ist das Ja zum Merge. Wer gebaut hat, prüft nie selbst und mergt nicht, wenn eine Mutter-Session da ist.

## Ablauf
1. `gh pr checks <pr> --required` (außerhalb des Repos mit `-R <owner/repo>`). Laufen noch Checks: einmal `gh pr checks <pr> --required --watch` im Hintergrund.
2. **`abnahme` grün:** Merge erlaubt – `gh pr merge <pr> --squash --delete-branch --match-head-commit <sha>` (Sammel-PR `--merge`). Danach dem Menschen gebündelt melden, was vor dem Scharfschalten sein Ja braucht (Abschnitt „Scharfschalten braucht ein Ja“ der Zusammenfassung).
3. **`abnahme` rot:** Zusammenfassung lesen (`gh run view <run-id>` des Jobs „pruefung“; Abschnitte Kriterien, Befunde, Nicht geprüft). Befunde an den Bauer (`send_message`) bzw. selbst beheben, pushen; der neue Commit wird neu geprüft. Kein zweiter Weg am Tor vorbei.
4. **`freigabe` wartet:** Nur der Mensch gibt frei (Actions → Run → „Review deployments“). Mit Grund melden: „Merge = Scharfschalten“, Änderung am Tor (`.github/`, Prüf-Agents) oder unbehebbarer Security-Befund.
5. **Kein Check `abnahme` im Repo** (anderes Repo ohne Workflow): lokal abnehmen. `work-convention:abnahme` und, bei Code/Außenwirkung, `work-convention:security-reviewer` als Subagenten starten, jeden mit frischem Kontext und nur PR, SHA, Kriterien, Diff (`gh pr diff`) und Belegen. Bei BESTANDEN: `gh api repos/<owner>/<repo>/statuses/<sha> -f state=success -f context=abnahme -f description="<1 Zeile>"`, sonst `failure` und Befunde zurück. Den Workflow für dieses Repo vorschlagen (docs/MERGE_TOR.md, „Für andere Repos“).

## Harte Regeln
- Nie `--admin`, nie `--no-verify`, nie einen Status von Hand setzen, wenn das Repo den Workflow hat.
- Ein roter Security-Befund heißt beheben und neu prüfen lassen, kein Ja des Menschen; zu ihm nur, was sich vor dem Merge nicht beheben lässt.
