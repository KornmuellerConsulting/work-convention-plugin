# Merge-Tor (v2.2, Wache v2.5.0)

**Grundsatz:** Gemergt wird nur, was unabhängig abgenommen ist. Die bestandene Abnahme ist das OK für den Merge. Ein Mensch gibt nur zusätzlich frei bei **Außenwirkung** (Bewerbungen, Mails, Posts, Zahlungen, Produktions-Deploy/-Migration). Ein **roter Security-Befund** vor dem Merge braucht kein Ja (seit 11.12.2026): Er wird behoben, dann laufen Security und Abnahme erneut; ist die Wiederprüfung grün, ist die bestandene Abnahme das OK. Zum Menschen geht nur, was sich vor dem Merge nicht beheben lässt: eine Abwägung (Risiko bewusst tragen), etwas schon Gemergtes oder Live-Gegangenes, ein geleaktes Geheimnis.

## Ablauf
1. **Ticket mit Akzeptanzkriterien** (`/ticket` – Pflicht, 2–6 prüfbare Punkte). Claude schreibt sie immer selbst ins Ticket und zeigt sie; der Mensch widerspricht nur, wenn etwas nicht passt.
2. **Bauen** in einer Unter-Session oder durch einen Agenten, Beleg mit dem `tester`, PR über `/fertig`. Der Bauer meldet PR und SHA an seine HQ (= Mutter-Session) und prüft nie sich selbst.
3. **Abnahme** `/abnahme <pr>` – durch die **HQ (= Mutter-Session)**, Agenten `abnahme` und `security-reviewer` parallel im Hintergrund, jeder in eigenem Scratch-Ordner. Bei Nein gehen die Befunde zurück an den Bauer:
   - Agent `abnahme` (Opus, ändert keinen Code) prüft jedes Kriterium gegen Diff und Belege, lässt die Tests selbst laufen, prüft CI, Scope-Drift und die Ehrlichkeit von „getestet / nicht getestet“.
   - Fehlt ein Beleg, vorher `tester`.
   - Urteil gilt nur für den **aktuellen Commit**: `~/.claude/work-convention/abnahme/<owner>__<repo>/<sha>.json` (zentral, klein geschrieben) **und** `<git-common-dir>/abnahme/<sha>.json` (nicht im Repo), wenn die Session im Repo läuft.
   - GitHub-Commit-Status `abnahme` = success/failure.
   - **Ohne HQ** (Einzelsession, kein Brief mit HQ-ID, seit 11.12.2026): Die Session, die gebaut hat, startet beide Agenten selbst als Subagenten mit frischem Kontext und gibt ihnen nur PR, SHA, Kriterien und Diff, nicht ihre Einschätzung. Bei Nein behebt sie und startet für den neuen SHA neue Agenten, bei Ja speichert sie Urteil und Status und mergt selbst. Wer gebaut hat, nimmt sich nie im eigenen Kontext ab. Die Wache zählt das Urteil wie jedes andere.
