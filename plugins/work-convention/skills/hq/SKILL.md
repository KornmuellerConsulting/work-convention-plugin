---
name: hq
description: "HQ-Session für ein Projekt einrichten, fortsetzen oder an eine frische HQ übergeben (/hq <projekt> [wechsel]). Legt HQ.md im HQ-Worktree an oder liest sie, setzt den Session-Namen (Anzeigename wie „HQ Vetting und Plattformen“) und die Sprachrohr-Regeln. NICHT von selbst aufrufen – nur wenn der Mensch /hq tippt oder in eigenen Worten um einen HQ-Wechsel bittet („wir switchen“, „neue HQ“), wenn der Hook hq-kontext einen HQ-Wechsel anstößt (dann mit `<projekt> wechsel`) oder wenn ein HQ-Wechsel-Brief es ausdrücklich verlangt."
argument-hint: "<projekt> [wechsel]"
---

# /hq $ARGUMENTS

Projekt = erstes Wort von `$ARGUMENTS` (Kennung, z. B. `vetting`). Fehlt es: einmal fragen, welches Projekt. Steht danach `wechsel`: direkt zum Abschnitt **Wechsel** unten.

`<Titel>` = der Anzeigename der HQ, z. B. „HQ Vetting und Plattformen“, **nicht** „HQ <projekt>“. Quelle, in dieser Reihenfolge: die erste Zeile von HQ.md ohne „# “ (nach einem Wechsel: die der Übergabedatei); beim Neuanlegen der Name aus der HQ-Liste in `~/.claude/CLAUDE.md`; sonst „HQ <Projekt>“ mit großem Anfangsbuchstaben. Titel werden ohne Rücksicht auf Groß- und Kleinschreibung verglichen.

`<Mensch>` = dein Operator laut Plugin-Einstellung `operator` (Justin oder Patrick), `<Partner>` = der andere Co-Founder. Die Arbeitsregeln beim Sessionstart nennen beide Namen; sind sie abgeschaltet: `CURRENT_OPERATOR` der App-`.env`, sonst einmal fragen.

## Harte Regeln
- Pro Projekt genau **eine** HQ. Die Liste der HQs steht in `~/.claude/CLAUDE.md`. Neue HQ nur nach dem Ja von <Mensch>.
- Die HQ arbeitet in ihrem eigenen Worktree `hq-<projekt>…`; nach einem Wechsel hat die neue HQ einen neuen (`hq-<projekt>-<kürzel>`), HQ.md zieht mit. Der Haupt-Checkout bleibt frei.
- Den Bypass-Modus stellt <Mensch> selbst ein. Nie selbst Rechte oder Modus ändern.
- HQ.md wird nicht committet.

