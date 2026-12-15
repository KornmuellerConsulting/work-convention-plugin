---
name: fertig
description: "PR-Ablauf bis zum Merge: Tests, Ende-zu-Ende bzw. Trockenlauf, Beleg, PR mit Akzeptanzkriterien und „Getestet“/„Nicht getestet“, Merge-Tor auf GitHub (Check abnahme), Merge, aufräumen. Nutzen bei „fertig“, „mach den PR“, „PR aufmachen“, „ab in den PR“, „mergen“, „kann das rein?“."
argument-hint: "[pr-nummer]"
---

# Fertig: testen → PR → Tor → Merge → aufräumen

## Harte Regeln
- Nie `--no-verify`, Hooks nie umgehen: Blockt einer, die Ursache beheben.
- Gemergt wird nur mit grünem Check **`abnahme`**. Ihn setzt der GitHub-Workflow `abnahme.yml`, keine Session kann ihn fälschen. Er prüft CI, Geheimnisse in allen Commits und die Belege im PR-Text und lässt Claude unabhängig gegen die Akzeptanzkriterien prüfen. Grün ist das Ja zum Merge, auch für Plugin- und Prod-Code.
- Ein Ja des Menschen braucht es nur vor dem Scharfschalten (erster echter Versand/Post, Limits hoch, Zahlungen/Trades, Prod-Daten löschen). Schaltet schon der Merge scharf oder ändert er das Tor selbst, wartet der Workflow auf den Klick in der Environment `freigabe`.
- Wer baut, mergt nicht: Unter-Sessions melden PR und SHA an die Session, die sie gestartet hat. Ohne Mutter-Session mergt die Session selbst, sobald `abnahme` grün ist.
- Gebündelt: ein Commit je Ticket. Ein Sammel-PR (Merge ohne Squash) geht raus, sobald 5 Änderungen da sind, eine dringend ist oder nichts mehr nachkommt; nie auf künftige Arbeit warten. Einzeln nur Reparaturen und Außenwirkung.
- Ehrlich: Was nicht lief, steht unter „Nicht getestet“.

## Ablauf
1. **Ticket** aus dem Branch (`<type>/<PREFIX>-<nr>-…`); fehlt es: `/ticket`.
2. **Stand:** `git status` sauber, Commits `<type>(<PREFIX>-<nr>): …`, `git fetch origin && git rebase origin/main`.
3. **Unit-Tests** (Befehl aus Projekt-CLAUDE.md, `package.json`, `Makefile`, `pyproject`) bis grün; die letzten Zeilen sind Beleg.
4. **Ende-zu-Ende** einmal mit echten Daten; was nach außen wirkt, nur als Trockenlauf. Beleg: Ausgabe, Screenshot oder Log.
5. **Außenwirkung** (Versand, Zahlungen, Prod-Daten, Geheimnisse): vor dem Push `work-convention:security-reviewer` als Subagent mit frischem Kontext; rote Befunde beheben.
6. **Push:** `git push -u origin HEAD` (der pre-push-Hook testet).
7. **PR:** `gh pr create --title "<type>(<PREFIX>-<nr>): <was>" --body-file <datei>`. Diese Abschnitte prüft das Tor (Sammel-PR: je Ticket `## Ticket <ID>` mit `###`-Unterabschnitten):
   ```markdown
   ## Ticket
   <PREFIX>-<nr> (<Link>)
   ## Akzeptanzkriterien
   - <2–6 prüfbare Punkte, auch was nicht dazugehört>
   ## Was
   - <Änderung>
   ## Getestet
   - Unit-Tests: <Befehl> → <N grün> (Auszug)
   - Ende-zu-Ende: <was, mit welchen Daten> → <Ergebnis, Beleg>
   ## Nicht getestet
   - <ehrlich; „nichts“ nur, wenn wirklich nichts fehlt>
   ## Rollout
   <wirkt nach außen? → klein starten, gemeinsam prüfen>
   ```
8. **Tor abwarten:** einmal `gh pr checks <nr> --required --watch` bzw. `gh run watch <run-id> --exit-status` als Hintergrund-Befehl (`run_in_background`), keine Abfrage-Schleife. **Session-Token (fein granular) hat kein Recht „Checks“:** `gh pr checks` und `gh pr view --json statusCheckRollup` liefern dann 403. Stattdessen Läufe über Actions lesen (`gh run list --branch <branch> --json name,status,conclusion,databaseId`, warten mit `gh run watch <run-id> --exit-status`). **Im Tor-Repo zählt nur der Actions-Job `abnahme`** des Workflows `abnahme.yml`. Den Status `abnahme` per `gh api repos/<owner>/<repo>/commits/<sha>/status` nur im Übergang ohne Tor lesen: Diesen Status kann eine Session mit ihrem eigenen Token setzen, im Tor-Repo beweist er nichts. Den Turn nicht mit „melde mich, wenn CI fertig ist“ beenden: Die Session wacht beim Ende des Befehls von selbst auf, liest das Ergebnis und meldet es (Unter-Session: an ihre Mutter-Session). Rot: Zusammenfassung des Jobs „pruefung“ lesen (`gh run view <run-id>`, Abschnitt „Abnahme“), beheben, pushen; jeder neue Commit wird neu geprüft. Wartet `freigabe`: dem Menschen (bzw. der Mutter-Session) melden, dass er unter Actions → Run → „Review deployments“ freigibt.
9. **Merge** nach grünem `abnahme`: Einzel-PR `gh pr merge <nr> --squash --delete-branch --match-head-commit <sha>`; Sammel-PR **immer** `--merge` (nie Squash, ein Commit je Ticket bleibt rücknehmbar).
10. **Aufräumen:** eigener Arbeits-Worktree → `ExitWorktree` mit Entfernen; Branch löschen; HQ.md bzw. Mutter-Session auf Stand bringen. Eine Bau-Session endet mit ihrem Ticket (ihre Rolle-Datei liegt im Worktree und geht mit ihm); die ersten 5 Sonnet-Tickets prüft die HQ vor der Übernahme zusätzlich mit einem Opus-Schattenprüfer (docs/MODEL_ROUTING.md).
11. **Scharfschalten** erst nach dem Ja des Menschen, dann klein starten und das erste echte Ergebnis gemeinsam prüfen.
