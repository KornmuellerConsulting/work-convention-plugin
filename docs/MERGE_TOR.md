# Merge-Tor (v2.2, Wache v2.5.0)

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
- **In Claude:** `pre-bash-guards.sh` blockt `gh pr merge`, solange für den Head-Commit kein BESTANDEN (und ggf. keine Freigabe) vorliegt **und** auf GitHub der Commit-Status `abnahme` nicht `success` ist. Neuer Push = neue Abnahme.
  - **Zwei Quellen (seit v2.5.0):** Urteilsdatei (lokal) und GitHub-Status `abnahme` (für alle sichtbar, dem Konto zugeordnet). Eine selbst geschriebene Datei allein öffnet das Tor nicht mehr.
  - **Wie gelesen wird:** `hooks/merge-tor.awk` zerlegt den Befehl wie bash/zsh in Wörter und Teilbefehle (Anführungszeichen, `\`, Zeilenfortsetzung, `$(…)`, Kommentare, Here-Docs, Umleitungen). Geprüft wird genau der PR, den `gh` bekäme. Befehlsteile nach dem Merge spielen keine Rolle (`… ; grep '"x"' | grep "\|"` ist ok). Zerlegte Wörter wie `mer''ge` oder `g\h` werden wie von der Shell zusammengesetzt und geprüft. Text, den eine Shell später selbst ausführt (`eval`, `bash -c`, Here-Doc, Backticks), wird ohne Zitate gelesen.
  - **Welcher PR?** `-R`/`--repo <owner/repo>` (auch vor `pr`/`merge`: `gh -R x pr merge 5`, `gh pr -R x merge 5`), `GH_REPO=…` direkt vor `gh` oder eine PR-URL legen das Repo fest. Sie werden an `gh pr view` durchgereicht. Sonst gilt der Arbeitsordner: `cwd` der Hook-Eingabe bzw. Projektordner, verschoben durch vorangestellte `cd <ordner> &&`. Aus einem fremden Ordner also `gh pr merge <nr> -R <owner/repo> …` oder mit PR-URL mergen. `gh` darf auch mit vollem Pfad aufgerufen werden.
  - **Welches Urteil?** Gesucht wird im zentralen Ordner des Repos und im `<git-common-dir>/abnahme/` des Arbeitsordners. Liegen mehrere vor, müssen alle BESTANDEN sein; die Freigabe zählt in jedem der Ordner.
  - **Geblockt, weil nicht eindeutig oder eine Umgehung:**
    - mehr als ein Merge je Befehl;
    - Merge hinter `eval`, `bash -c`/`sh -c`, `env`, `xargs`, `sudo`/`command`/`exec`, über eine Variable statt `gh`, über einen `gh`-Alias oder eine Shell-Funktion `gh`;
    - Merge in Klammern, Subshell, `$(…)` oder Backticks;
    - der Merge-Text in `echo`, Kommentar oder Here-Doc (Text, der ihn nur erwähnt, per `-F`/`--body-file` aus einer Datei);
    - Variablen/`$(…)` in den Merge-Argumenten (Text per `--body-file`);
    - andere Zuweisungen als `GH_REPO=` vor `gh`, Platzhalter oder Klammer-Expansion (`{-R,x}`) im Merge-Befehl, mehrstellige fd-Umleitung (`42>datei`), offene Anführungszeichen;
    - ein Unterbefehl als Variable (`gh $X 7`, `gh pr mer${x}ge`) und Indirektion im selben Befehl (`$G $P $M 7`, Funktion mit `gh pr "$@"`, `xargs gh`, Schleife mit `gh $a $b`), **sofern „merge“ als eigenes Wort im Befehlstext steht** (seit v2.5.2 nicht mehr als Teil eines Pfads wie `…/migrate-020-merge-wache/` oder `/tmp/merge-x`; siehe Grenzen);
    - Merge über die API (`…/pulls/<nr>/merge`, auch mit Variable im Pfad, `mergePullRequest`, `enablePullRequestAutoMerge`, `enqueuePullRequest`, auch per curl);
    - Befehle über 64 KB, die gh und merge enthalten (der Leser wäre zu langsam).
  - **Pflicht bei jedem Merge (seit v2.5.0):** eine ausgeschriebene PR-Nummer oder -URL und `--match-head-commit <sha>` des abgenommenen Commits. Fehlt der Commit, nennt die Meldung den passenden SHA. Damit lehnt GitHub selbst jeden anderen Stand ab, etwa einen Push kurz vor dem Merge, einen Branch-Wechsel, ein anderes Repo/einen anderen Host oder einen späteren Stand bei `--auto`.
  - **Flags:** `--admin` wird immer geblockt. Ein angegebener `--match-head-commit` muss dem Head-Commit entsprechen. `--disable-auto` braucht keine Abnahme.
  - Beispiel: `gh pr merge 12 --squash --delete-branch --match-head-commit 0123abcd… -R owner/repo`
  - **Vorspann:** ausgewertet wird nur die strenge Form `cd <ordner> && cd <ordner> && [GH_REPO=<owner/repo> ]gh pr merge …`. An der Stelle der weiteren Glieder sind also nur weitere `cd` erlaubt; `cd X && git pull && gh pr merge` braucht `-R`. Ändert ein Vorspann sonst evtl. Ordner oder Repo (`cd`/`pushd`/`chdir`/`source`/`.`/`eval`/`export`, `GH_REPO=`/`GIT_DIR=`, Variable als Befehl, Subshell …), braucht der Merge `-R` oder eine PR-URL. Ein Vorspann ohne solche Teile (`git fetch && gh pr merge 5`) ist ok.
  - **Nichts ermittelbar** (kein PR-Commit, `cd` ins Leere ohne `-R`, Commit nicht 40 Hex-Zeichen): harter Block. **Ohne `jq`** oder ohne `merge-tor.awk` blockt die Wache jeden `gh`-Merge.
  - **Grenzen:** Eine Textprüfung sieht Folgendes nicht sicher:
    - Aliasse oder Funktionen aus dem Shell-Snapshot der Session;
    - Indirektion in Skript-Dateien oder über Variablen aus früheren Befehlen;
    - ein Wort „merge“, das erst **zur Laufzeit zusammengesetzt** wird (`G=gh; M=mer; $G pr ${M}ge 7`, Funktion `f $(printf mer)ge 7`, base64, `\x65`) oder aus einem längeren Wort herausgeschnitten wird (`M=merge-x; $G pr ${M%-x} 7`);
    - eine Befehlsersetzung, die erst bei der **Rechenauswertung** läuft. Bash führt bei `[[ … -eq … ]]`, `let` und `(( … ))` Ersetzungen in Array-Subskripten aus, auch wenn sie in Zitaten stehen (`'a[$(…)]'`). zsh tut das nur, wenn das Array existiert. `[`/`test` führen in bash 3.2 und zsh 5.9 nichts aus. Bei `[`/`[[` blockt die Wache, sobald der Befehl `$(…)` oder Backticks und „merge“ als Wort enthält; `let` und `(( … ))` erkennt sie nicht (war schon vor v2.5.2 so);
    - ebenfalls schon vor v2.5.2 offen (Kandidaten für ein Folge-Ticket): `eval 'gh pr ${X:-merge} 7'` und `bash -c '…'` mit Standardwert im Text.

    In diesen Fällen erkennt die Wache keinen Merge, und auch die Pflicht zu `--match-head-commit` greift nicht.

    Die harte Grenze ist das Ruleset auf GitHub (unten). Es verlangt den Status `abnahme` für den Head, egal wie gemergt wird. Die Wache fängt eilige und versehentliche Formen ab, gegen bewusstes Verschleiern schützt nur das Ruleset.
  - Ausnahme pro Repo: `WORK_CONVENTION_MERGE_TOR=off` in der `.env` (nur bewusst, mit Decision-Block).
- **Auf GitHub:** Ruleset „Merge-Tor“ auf dem Standard-Branch – nur per PR, Pflicht-Prüfung `abnahme`. Anlegen mit `scripts/github-merge-tor.sh <owner/repo> --anwenden` (ohne `--anwenden` nur Probelauf).

## Vorsicht bei Repos mit Direkt-Pushes
Pushen Bots oder Pipelines direkt auf `main` (Beispiel: apps – Daten- und Radar-Commits), würde das Ruleset sie abweisen. Vorher entweder die Pushes auf einen eigenen Daten-Branch umziehen oder `--bots-durchlassen` (GitHub Actions darf direkt pushen). Pushes, die unter einem persönlichen Konto laufen, lassen sich nicht gezielt ausnehmen – die müssen auf einen Bot oder Daten-Branch umgestellt werden.
