---
name: abnahme
description: Merge-Tor – Abnahme eines Pull Requests vor dem Merge. Nutze IMMER, bevor ein PR gemergt wird, und bei „ist das fertig?“, „kann das rein?“, „abnehmen“, „prüf den PR“. Liest das Urteil des GitHub-Checks abnahme; nur in Repos ohne diesen Workflow prüft er lokal mit frischen Subagenten.
argument-hint: "<pr-nummer>"
---

# /abnahme <pr>

Die Abnahme macht GitHub: Der Workflow `abnahme.yml` (aus `main`, nicht fälschbar) prüft jeden neuen Commit eines PRs – Stufe 1 deterministisch (CI grün, Gitleaks über alle Commits, Belege im PR-Text), Stufe 2 Claude mit frischem Kontext gegen die Akzeptanzkriterien, bei Code zusätzlich Security. Sein grüner Check `abnahme` ist das Ja zum Merge. Wer gebaut hat, prüft nie selbst und mergt nicht, wenn eine Mutter-Session da ist.

## Ablauf
1. `gh pr checks <pr> --required` (außerhalb des Repos mit `-R <owner/repo>`). Laufen noch Checks: einmal `gh pr checks <pr> --required --watch -i 60` im Hintergrund. **Läufe nur mit `-i 60` beobachten, nie im Sekundentakt** (alle Sessions teilen 5000 GitHub-Abfragen pro Stunde; die Wache blockt `gh run watch` ohne `-i` und Schleifen mit `sleep` unter 60). **Session-Token (fein granular) hat kein Recht „Checks“:** `gh pr checks` und `gh pr view --json statusCheckRollup` liefern dann 403. Stattdessen Läufe über Actions lesen (`gh run list --branch <branch> --json name,status,conclusion,databaseId`, warten mit `gh run watch <run-id> -i 60 --exit-status`). **Im Tor-Repo zählt nur der Actions-Job `abnahme`** des Workflows `abnahme.yml`. Den Status `abnahme` per `gh api repos/<owner>/<repo>/commits/<sha>/status` nur im Übergang ohne Tor lesen: Diesen Status kann eine Session mit ihrem eigenen Token setzen, im Tor-Repo beweist er nichts.
2. **`abnahme` grün:** Merge erlaubt, **jeder** Befehl mit `--match-head-commit <sha>` (dem geprüften Head) – Einzel-PR `gh pr merge <pr> --squash --delete-branch --match-head-commit <sha>`, Sammel-PR (zusammengehörige Tickets, Branch `sammel/<thema>`, gegen `main`) **immer** `gh pr merge <pr> --merge --match-head-commit <sha>` (nie Squash: ein Commit je Ticket bleibt einzeln rücknehmbar). Ticket-PRs in `sammel/<thema>` durchlaufen kein Tor, nur `vor-tor.sh` und CI (Check `hook-tests`); sie werden mit `gh pr merge <pr> --squash --match-head-commit <sha>` übernommen. PRs aus Forks nie mergen. Danach dem Menschen gebündelt melden, was vor dem Scharfschalten sein Ja braucht (Abschnitt „Scharfschalten braucht ein Ja“ der Zusammenfassung). **Was das Tor durchlässt, wird sofort gemergt;** nie Merges zusätzlich für ein Ja des Menschen sammeln (Justin, 19.12.). Das Ja gilt dem Einschalten danach, nicht dem Merge.
3. **`abnahme` rot:** Zusammenfassung lesen (`gh run view <run-id>` des Jobs „pruefung“; Abschnitte Kriterien, Befunde, Nicht geprüft). Befunde an den Bauer (`send_message`) bzw. selbst beheben, pushen; der neue Commit wird neu geprüft. Kein zweiter Weg am Tor vorbei.
4. **`freigabe` wartet:** Nur im Work-Plugin-Repo – dort braucht jede Änderung den Klick, <Mensch> oder <Partner>, einer reicht (Actions → Run → „Review deployments“). In allen anderen Repos mit Tor gibt es keinen Klick (Justin, 19.12.); `freigabe_noetig` ist dort nur ein Hinweis aufs Scharfschalten, das Ja dazu holt die HQ im Chat. Im Übergangsweg ohne Tor gilt Schritt 5.4.
5. **Repo ohne Tor** (auf GitHub kein `abnahme.yml` im Default-Branch oder kein Ruleset-Check `abnahme` von GitHub Actions, z. B. apps – nur in diesem Fall): Übergangsweg wie v2.10.4, **fälschbar wie vor v3**, denn eine Session setzt den Status. Die lokale Merge-Wache (`hooks/uebergang/`) verlangt Urteilsdatei **und** Status.
   1. Selbst deterministisch prüfen: Tests des Repos und `gitleaks git --log-opts=<basis>..<sha>`, beide Ausgaben festhalten.
   2. `work-convention:abnahme` und, bei Code/Außenwirkung, `work-convention:security-reviewer` als Subagenten mit frischem Kontext (nur lesend), mit PR, SHA, Kriterien, Diff (`gh pr diff`), Belegen und den Test- und gitleaks-Ausgaben. Im Brief die Ausgaben mitgeben, nie „führe selbst aus“ schreiben (die Agents haben kein Bash). Der Agent `abnahme` liefert einen JSON-Block.
   3. Urteil speichern (gilt nur für genau diesen Commit):
      ```bash
      SLUG=$(printf '%s' "$REPO" | tr '[:upper:]' '[:lower:]' | sed 's#/#__#')
      Z="$HOME/.claude/work-convention/abnahme/$SLUG"; mkdir -p "$Z"
      # JSON des Agenten (Datei $J) mit dem Feld, das die Wache liest:
      jq '. + {ergebnis: (if .pass == true then "BESTANDEN" else "NICHT_BESTANDEN" end)}' "$J" > "$Z/$SHA.json"
      # Läuft die Session im Ziel-Repo, zusätzlich:
      D="$(git rev-parse --path-format=absolute --git-common-dir)/abnahme"; mkdir -p "$D"; cp "$Z/$SHA.json" "$D/"
      ```
   4. Verlangt das Urteil `freigabe_noetig: true` (unbehebbarer roter Befund oder „Merge = Scharfschalten“): erst das Ja des Menschen für genau diesen PR, dann `echo "<operator> $(date -u +%FT%TZ)" > "$Z/$SHA.freigabe"`.
   5. Status: `gh api repos/<owner>/<repo>/statuses/$SHA -f state=<success|failure> -f context=abnahme -f description="lokal, ohne Tor"` – `success` nur bei BESTANDEN, grüner Security und (kein `freigabe_noetig` oder Freigabe liegt vor). Im Bericht an den Menschen „lokal abgenommen, ohne Tor“ nennen und das Tor für das Repo vorschlagen (docs/MERGE_TOR.md, „Übergang“).

## Harte Regeln
- Nie `--admin`, nie `--no-verify`, nie Merge per API. Einen Status von Hand nur im Übergangsweg (Schritt 5), nie in einem Repo mit Tor.
- Ein roter Security-Befund heißt beheben und neu prüfen lassen, kein Ja des Menschen; zu ihm nur, was sich vor dem Merge nicht beheben lässt.
- Projekt-Arbeit wird nicht an eine andere HQ weitergereicht. **Plugin-Arbeit** (Work-Plugin) geht als Meldung an die HQ Work-Plugin, die baut, abnimmt und mergt; gibt es keine, Rückfall wie `/gelernt` 5a.
