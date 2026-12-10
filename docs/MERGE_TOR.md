# Merge-Tor (v2.2, Wache v2.3.1)

**Grundsatz:** Gemergt wird nur, was unabhängig abgenommen ist. Die bestandene Abnahme ist das OK für den Merge. Ein Mensch gibt nur zusätzlich frei bei **Außenwirkung** (Bewerbungen, Mails, Posts, Zahlungen, Produktions-Deploy/-Migration) oder einem **roten Security-Befund**.

## Ablauf
1. **Ticket mit Akzeptanzkriterien** (`/ticket` – Pflicht, 2–6 prüfbare Punkte). Claude schreibt sie immer selbst ins Ticket und zeigt sie; der Mensch widerspricht nur, wenn etwas nicht passt.
2. **Bauen** in einer (Unter-)Session, Beleg mit dem `tester`, PR über `/fertig`.
3. **Abnahme** `/abnahme <pr>` – in HQ-Projekten durch die **HQ**:
   - Agent `abnahme` (Opus, ändert keinen Code) prüft jedes Kriterium gegen Diff und Belege, lässt die Tests selbst laufen, prüft CI, Scope-Drift und die Ehrlichkeit von „getestet / nicht getestet“.
   - Bei riskanten Stellen vorher `security-reviewer`; fehlt ein Beleg, vorher `tester`.
   - Urteil gilt nur für den **aktuellen Commit**: `~/.claude/work-convention/abnahme/<owner>__<repo>/<sha>.json` (zentral, klein geschrieben) **und** `<git-common-dir>/abnahme/<sha>.json` (nicht im Repo), wenn die Session im Repo läuft.
   - GitHub-Commit-Status `abnahme` = success/failure.
4. **Merge** durch die HQ bei BESTANDEN (bei Außenwirkung erst nach Freigabe; `<sha>.freigabe`). Bei NICHT BESTANDEN gehen die Befunde an die bauende Session zurück.

## Erzwungen an zwei Stellen
- **In Claude:** `pre-bash-guards.sh` blockt `gh pr merge`, solange für den Head-Commit kein BESTANDEN (und ggf. keine Freigabe) vorliegt. Neuer Push = neue Abnahme.
  - **Welcher PR?** `-R`/`--repo <owner/repo>`, `GH_REPO=…` oder eine PR-URL legen das Repo fest (werden an `gh pr view` durchgereicht). Sonst gilt der Arbeitsordner: `cwd` der Hook-Eingabe bzw. Projektordner, verschoben durch vorangestellte `cd <ordner> &&`. Aus einem fremden Ordner also `gh pr merge <nr> -R <owner/repo> …` oder mit PR-URL mergen.
  - **Welches Urteil?** Gesucht wird im zentralen Ordner des Repos und im `<git-common-dir>/abnahme/` des Arbeitsordners. Liegen mehrere vor, müssen alle BESTANDEN sein; die Freigabe zählt in jedem der Ordner.
  - **Nur eindeutige Befehle:** genau ein `gh pr merge` je Befehl, keine Maskierung (`\`, `$'…'`) und keine gemischten Anführungszeichen (`'` und `"`) in den Merge-Argumenten. Ein Vorspann wird nur in der strengen Form `cd <ordner> && … && [GH_REPO=<owner/repo> ]gh pr merge …` ausgewertet; nennt er sonst `cd`/`pushd`/`chdir`/`source`/`.`/`GH_REPO`/`GIT_DIR` oder Variablen (Subshell, `echo`, `;`, `if`, `'cd'` …), braucht der Merge `-R` oder eine PR-URL.
  - **Nichts ermittelbar** (kein PR-Commit, `cd` ins Leere ohne `-R`, Commit nicht 40 Hex-Zeichen): harter Block.
  - Ausnahme pro Repo: `WORK_CONVENTION_MERGE_TOR=off` in der `.env` (nur bewusst, mit Decision-Block).
- **Auf GitHub:** Ruleset „Merge-Tor“ auf dem Standard-Branch – nur per PR, Pflicht-Prüfung `abnahme`. Anlegen mit `scripts/github-merge-tor.sh <owner/repo> --anwenden` (ohne `--anwenden` nur Probelauf).

## Vorsicht bei Repos mit Direkt-Pushes
Pushen Bots oder Pipelines direkt auf `main` (Beispiel: apps – Daten- und Radar-Commits), würde das Ruleset sie abweisen. Vorher entweder die Pushes auf einen eigenen Daten-Branch umziehen oder `--bots-durchlassen` (GitHub Actions darf direkt pushen). Pushes, die unter einem persönlichen Konto laufen, lassen sich nicht gezielt ausnehmen – die müssen auf einen Bot oder Daten-Branch umgestellt werden.
