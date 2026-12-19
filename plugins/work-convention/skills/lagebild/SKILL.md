---
name: lagebild
description: "Kurzes, belegtes Lagebild eines ganzen Projekts: was läuft, was offen ist, was blockiert und was nur der Mensch (Operator) kann. Quellen: HQ.md, git, offene PRs/Issues (gh), Tickets. Nutzen bei „wie stehen wir da“, „Stand?“, „Lage?“, „was ist offen“, „wo hängt es“."
argument-hint: "[projekt]"
context: fork
allowed-tools:
  - Read
  - Grep
  - Glob
  - Bash(git fetch *)
  - Bash(git status *)
  - Bash(git log *)
  - Bash(git branch *)
  - Bash(git worktree list*)
  - Bash(gh pr list *)
  - Bash(gh pr checks *)
  - Bash(gh issue list *)
  - Bash(grep *)
  - Bash(head *)
---

# Lagebild $ARGUMENTS

Nur lesen. Nichts ändern, nichts senden.

## Quellen (in dieser Reihenfolge)
0. **Zuerst** `git fetch origin`, damit `origin/main` aktuell ist, und die Tickets der letzten 48 h samt Kommentaren lesen (`gh issue list --state all --json number,title,updatedAt,comments`).
1. **HQ.md:** im Worktree `hq-<projekt>…` (`git worktree list | grep -i hq-`). Notiere, wie alt „Zuletzt aktualisiert“ ist.
2. **git:**
   - `git fetch --prune -q`
   - `git status -sb`
   - `git log origin/main --oneline -10`
   - `git branch -r --sort=-committerdate | head -15`
   - `git worktree list`
3. **PRs:** `gh pr list --state open --json number,title,headRefName,isDraft,reviewDecision,updatedAt`. Bei jeder offenen PR: `gh pr checks <nr>`.
4. **Issues:** `gh issue list --state open --limit 30 --json number,title,labels,updatedAt`
5. **Tickets/Blocker:**
   - `BLOCKERS.md` und die letzten Einträge in `DECISIONS.md`
   - ClickUp nur, wenn das Projekt ClickUp nutzt (steht in der Projekt-CLAUDE.md)

## Ausgabe (höchstens ~15 Zeilen, Deutsch)
```
**Lagebild <Projekt>** – Stand <Datum Uhrzeit>
**Läuft:** <Punkt> (Beleg)
**Offen:** <Punkt> (Beleg)
**Blockiert:** <Punkt> – woran (Beleg)
**Nur du:** <Punkt> – was genau du tun musst
**Nächster Schritt:** <ein Satz>
```

## Harte Regeln
- Jeder Punkt hat einen Beleg: PR #, Issue #, Commit-Hash, `Datei:Zeile` oder CI-Status.
- Keine Vermutungen. Was unklar ist, heißt „unklar“ und bekommt die Quelle, die fehlt.
- Widersprechen sich HQ.md und git/gh, gilt git/gh. Den Widerspruch nennen.
- PR mit roter CI oder Konflikt → „Blockiert“.
- „Nur du“ ist nur, was wirklich nur der Mensch kann (Entscheidung, Login, Geld, Ja vor dem Scharfschalten, z. B. erster Versand nach außen).