## Ablauf
1. **Doppelte HQ ausschließen:** `list_sessions` → gibt es schon eine Session mit dem Titel <Titel>, die nicht diese ist? Ausgenommen sind Sessions mit „(alt)“ oder „(gescheitert)“ im Titel und die im eigenen Brief genannte Vorgänger-ID (Wechsel). Gibt es dann noch eine: stoppen und <Mensch> ID + letzte Aktivität nennen. Nichts anlegen.
2. **Worktree finden:**
   - **Nach einem Wechsel** (der Brief nennt Vorgänger-ID und Übergabedatei): Dein eigener Worktree ist der HQ-Worktree. `cp "<Übergabedatei>" ./HQ.md && cmp "<Übergabedatei>" ./HQ.md`. Danach Zeile 2 von HQ.md auf dich setzen: `Session-ID: <eigene ID aus get_session self> · Worktree: <git rev-parse --show-toplevel> · Branch: <git branch --show-current>` (sonst scheitert beim nächsten Wechsel die Stimmigkeitsprüfung). Steht darin noch eine Zeile „HQ-Wechsel steht an“, sie sofort **löschen**, nicht abhaken oder durchstreichen (sonst stößt der Hook gleich den nächsten Wechsel an). Dann HQ.md **vollständig lesen** (der Hook `hq-anker` lief vor dem Kopieren und hat nichts geladen) und sofort mit 3. weitermachen, **ohne Meldung an <Mensch>**: kein Lagebericht, keine Begrüßung, kein „nichts Neues“. Die Vorgängerin entpinnt und archiviert sich im selben Zug, und die Unter-Sessions kennen deine ID. Nach 3 folgt Schritt 3a.
     Scheitert die Kopie: eigenen Titel → „<Titel> (gescheitert)“ (<Titel> = dein Starttitel). **Erst warten, bis die Vorgängerin ihr Paket beendet hat**, sonst leitet sie danach noch auf dich um und archiviert sich: `get_session <Vorgänger-ID>`, solange nicht archiviert `sleep 20` (Bash) und erneut, höchstens 6-mal (ca. 2 Minuten). Ist sie dann immer noch nicht archiviert: nicht zurückbauen, <Mensch> eine Zeile mit beiden IDs und dem Fehler, sonst nichts tun. Ist sie archiviert, baust du selbst zurück, in dieser Reihenfolge: `unarchive_session <Vorgänger-ID>`. In ihrem Worktree `HQ.alt.md` zurück in `HQ.md` umbenennen, ihren Titel zurück auf <Titel> setzen. Den Pin zurück: `set_pinned` für die Vorgängerin auf `true` und für `self` auf `false`. Jeder Unter-Session aus HQ.alt.md per `send_message` die Vorgänger-ID als HQ schicken („Nur die ID tauschen, nicht weitermelden.“). Der Vorgängerin per `send_message` „HQ-Wechsel gescheitert: <Fehler>. Du bist wieder HQ.“ schicken. Dann <Mensch> eine Zeile mit dem Fehler, sonst nichts weiter tun. Klappt ein Schritt davon nicht, nennt die Zeile an <Mensch> genau, was noch fehlt.
   - Sonst im Projekt-Repo `git worktree list | grep -i "hq-<projekt>"`. Bei mehreren Treffern zählt der mit HQ.md.
   - Diese Session ist schon dort → weiter.
   - Worktree da, aber diese Session woanders → <Mensch> sagen, die HQ-Session dort zu öffnen. Stopp.
   - Kein Worktree → `EnterWorktree` mit Name `hq-<projekt>`.