4. **Merge:** Bei Ja mergt die HQ (ohne HQ die Session selbst). Bei Freigabe-Fragen (Plugin-Hooks/-Skills/-Agents/-Skripte, Außenwirkung, unbehebbarer Security-Befund) fragt sie den Menschen selbst (`<sha>.freigabe`). Nichts wird an eine andere HQ weitergereicht.
5. **Gebündelt** (11.12.2026): ein Commit je Ticket. 3–5 fertige, lokal grüne Änderungen, oder sobald eine dringend ist, gehen als **ein Sammel-PR** durch eine Abnahme (Kriterien-Tabelle je Ticket, Scope-Drift nur, was zu keinem Ticket gehört), einen Merge ohne Squash und einen Versionssprung. Weil ohne Squash jeder Zwischen-Commit in main landet, scannt die Abnahme alle Commits `origin/main..HEAD` auf Geheimnisse. Einzeln laufen nur Reparaturen von Kaputtem und Änderungen mit Außenwirkung. Merge: Einzel-PR `gh pr merge <nr> --squash --delete-branch --match-head-commit <sha>`, Sammel-PR `gh pr merge <nr> --merge --delete-branch --match-head-commit <sha>` (jede Änderung bleibt einzeln rücknehmbar).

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
  - **Neu einlesender und schlafender Code (seit v2.6.1):** Steht „merge“ als Wort im Befehl, blockt die Wache außerdem:
    - **Shells, die Text neu einlesen:** ein Wort `eval`, `source`, `trap`, `bash`, `sh`, `zsh`, `dash`, `ksh`, `mksh` oder `busybox` an beliebiger Stelle (also auch `env bash -c`, `xargs bash -c`, `find -exec sh -c`, `bash -ec`, `bash <<'E'`, `\eval`) bzw. `.` als Befehlswort, zusammen mit einem gh-artigen Token (`gh`, Pfad zu gh, Platzhalter wie `g[h]`, `?h`, `g?`). Standardwerte wie `${X:-merge}` liest die Wache im Text von `eval`/`-c` wie das eingesetzte Wort.
    - **Rechenauswertung:** Bash führt bei der Rechenauswertung Befehlsersetzungen in Array-Subskripten aus, auch wenn sie in Zitaten stehen oder per `read`/Here-Doc in eine Variable kommen (`'a[$(xargs gh pr <<<"merge 7")]'`). Der Leser markiert dafür `(( ))`, `$(( ))`, `$[ ]`, `${a[…]}`, `${#a[…]}`, `${!x}`, `${@:x}`, `${x:n}`, zsh `$a[…]` und Here-Docs ohne zitierten Begrenzer mit solchen Formen. Als Befehlswort, auch zitiert oder hinter `builtin`/`command`/`env`, zählen `let`, `integer`, `float`, `repeat`, `declare`/`typeset`/`local -i`, `unset`/`read`/`printf` mit `name[…]`, `shift` mit Nicht-Zahl und `[[ … -eq … ]]`. Kommen dazu `$(…)` oder Backticks sowie gh oder eine Variable, blockt die Wache. Text in einfachen Zitaten und in Here-Docs mit `<<'EOF'` sieht der Leser wie die Shell als reinen Text. Deshalb bleiben Commit- und PR-Texte per `"$(cat <<'EOF' … EOF)"` frei. `[` und `test` rechnen nicht (gemessen in bash 3.2, zsh 5.9 und ksh) und zählen nicht.
    - **Verschachtelt:** Text in Backticks, in `${…}` (etwa `${z:-$(let y)}`) und in Here-Docs ohne zitierten Begrenzer führt die Shell aus. Die Wache prüft ihn deshalb mit auf Shell- und Rechen-Wörter. Ebenso erkennt sie eine Shell hinter `env`/`command`/`exec`/`xargs`, deren Name ein Platzhalter oder eine Variable ist (`env $SHELL -c`, `env /bin/b?sh -c`), `env -S`, zsh `${(e)…}` und `print -P`. `[[`/`[`/`test` mit `-v` und Subskript zählen als Rechen-Kontext.
    - **Bewusste Fehlalarme**, selten und mit Ausweg über `-F`/`--body-file` oder einen eigenen Befehl:
      - `bash -c '… gh …'` zusammen mit „merge“;
      - `for ((…))` mit `$(…)` und Variable vor einem `git merge` im selben Befehl;
      - `${x:0:40}` mit `x=$(gh …)` und dem Wort „Merge“;
      - Text, der `gh pr ${X:-merge}` wörtlich nennt;
      - ein Here-Doc **ohne** zitierten Begrenzer (`<<EOF` statt `<<'EOF'`), dessen Text „let“, „eval“ oder „bash“ zusammen mit gh, `$(…)` und Merge enthält;
      - ein echter `gh pr merge` in einer Kette mit `bash …`, `sh -c …` oder `source …` (`bash scripts/test.sh && gh pr merge …`). Den Merge als eigenen Befehl ausführen, wie es die Meldung verlangt;
      - `${PRS[0]}` (Array-Subskript) zusammen mit `$(…)`, gh und Merge, etwa in `echo "${PRS[0]} bereit zum Merge: $(date)"`.
  - **Grenzen:** Eine Textprüfung sieht Folgendes nicht sicher:
    - Aliasse oder Funktionen aus dem Shell-Snapshot der Session;
    - Indirektion in Skript-Dateien oder über Variablen aus früheren Befehlen;
    - ein Wort „merge“, das erst **zur Laufzeit zusammengesetzt** wird (`G=gh; M=mer; $G pr ${M}ge 7`, Funktion `f $(printf mer)ge 7`, base64, `\x65`, zsh `${X:l}` aus `MERGE`) oder aus einem längeren Wort herausgeschnitten wird (`M=merge-x; $G pr ${M%-x} 7`); ebenso ein `$(`, das verschlüsselt in `$'…\x24(…'` steht;
    - andere Interpreter mit eigenem Prozessaufruf (`python3 -c 'os.system(…)'`, `perl -e`, `ruby -e`, `node -e`, `osascript -e 'do shell script …'`);
    - eine Shell, deren Name ohne Wrapper erst zur Laufzeit feststeht (`$SHELL -c …` direkt am Befehlsanfang erkennt die Wache als Variable, `alias`/Funktion aus früheren Befehlen nicht);
    - Code, der erst zur Laufzeit von außen kommt (Datei, Netz, Umgebung) und dann per `eval`, Rechenauswertung oder Skript läuft.

    In diesen Fällen erkennt die Wache keinen Merge, und auch die Pflicht zu `--match-head-commit` greift nicht.

    Die harte Grenze ist das Ruleset auf GitHub (unten). Es verlangt den Status `abnahme` für den Head, egal wie gemergt wird. Die Wache fängt eilige und versehentliche Formen ab, gegen bewusstes Verschleiern schützt nur das Ruleset.
  - Ausnahme pro Repo: `WORK_CONVENTION_MERGE_TOR=off` in der `.env` (nur bewusst, mit Decision-Block).
- **Auf GitHub:** Ruleset „Merge-Tor“ auf dem Standard-Branch – nur per PR, Pflicht-Prüfung `abnahme`. Anlegen mit `scripts/github-merge-tor.sh <owner/repo> --anwenden` (ohne `--anwenden` nur Probelauf).

## Vorsicht bei Repos mit Direkt-Pushes
Pushen Bots oder Pipelines direkt auf `main` (Beispiel: apps – Daten- und Radar-Commits), würde das Ruleset sie abweisen. Vorher entweder die Pushes auf einen eigenen Daten-Branch umziehen oder `--bots-durchlassen` (GitHub Actions darf direkt pushen). Pushes, die unter einem persönlichen Konto laufen, lassen sich nicht gezielt ausnehmen – die müssen auf einen Bot oder Daten-Branch umgestellt werden.