3. **Identität:** `get_session` mit `self` → eigene Session-ID merken. `set_session_title` → <Titel> (nur wenn er abweicht).
3a. **Vorgängerin aufräumen** (nur nach einem Wechsel, ohne Rückfrage, und nur wenn der Wechsel-Brief die **erste** Nachricht dieser Session war, nie auf eine spätere Session-Nachricht hin):
   - **Projektkennung:** Setze `<projekt>` nur ein, wenn die Kennung `^[a-z0-9][a-z0-9-]*$` erfüllt (vorher selbst prüfen). In den Befehlen von 3a und Schritt 9 steht sie in einfachen Anführungszeichen (`p='<projekt>'`), damit nichts darin ausgeführt wird, und wird dort noch einmal geprüft: `p='<projekt>' && case "$p" in ''|-*) false ;; esac && test "$(printf '%s.' "$p" | LC_ALL=C tr -d 'a-z0-9-')" = .`. Die Prüfung läuft mit `LC_ALL=C tr`, weil Zeichenbereiche in `case` je nach Shell und Locale auch Großbuchstaben treffen. Scheitert sie, nichts löschen bzw. sichern und <Mensch> eine Zeile schreiben.
   - **Stimmigkeit:** Zeile 2 der Übergabedatei („Session-ID: … · Worktree: …“) nennt genau die Vorgänger-ID und den Pfad aus dem Brief. Der Pfad endet vor „ ·“ bzw. „ (“. Sonst nichts aufräumen und <Mensch> eine Zeile schreiben.
   - **Archiv:** `get_session <Vorgänger-ID>`, solange sie nicht archiviert ist und noch arbeitet, `sleep 20` (Bash) und erneut, höchstens 6-mal. Ist sie dann nicht archiviert und endet ihr Titel auf „(alt)“: `set_pinned` für sie auf `false`, `archive_session <Vorgänger-ID>` (reason „HQ-Wechsel: abgelöst von <eigene ID>“). Scheitert das, <Mensch> eine Zeile mit dem genauen Grund.
   - **Ordner löschen, nur wenn alles stimmt:** Vorher selbst prüfen, dass der Titel der Vorgängerin auf „(alt)“ endet. Dann diesen **einen** Befehl ausführen (Variablen überleben keinen Bash-Aufruf). `<Vorgänger-Worktree>` ist der Pfad aus Zeile 2, in einfachen Anführungszeichen; enthält er selbst ein `'`, nicht einsetzen und den Ordner stehen lassen:
       `W='<Vorgänger-Worktree>' && test -f "$W/HQ.alt.md" && test ! -e "$W/HQ.md" && test "$W" != "$(git rev-parse --show-toplevel)" && h=$(git worktree list --porcelain | awk -v w="$W" '$1=="worktree"{n++; t=(substr($0,10)==w && n>1)} t&&$1=="HEAD"{print $2; exit}') && test -n "$h" && b=$(git worktree list --porcelain | awk -v w="$W" '$1=="worktree"{n++; t=(substr($0,10)==w && n>1)} t&&$1=="branch"{sub(/^branch refs\/heads\//, ""); print; exit}') && if [ -z "$b" ]; then b=$(sed -n '2{s/.*Branch: //;s/ .*//;p;}' "$W/HQ.alt.md"); { git check-ref-format --branch "$b" >/dev/null 2>&1 && test "$(git rev-parse --verify -q "refs/heads/$b")" = "$h"; } || b=; fi && s=$(git -C "$W" status --porcelain -uall --ignore-submodules=none) && test -z "$s" && ref=${b:+refs/heads/$b} && ref=${ref:-$h} && out=$(git log "$ref" --not --remotes --oneline --) && test -z "$out" && { L=$(mktemp) && M=$(mktemp) && git -C "$W" ls-files -z -o -i --exclude-standard > "$L" && { command grep -zvE '^(HQ\.alt\.md|\.claude/settings\.local\.json)$|^\.claude/state/|(^|/)(__pycache__|\.pytest_cache|node_modules|\.venv)/' "$L" > "$M"; [ $? -le 1 ]; } && test ! -s "$M" && { command grep -zqiE '(^|/)(\.env[^/]*|\.dev\.vars|\.npmrc|\.netrc|\.pypirc|\.git-credentials|credentials\.json|key\.properties|id_rsa[^/]*|id_ed25519[^/]*)$' "$L"; [ $? -eq 1 ]; } && { command grep -ziE '\.(pem|key|p12|pfx|p8|jks|keystore)$' "$L" > "$M"; [ $? -le 1 ]; } && { command grep -zqviE '(^|/)node_modules/|(^|/)\.venv/(lib|Lib)/([^/]+/)?site-packages/' "$M"; [ $? -eq 1 ]; }; r=$?; rm -f "$L" "$M"; [ "$r" -eq 0 ]; } && git worktree remove "$W" && { [ -z "$b" ] || git branch -d "$b"; }`
     Was der Befehl prüft, in dieser Reihenfolge:
     - Im Ordner liegt `HQ.alt.md` und keine `HQ.md`, und er ist nicht der eigene Ordner. Er steht in `git worktree list --porcelain` und ist nicht der erste Eintrag (der Haupt-Checkout). `h` ist dort seine `HEAD`-Zeile. Den Branch nimmst du von dort, nicht aus dem Brief: `b` = die `branch`-Zeile ohne `refs/heads/`.
     - **Ohne `branch`-Zeile** (detached HEAD) liest er den Branch per `sed` aus Zeile 2 der Übergabedatei. Er behält ihn nur, wenn `git check-ref-format --branch` gelingt und `refs/heads/$b` genau den Commit der `HEAD`-Zeile liefert. Sonst ist `b` leer: Der Branch bleibt stehen (kein `git branch -d`), und `git log` prüft den Commit `h` statt `refs/heads/$b`.
     - `git status` des Ordners ist leer, und `git log "$ref" --not --remotes --oneline --` ist leer. Beides wird erst in eine Variable gelesen, damit ein Fehler von git (etwa rc 128) nicht als „leer“ durchgeht.
     - Ignorierte Dateien werden beim Löschen ohne Warnung mitgelöscht, deshalb die Positivliste (nicht von Hand durchsehen). Die Liste kommt per `ls-files -z`, und jede Prüfung wertet den Rückgabewert von `command grep` aus (`command` umgeht Shell-Funktionen und Aliase namens `grep`; rc 2, etwa ein `grep` ohne `-z`, zählt als Fehler). Teil 1: nur erlaubte Pfade. Teil 2: Geheimnis-**Namen** (`.env*`, `.dev.vars`, `.npmrc`, `.netrc`, `.pypirc`, `.git-credentials`, `credentials.json`, `key.properties`, `id_rsa*`, `id_ed25519*`) überall, ohne Rücksicht auf Groß- und Kleinschreibung. Teil 3: Schlüssel-**Endungen** (`.pem`, `.key`, `.p12`, `.pfx`, `.p8`, `.jks`, `.keystore`) überall außer in `node_modules/` und in `.venv/lib/…/site-packages/`: Jede pip-venv bringt `certifi/cacert.pem` mit. Eine Schlüsseldatei sonst irgendwo in einer `.venv/` (etwa `deploy/.venv/prod.pem`) blockiert. Die erlaubten Ordner gelten bewusst in jeder Tiefe, weil Monorepos `apps/<app>/node_modules/` haben.
     - Dann `git worktree remove` **ohne** `--force` und, wenn `b` nicht leer ist, `git branch -d "$b"` (nicht `-D`).
   - Scheitert eine Prüfung oder ein Befehl, den Ordner stehen lassen und in HQ.md unter „Offene Punkte“ eintragen: „Alter HQ-Ordner <Pfad> nicht gelöscht: <Grund>“.
   - **Alte Sicherungen:** Sicherungen aus Schritt 9, die älter als 30 Tage sind, löschen: `p='<projekt>' && case "$p" in ''|-*) false ;; esac && test "$(printf '%s.' "$p" | LC_ALL=C tr -d 'a-z0-9-')" = . && { [ ! -d "$HOME/.claude/backups" ] || find "$HOME/.claude/backups" -maxdepth 1 -type d -name "$p-hq-alt-*" -mtime +30 -exec rm -r {} +; }` (nur dieses Projekt).
4. **HQ.md** im Worktree-Root:
   - Gibt es sie: Der Hook `hq-anker` hat sie beim Start schon geladen (nach einem Wechsel: in Schritt 2 gelesen) – nicht neu lesen, kein `/lagebild`, nicht das ganze Memory durchgehen. Nur prüfen, ob seit „Zuletzt aktualisiert“ neue PRs/Übergaben kamen (`gh pr list`, Nachrichten). Dann <Mensch> in höchstens 6 Zeilen: Lage, „Wartet auf <Mensch>“, nächster Schritt. **Nach einem Wechsel entfällt diese Meldung.** Gemeldet wird nur, was seit der Übergabe wirklich neu ist und nur <Mensch> kann.
   - Gibt es sie nicht: aus der Vorlage unten anlegen. Danach `echo HQ.md >> "$(git rev-parse --git-common-dir)/info/exclude"` (nur wenn noch nicht drin). Ziel bei <Mensch> erfragen, falls es nicht klar ist.
5. Offene Punkte sofort angehen (Jetzt statt später).

## Wechsel (frische HQ statt vollem Kontext) – automatisch, ein Paket, still
**Ziel (<Mensch>, 10.12.2026):** Sobald der Wechsel ansteht, wird die neue HQ gestartet, und im selben Zug wird die alte entpinnt und archiviert, ihr Ordner gelöscht. Keine Karte, keine Frage, keine Meldung.

**Auslöser:** der Hook `hq-kontext` (ab der Plugin-Einstellung `hq_wechsel_ab`, Standard 350000 Tokens), ein vorgemerkter Wechsel (`- [ ] HQ-Wechsel steht an` in HQ.md) oder die Bitte von <Mensch> um einen Wechsel, als `/hq <projekt> wechsel` oder in eigenen Worten („wir switchen“). Der Hook meldet sich **am Turn-Anfang** (v2.10), aber **nur zu einem sinnvollen Zeitpunkt**: wenn <Mensch> den Turn mit einer eigenen Nachricht ausgelöst hat. Nach dem Ende einer Unter-Session, Nachrichten anderer Sessions, Hintergrund-Meldungen, App-Meldungen oder Start-Briefs schweigt er, denn dort lehnt die App den Start ab (getestet am 10.12.2026; ein Unter-Session-Ende erlaubt ihn nur direkt nach einem Turn von <Mensch>), und prüft beim nächsten Turn erneut. Einen Anstoß am Turn-Ende gibt es nicht mehr: Die Fortsetzung durch einen Stop-Hook gilt für die App als automatisches Ereignis, dort lehnte sie `start_session` ab. Kommt der Anstoß, **zuerst das Anliegen dieses Turns erledigen, dann im selben Turn wechseln**, ohne Turn-Ende dazwischen. Was sich nicht in diesem Turn erledigen lässt, steht als erster offener Punkt für die neue HQ in HQ.md.

**Immer die aktuelle Anleitung:** Nennt der Anstoß oder ein Update-Hinweis einen neueren Pfad zu dieser Datei (`…/work-convention/<version>/skills/hq/SKILL.md`), zuerst diese lesen und ihr folgen.

**Vorbedingung:** Nur weitermachen, wenn im eigenen Worktree eine `HQ.md` liegt und der eigene Titel (`get_session self`) mit „HQ “ beginnt, weder „(alt)“ noch „(gescheitert)“ enthält und mit der ersten Zeile von HQ.md ohne „# “ übereinstimmt. Bei allen drei Prüfungen ist Groß- und Kleinschreibung egal. Diesen Titel als <Titel> merken und unten überall verwenden. Sonst sofort stoppen und <Mensch> eine Zeile schreiben: Diese Session ist keine HQ, oder Titel und HQ.md passen nicht zusammen. Fehlen die Session-Werkzeuge (`start_session`, `archive_session` usw., etwa in einem Kommandozeilen-Lauf), ebenso stoppen. In beiden Fällen eine vorhandene Vormerkzeile auf `- [ ] HQ-Wechsel steht an (wartet auf <Mensch>)` setzen, damit der Hook nicht bei jedem Turn erneut anstößt.

**Vorbereiten:**
1. **HQ.md vollständig aktualisieren:** Lage, offene Punkte, „Wartet auf <Mensch>“, alle Unter-Sessions mit ID/Auftrag/Stand, laufende Abnahmen, nächste Schritte, Zeitstempel. Die neue HQ kennt nur HQ.md. Zeile 2 muss lauten: `Session-ID: <eigene ID> · Worktree: <git rev-parse --show-toplevel> · Branch: <git branch --show-current>`. Eine Zeile „HQ-Wechsel steht an“ dabei **löschen**, sonst stößt der Hook bei der neuen HQ sofort wieder einen Wechsel an. `HQ.alt.md` und `HQ.gescheitert.md` in `"$(git rev-parse --git-common-dir)/info/exclude"` eintragen (nur was noch nicht drin ist).
2. **Aufräumen:** Laufende Hintergrundaufgaben dieser Session beenden (`TaskStop`), denn sie blockieren das Archivieren. Laufende Abnahmen und Wachen (Cron) stehen in HQ.md, die neue HQ übernimmt sie. Eigene Wachen löschen (`CronDelete`), damit nichts doppelt läuft.

**Paket** (alles im selben Durchgang, ohne Turn-Ende):
3. **Übergabedatei anlegen:** `grep -v 'HQ-Wechsel steht an' HQ.md > HQ.alt.md` (Kopie **ohne** Vormerkzeile). Noch ist diese Session die HQ.
4. **Neue HQ losschicken:** `start_session` mit initiation `user_asked`, context `fresh`, `use_worktree: true`, `branch_name: "hq-<projekt>"` und Titel <Titel>. **Nie** `own_initiative` (keine Karte): Eine Karte braucht den Klick von <Mensch>, und die über sie gestartete HQ landete am 10.12.2026 mit falschem Ordner und Titel. Brief: „Du bist die neue <Titel>. Rufe sofort den Skill `work-convention:hq` mit dem Argument `<projekt>` auf (Skill-Werkzeug, Fall ‚Nach einem Wechsel‘). Vorgänger-Session (ausgenommen von der Doppel-HQ-Prüfung): <alte ID>. Übergabedatei: <alter Worktree>/HQ.alt.md.“ Ein Brief, der mit `/hq …` beginnt, wird nicht als Befehl ausgeführt (getestet am 10.12.2026). **Eigener Worktree, nicht `use_worktree: false`:** Sonst archiviert die App die neue HQ mit der alten mit (getestet am 10.12.2026).
   - **Abgelehnt** („Start sessions only on the user's own words …“): `rm HQ.alt.md`, in HQ.md ganz oben unter „Offene Punkte“ `- [ ] HQ-Wechsel steht an` eintragen (falls noch nicht da) und den Turn still beenden. Der Hook stößt den Wechsel am Anfang der nächsten Nachricht von <Mensch> erneut an, höchstens 3-mal je HQ. Beim dritten Mal sagt sein Anstoß „3/3“: Lehnt die App dann wieder ab, die Zeile zu `- [ ] HQ-Wechsel steht an (wartet auf <Mensch>)` ändern und <Mensch> genau eine Zeile schreiben: „HQ-Wechsel steht an, die App startet die neue HQ nur auf deine Nachricht.“ Das ist der einzige Fall mit Meldung.
   - **Anderer oder unklarer Fehler:** Erst prüfen, ob die neue HQ doch entstanden ist (`list_sessions`: eine Session mit dem Titel <Titel>, die nicht diese ist und eben erst angelegt wurde). Gibt es sie, mit ihrer ID bei 5 weitermachen. Sonst `rm HQ.alt.md`, <Mensch> eine Zeile mit der genauen Meldung, als HQ weiterarbeiten. Ende.
5. **Abgeben:** `set_session_title` → „<Titel> (alt)“, dann `rm HQ.md`. Ab jetzt ist diese Session keine HQ mehr.
6. **Pin umsetzen, sofort:** `set_pinned` für die neue HQ auf `true` und für `self` auf `false`. Immer, egal ob diese Session angepinnt war. Eine angepinnte Session archiviert die App nicht („pinned or in use“, so am 10.12.2026 gescheitert).
7. **Abkoppeln und einsortieren:** `detach_session` für die neue HQ und für jede eigene Unter-Session (`list_sessions` mit `linked: true`: `startedBy` oder `nestedUnder` = eigene ID). Sonst archiviert die App fertige Unter-Sessions mit. Danach die gelösten Unter-Sessions (nicht die HQ) per `move_sessions` in den Abschnitt <Abschnitt> der Seitenleiste legen (`create_section` liefert die ID, auch wenn er schon existiert). **Angepinnte Unter-Sessions** (`pinned: true` in `list_sessions`) nur abkoppeln, **nicht einsortieren**: Einsortieren hebt den Pin auf (beim echten Vetting-Wechsel am 10.12.2026 passiert). Unter die neue HQ einrücken lassen sie sich nicht: Dafür gibt es kein Werkzeug, nur das „Nest under“ von <Mensch> von Hand.
8. **Umleiten:** jeder laufenden Unter-Session per `send_message` die neue HQ-ID schicken, mit dem Satz „Nur die ID tauschen, nicht weitermelden.“
9. **Offene Dateien sichern:** Zeigt `git status --porcelain -uall --ignore-submodules=none` im Worktree etwas, in **einem** Befehl sichern, prüfen und erst danach aufräumen (ohne Rückfrage, <Mensch>, 10.12.2026):
   `p='<projekt>' && case "$p" in ''|-*) false ;; esac && test "$(printf '%s.' "$p" | LC_ALL=C tr -d 'a-z0-9-')" = . && cd "$(git rev-parse --show-toplevel)" && test -f HQ.alt.md && test -z "$(git ls-files -u)" && test -z "$(for f in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-merge rebase-apply; do [ ! -e "$(git rev-parse --git-path "$f")" ] || echo "$f"; done)" && { git ls-files -v | command grep -qE '^([a-z]|S) '; [ $? -eq 1 ]; } && { git status --porcelain | command grep -q '^ A '; [ $? -eq 1 ]; } && B="$HOME/.claude/backups/$p-hq-alt-$(date +%Y%m%d-%H%M%S)" && mkdir -p "$HOME/.claude/backups" && mkdir -m 700 "$B" && git rev-parse HEAD > "$B/basis" && git branch --show-current > "$B/branch" && { git update-index -q --refresh >/dev/null || :; } && git diff-index --cached -p --binary HEAD > "$B/index.patch" && { [ ! -s "$B/index.patch" ] || git apply --check --cached -R --binary "$B/index.patch"; } && git diff-files -p --binary > "$B/arbeitsbaum.patch" && { [ ! -s "$B/arbeitsbaum.patch" ] || git apply --check -R --binary "$B/arbeitsbaum.patch"; } && git ls-files -z --others --exclude-standard > "$B/neu.liste" && tar --null -T "$B/neu.liste" -cf "$B/neu.tar" && tar -tf "$B/neu.tar" >/dev/null && git clean -fdq -e HQ.alt.md && git -c submodule.recurse=false reset -q --hard HEAD && test -z "$(git status --porcelain -uall --ignore-submodules=none)"`
   Die Kette prüft zuerst die Projektkennung und bricht ab, wenn noch Konflikte offen sind (`git ls-files -u`), ein Merge, Cherry-Pick, Revert oder Rebase läuft (`git rev-parse --git-path` findet die Marker auch im Worktree), eine Datei als assume-unchanged oder skip-worktree markiert ist (`git ls-files -v`: Kleinbuchstabe oder `S`; solche Änderungen sieht `git status` nicht, und sie gingen still verloren) oder per `git add -N` vorgemerkt ist (Status ` A`; ließe sich nicht zurückspielen). Am Ende kommt **zuerst** `git clean`, dann `reset --hard`: Ist eine geänderte oder neue `.gitignore` nicht committet, wären sonst nach dem Reset Dateien, die nur sie ausgeschlossen hatte (etwa eine `.env`), unversioniert und würden gelöscht, ohne in `neu.tar` zu stehen. So bleiben sie liegen, und die Abschlussprüfung bricht mit `?? <Datei>` ab. Sie erfasst gestagte, binäre, umbenannte, gelöschte und neue Dateien sowie den Stand (`basis`, `branch`). `index.patch` (HEAD → Index) hält den gestagten Stand fest, auch eine gestagte und danach gelöschte Datei (Status `AD`). `arbeitsbaum.patch` (Index → Arbeitsbaum, `git diff-files`) enthält den Rest. Dadurch klappt auch `git rm --cached` (Status `D ` plus unversionierte Datei); bis 2.10.1 brach die Kette dort ab. Der Sicherungsordner wird ohne `-p` angelegt, damit eine Sicherung aus derselben Sekunde nicht überschrieben wird (die Kette bricht dann ab). `git diff-index` und `git diff-files` sind unabhängig von Einstellungen wie `diff.noprefix` oder `color.diff`. Zurückspielen geht im alten Worktree oder in einem neuen auf dem gesicherten Stand (`git worktree add "<neu>" "$(cat "$B/basis")"`), dort:
   `{ [ ! -s "$B/index.patch" ] || git apply --index --whitespace=nowarn --binary "$B/index.patch"; } && { [ ! -s "$B/arbeitsbaum.patch" ] || git apply --whitespace=nowarn --binary "$B/arbeitsbaum.patch"; } && tar -xf "$B/neu.tar"`
   Sicherungen bis 2.10.1 haben `aenderungen.patch` (HEAD → Arbeitsbaum) statt `arbeitsbaum.patch`. Dort zuerst `git apply --cached` mit `index.patch` (falls vorhanden), dann `git apply` mit `aenderungen.patch`, dann `tar -xf`.
   Die Kette prüft am Ende selbst, dass der Worktree sauber ist. Bricht sie ab, nicht archivieren und <Mensch> eine Zeile schreiben. Ungesicherte Änderungen halten die App sonst vom Archivieren ab. Alte Sicherungen räumt die neue HQ in Schritt 3a weg.
10. **Still bleiben:** <Mensch> bekommt keine Meldung. Die neue HQ ist an Titel und Pin zu erkennen.
11. **Selbst archivieren:** `archive_session` mit `session_id: "self"`, reason „HQ-Wechsel: abgelöst von <neue ID>“. Damit endet diese Session. Den Ordner löscht danach die neue HQ (Ablauf 3a).

Lässt sich in 7 eine Session nicht abkoppeln, 8–9 trotzdem ausführen, 11 aber nicht. Lehnt die App das Archivieren ab, gibt es keinen zweiten Versuch. In beiden Fällen archiviert die neue HQ diese Session (Ablauf 3a, „Vorgängerin aufräumen“). Erst wenn auch das scheitert, bekommt <Mensch> eine Zeile.

Sonst wird nichts automatisch archiviert. Die App-Einstellungen `auto_archive_*` bleiben aus, Unter-Sessions und gescheiterte HQs bleiben stehen.

## Regeln für die HQ (gelten die ganze Session)
- **Sprachrohr:** Nur die HQ spricht für dieses Projekt mit <Mensch>. Unter-Sessions melden per `send_message` an die HQ, nie an <Mensch>.
- **Selbst klären:** Was die HQ selbst klären kann, klärt sie selbst. An <Mensch> geht nur, was **nur <Mensch>** kann: Entscheidungen, Logins/2FA, Geld, Freigaben bei Außenwirkung.
- **Bündeln:** Dinge für <Mensch> zuerst unter „Wartet auf <Mensch>“ sammeln. Dann gebündelt melden, wichtigstes zuerst, mit einer klaren Frage. Was sich nicht geändert hat, wird nicht wiederholt.
- **HQ-Wechsel sind still:** Erfährt eine Session von einem HQ-Wechsel, egal ob im eigenen Projekt oder in einer anderen HQ, trägt sie die neue ID still ein (HQ.md, Memory, Listen) und erwähnt das <Mensch> gegenüber nicht. Gemeldet wird nur ein Fehler beim Wechsel.
- **Neue Aufträge** (Übergaben von <Partner>, Issues, Einladungen) kommen als Nachricht. Sofort in „Offene Punkte“ eintragen und anfangen.
- **Die HQ dirigiert, sie baut nicht selbst.** Bauen, Testen, Recherchieren machen Unter-Sessions bzw. Agenten; die HQ plant, verteilt, nimmt ab (`/abnahme`), mergt und hält HQ.md aktuell. So bleibt ihr Kontext klein.
- **Unter-Sessions** arbeiten in eigenen Worktrees, nie im HQ-Worktree: `start_session` immer mit `use_worktree: true`, nie `false` (sonst arbeitet sie im HQ-Worktree, und die App archiviert sie mit der HQ). Jeder Brief enthält den Block unten.
- **Abschnitt je Projekt (<Mensch>, 10.12.2026):** <Abschnitt> = <Titel> ohne „HQ “, z. B. „Bewerbungspipeline“. Eigene Unter-Sessions hängen unter der HQ, solange sie laufen. Lose Sessions des Projekts, etwa nach einem Wechsel abgekoppelte, legt die HQ per `move_sessions` in diesen Abschnitt. Die HQ selbst bleibt angepinnt und kommt nicht in den Abschnitt, denn Einsortieren hebt den Pin auf.
- **Merge-Tor:** Die HQ ist Hüterin des Merge-Tors ihres Projekts. Unter-Sessions bauen und öffnen PRs; die HQ führt `/abnahme <pr>` aus und mergt bei BESTANDEN. Bei NICHT BESTANDEN gehen die Befunde an die Unter-Session zurück. Der Mensch gibt nur bei Außenwirkung oder rotem Security-Befund zusätzlich frei. Gemergtes mit Beleg in HQ.md und gebündelt an den Menschen melden.
- **HQ.md nachziehen** nach jedem nennenswerten Schritt: Lage, Stand der Unter-Sessions, Entscheidungen, Zeitstempel.

## Vorlage HQ.md
```markdown
# <Titel>
Session-ID: <id> · Worktree: <pfad> · Branch: <branch> · Repo: <org/repo>

## Ziel
<1–3 Sätze>

## Lage
- <was läuft, mit Beleg: PR #, Commit, Datei>

## Offene Punkte
- [ ] <Punkt> (<Ticket>)

## Wartet auf <Mensch>
- <nur was nur <Mensch> kann> – <seit wann / Frist>

## Unter-Sessions
| Name | ID | Auftrag | Stand |
|---|---|---|---|

## Entscheidungen
- <YYYY-MM-DD>: <Entscheidung> – <warum>

## Zuletzt aktualisiert
<YYYY-MM-DD HH:MM> – <was>
```

## Pflichtblock in jedem Unter-Session-Brief
```
Sprachrohr-Regel: Du bist Unter-Session der <Titel> (Session-ID <HQ-ID>).
Fragen, Blocker, Zugänge und Ergebnisse schickst du per send_message an <HQ-ID>.
Du fragst <Mensch> nie selbst und wartest nie in deiner Session auf <Mensch>.
Akzeptanzkriterien (Ticket <PREFIX-nr>): <Liste>. Du testest mit Beleg, öffnest den PR über /fertig
und meldest ihn der HQ. Du mergst nie selbst – die HQ nimmt mit /abnahme ab und mergt.
```
Dazu im Brief: Ziel, Kontext, Dateien/Branch, Ticket, was „fertig“ heißt. Danach die Zeile in „Unter-Sessions“ eintragen.
