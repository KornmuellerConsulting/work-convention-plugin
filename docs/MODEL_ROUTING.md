# Model-Routing

Seit v1.3.0 hat **jeder** Subagent im Plugin ein explizites `model:` im Frontmatter,
dazu eine Denkstufe `effort:`. Stand v3.2.0: 11 Agents; Haiku haben nur `runner` und `scout`
(mechanisch, ohne Urteil).

## Warum das nötig war

Ohne `model:` gilt `inherit` — der Subagent läuft auf dem Hauptmodell. Bis v1.2.4
hatte keiner der sechs Agents einen Pin. Bei Opus als Hauptmodell hieß das: jeder
Drift-Check des Reviewers (angestoßen alle 30 Minuten via `userprompt-reviewer-trigger.sh`)
und jede Websuche des Researchers lief auf Opus. Genau die zwei Agents, die am
häufigsten und am lese-lastigsten arbeiten, waren am teuersten. (Den 30-Minuten-Anstoß
gibt es seit v2.0 nicht mehr, siehe `reviewer` unten.)

Der Pin kostet zur Laufzeit nichts und verteilt sich über `claude plugin update`
automatisch auf alle Apps und alle Maschinen — die Agents liegen im Plugin, nicht
in den Apps.

## Die Tabelle

| Agent | Modell | Effort | Rationale |
|---|---|---|---|
| `solver` | `opus` | xhigh | Layer-2-Eskalation nach 3+ Fails. Härtestes Denken im System — wird nie runtergestuft. |
| `deployer` | `opus` | high | Production-Deploys. Läuft selten und kurz, ein Downgrade spart kaum Tokens, riskiert aber viel. |
| `builder` | `sonnet` | high | Implementiert ein Ticket mit definierten Acceptance-Criteria. Hohes Effort gleicht die Denkarbeit aus. |
| `debugger` | `sonnet` | high | Repro, Isolation und Bisect sind mechanisch; die Root-Cause-Hypothese braucht Effort, nicht das größte Modell. |
| `researcher` | `sonnet` | medium | Lese-lastigster Agent. Viele Quellen sichten und zu einer Tradeoff-Tabelle kondensieren ist Zusammenfassung, nicht Erfindung. |
| `reviewer` | `sonnet` | Standard | Drift-Detection auf Abruf. Nur lesend (`Read, Grep, Glob`), `maxTurns: 20`. (v3.0) |
| `tester` | `sonnet` | high | Ende-zu-Ende mit Beleg (Playwright, Maestro, Bruno). Viel Ausführen, wenig Urteil – Sonnet reicht, Effort hoch für saubere Repros. (v2.2) |
| `runner` | `haiku` | low | Führt einen vorgegebenen Befehl aus und meldet Exit-Code, Dauer, Zähler, Fehlerzeilen und Logpfad. Ohne Urteil, ohne Edit/Write, `maxTurns: 8`. (v3.2.0, v4 P1) |
| `scout` | `haiku` | low | Liefert Fundstellen (`pfad:zeile`) für breite Suchen. Ohne Urteil, nur `Read, Glob, Grep`, `maxTurns: 12`. (v3.2.0, v4 P1) |
| `abnahme` | `opus` | high | Prüfauftrag des GitHub-Merge-Tors; lokal nur in Repos ohne Workflow. Nur lesend, `maxTurns: 25`. Im Workflow: Opus/high für Code und Tor (hooks/, scripts/, .github/, agents/), Sonnet/medium nur für reine Doku- und Skill-Texte. (v3.0) |
| `security-reviewer` | `opus` | xhigh | Security-Durchgang im Merge-Tor (jede Code-Änderung, auch auf GitHub Opus/xhigh) und lokaler Vorprüfer vor dem Push bei Außenwirkung. Prüftiefe bleibt bewusst hoch (PLUGIN-028). Nur lesend, `maxTurns: 30` (wie `--max-turns 30` im Workflow; xhigh liest lokal Diff, Belege und mitgegebene Ausgaben). (v3.0) |

## Sollwerte, Rollen und Wachen (v3.2.0, v4 P1)

Der Spar-Umbau (Spec „Work-Plugin v4“) trennt Planen und Bauen: Opus plant und prüft, Sonnet baut, Haiku führt mechanisch aus.

### Globale Sollwerte (`~/.claude/settings.json`)

| Einstellung | Soll | Warum |
|---|---|---|
| `"model"` | `"opusplan"` | vereinbart seit v3.4.2 (PLUGIN-049): Opus nur dort, wo es gebraucht wird – im Plan-Modus (neue Aufgaben, Architektur, knifflige Fehler); alles andere läuft auf Sonnet. `"sonnet"` bleibt zulässig, `"opus"` und ein fehlender Wert warnen |
| `"effortLevel"` | `"high"` | wie bisher |
| `"env": {"CLAUDE_CODE_SUBAGENT_MODEL": "sonnet"}` | `sonnet` | Subagenten ohne eigenen Pin laufen auf Sonnet statt auf dem Hauptmodell |
| `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` | **nicht gesetzt** | würde den Pin der Opus-Prüfer (`abnahme`, `security-reviewer`, `solver`, `deployer`) überstimmen |
| `CLAUDE_CODE_EFFORT_LEVEL` | **nicht gesetzt** | würde `xhigh` der Prüfer überstimmen |

Ein Plugin kann Hauptmodell und Aufwand nicht vorgeben (Plugin-`settings.json` kennt nur `agent` und `subagentStatusLine`). `healthcheck.sh` sagt nur, was gesetzt sein soll, und warnt bei Abweichung; die Datei ändert nur der Mensch. **Warum `opusplan`:** In der Woche 15.–21.12. entfielen 75 % der Kosten auf Opus, die HQs allein auf 38 %. `opusplan` nutzt Opus im Plan-Modus und Sonnet beim Ausführen und spart so Opus-Kosten ohne Qualitätsverlust beim Planen; es gilt für Justin und Patrick gleich. Unverändert bleiben die Pins der Prüfer (`abnahme`, `security-reviewer`, `solver`, `deployer` = Opus) und des `builder` (Sonnet); Bau-Sessions und HQs bekommen ihr Modell weiter ausdrücklich (`start_session`, `set_session_model`), nicht über `opusplan`. Chat bleibt Opus/mittel (Modellmenü der App). Fable nur gezielt per `/model` in Chat-Sessions, nicht in HQs und Bau-Sessions.

### Rollen-Register und Rollen-Wache

- **HQ:** `/hq` stellt die Session mit `set_session_model("opus")` um und schreibt `.claude/state/rolle` (Write-Werkzeug) mit `rolle=hq`, `modell=opus`, `klasse=normal`.
- **Bau-Session:** Die HQ startet sie immer mit `start_session(model: "claude-sonnet-5-5")`. Die Session schreibt zuerst `rolle=bau`, `modell=sonnet`, `klasse=<normal|kritisch>`, `ticket=<ID>`.
- **Wache:** `guards.sh` (Bash, Edit, Write) liest die Rolle-Datei (`.cwd` der Hook-Eingabe, aufwärts bis zur Wurzel des Arbeitsbaums) und das Ist-Modell live aus `transcript_path` (`message.model` der letzten Assistenten-Antwort). Das Ist-Modell wird **nicht** per Hook-Ereignis nachgetragen: Es gibt kein gültiges Wechsel-Ereignis in `hooks.json` (siehe CLAUDE.md), und der Transkript-Wert ist ohnehin der wahre.
- **Schalter** `rollen_wache` (userConfig): `warn` (Standard) meldet einmal je Session und Abweichung, `block` verweigert Bash, Edit und Write, `aus` schaltet Rollen-Wache **und** Pfad-Wache ab (Rückweg auf v3.1.0).
- **Frei bleibt:** Sessions ohne Rolle-Datei (Bestands-Sessions), unbekanntes Ist-Modell (noch keine Antwort, kein Transkript) und das Schreiben der Rolle-Datei selbst.
- **Verboten in HQs und Bau-Sessions:** `/model`. Es stellt den globalen Standard zurück und taucht in der Rollen-Wache als Abweichung auf.

### Wache für kritische Pfade (nur `rolle=bau`)

Kritisch (ERE auf den Pfad relativ zum Projekt): `\.sql$`, `(^|/)migrations?/`, `^\.github/`, `^plugins/work-convention/hooks/`, `^plugins/work-convention/agents/(abnahme|security-reviewer|solver|deployer)\.md$`, dazu die kommagetrennten ERE aus der userConfig `kritische_pfade` (kein Komma innerhalb einer ERE).

- Die HQ (Opus) schreibt vorab die Tests und das Manifest `.opus-tests/<ticket>.sha256` im Format von `sha256sum` (Pfade relativ zum Projekt) und liefert sie im Branch.
- Edit/Write auf einen kritischen Pfad: ohne gültiges Manifest des Tickets (Datei da, nicht leer, jeder Hash stimmt) verweigert. Stimmt ein Hash nicht mehr, ist das Manifest ungültig und alles Kritische wieder gesperrt.
- Edit/Write auf eine im Manifest gelistete Datei oder auf `.opus-tests/*` verweigert. Bash, das eine gelistete Datei oder `.opus-tests/` schreibend anfasst (`>`, `>>`, `sed -i`, `tee`, `mv`, `cp`, `rm`, `truncate`), verweigert; nur lesen (`cat`, `grep`) bleibt frei. **Leitplanke, keine Garantie:** Den Rest fängt der Diff-Check `vor-tor.sh` (v4 P5) und das Merge-Tor.
- `rolle=hq` ist frei (die HQ legt die Tests an).
- Die Pfad-Wache kennt nur `rolle=bau`; sie wirkt bei `warn` und `block` gleich hart (die Rolle-Datei ist der ausdrückliche Wunsch nach der Wache).

### Kanarien-Protokoll für Sonnet

Es gibt **keinen Opus-Schattenprüfer** mehr (v4 P5): Das Merge-Tor mit seinen Opus-Prüfern prüft jedes Ticket ohnehin unabhängig, ein zweiter Prüfer vor der Übernahme entfällt. Gemessen wird stattdessen am Tor selbst. Über die ersten **15** Sonnet-Tickets zählt die HQ je Ticket in HQ.md, wie viele **rote Tor-Runden** es gab (Läufe des Merge-Tors mit rotem `abnahme`; ein Abbruch durch Rate-Limit oder Zeitlimit und seine automatische Wiederholung zählen nicht; bei einem Sammel-PR zählt eine rote Runde für jedes Ticket, das der Befund betrifft). Übergang: Die ersten **5** Sonnet-Tickets prüft vor der Übernahme zusätzlich ein **frischer Opus-Schattenprüfer** – das galt bis v4 und entfällt.

| Größe | Beobachtung | Schwelle über die ersten 15 Tickets (HQ, 15.12.) |
|---|---|---|
| Rote Tor-Runden je Sonnet-Ticket | Zahl | höchstens 8 von 15 Tickets mit mindestens einer roten Runde (Opus-Vergleich P0/v3: etwa jeder zweite PR), Median höchstens 1 |
| Nachbesserungs-Commits nach dem ersten Push | Zahl | Median höchstens 2 |
| Solver-Einsätze (Solver-Rate) | ja/nein | höchstens 3 von 15 |
| Reverts und Hotfixes | Zahl | höchstens 1 in Summe |
| Fehler nach dem Übernehmen | Zahl | höchstens 1 in Summe, keiner auf einem kritischen Pfad |
| Abgeschwächte Tests (Assertions oder Mocks gegen das Kriterium geprüft) | ja/nein | 0 – schon einer stoppt |

Liegt eine Größe über ihrer Schwelle, baut Opus die betroffene Ticketart wieder selbst (kritische Pfade zuerst), bis die HQ die Ursache kennt. Ein abgeschwächter Test stoppt sofort, nicht erst nach 15 Tickets; ebenso ein Tor-Befund auf einem kritischen Pfad, der einen Fehler des Sonnet-Baus zeigt. **Prüfer werden nie herabgestuft.** Der Opus-Kostenanteil (Ziel < 40 %) und die Kanarien-Auswertung werden nach dem Merge über die ersten Tickets gemessen, nicht im PR. Die Kosten der Tor-Läufe zeigt der Healthcheck als „Tor-Kosten“ je Woche.

### Rückweg auf v3.1.0

`rollen_wache = aus` (Rolle-Datei wird ignoriert), die beiden Haiku-Agenten stören nicht (nur auf Aufruf), die globalen Sollwerte setzt und nimmt der Mensch selbst zurück. Vollständig: `claude plugin install work-convention@kornmueller-empire` auf 3.1.0 festlegen.

## Das Prinzip dahinter

Runtergestuft wird, was **häufig** läuft, **viel liest** und **wenig kaputtmachen**
kann. Auf Opus bleibt, was **Urteilsvermögen** braucht oder einen **großen
Blast-Radius** hat.

Das ist bewusst nicht „alles billig". `solver`, `deployer`, `abnahme` und `security-reviewer` stehen fest auf Opus, weil dort ein schlechteres Ergebnis teurer
ist als die gesparten Tokens. Token-Sparen geschieht über Delegation an Sonnet-Agents,
nicht über das schwächste Modell: Ein Agent, der nur noch auf Abruf läuft (`reviewer`
seit v2.0), spart auf Haiku kaum etwas.

## Advisor

Der Advisor ist eine zweite Meinung *innerhalb* eines Requests — kein Subagent.

Bei **Opus als Hauptmodell** ist ein Advisor auf `opus` redundant: Opus berät Opus.
Das kostet Tokens ohne Erkenntnisgewinn.

### Was v1.2.4 angerichtet hat

`session-start-advisor-default.sh` schrieb ungefragt `advisorModel: "opus"` in die
globale `~/.claude/settings.json` — auf jeder Maschine, auf der das Plugin
installiert war, ohne dass jemand danach gefragt hatte.

v1.3.0 dreht das um und räumt auf:

| | v1.2.4 | v1.3.0 |
|---|---|---|
| Variable fehlt | schreibt `opus` | schreibt nichts |
| `WORK_CONVENTION_ADVISOR_DEFAULT=sonnet` | schreibt `sonnet` | schreibt `sonnet` |
| Altlast in settings.json | bleibt liegen | wird einmalig entfernt |

### Die Migration

`session-start-advisor-cleanup.sh` entfernt `advisorModel` beim nächsten
Session-Start aus der globalen settings.json — mit Backup unter
`settings.json.pre-advisor-cleanup.bak` und einer sichtbaren Meldung.

Sie läuft **genau einmal pro Maschine**, gesichert über
`~/.claude/.work-convention-advisor-cleanup.done`. Das ist keine Vorsicht, sondern
Notwendigkeit: ohne Marker würde jeder Session-Start erneut löschen und damit ein
späteres, bewusstes `/advisor sonnet` jedes Mal wieder killen. Die Migration ist
ein Undo, keine Dauer-Durchsetzung.

Advisor danach wieder anschalten: `/advisor`. Die Migration kommt nicht zurück.

### Hart abschalten

```jsonc
// ~/.claude/settings.json — gewinnt gegen jedes gesetzte advisorModel
{ "env": { "CLAUDE_CODE_DISABLE_ADVISOR_TOOL": "1" } }
```

Nur nötig, wenn der Advisor auch nicht *versehentlich* wieder angehen soll.
**Nebenwirkung:** damit wird auch der `/advisor`-Command unverfügbar — du kannst
ihn dann nicht mehr eben zurückholen. Für den Normalfall reicht die Migration.

## Ändern

Modelle stehen im Frontmatter unter `plugins/work-convention/agents/*.md`:

```yaml
---
name: reviewer
description: ...
tools: Read, Bash, Grep, Glob
model: sonnet
effort: medium
---
```

Gültige `model:`-Werte: `opus`, `sonnet`, `haiku`, `fable`, `inherit` oder eine
volle Model-ID. Gültige `effort:`-Werte: `low`, `medium`, `high`, `xhigh`, `max`
oder eine ganze Zahl. Claude Code prüft `effort:` beim Laden und schreibt bei einem
ungültigen Wert ins Debug-Log (gemessen mit 2.1.332):

```
Plugin agent file …/agents/<name>.md has invalid effort '<wert>'. Valid options: low, medium, high, xhigh, max or an integer
```

Der Agent lädt trotzdem, der Fehler fällt ohne Blick ins Log also nicht auf. Deshalb
prüft der Lauf unter „Verifizieren“ auch diese Zeile.

Nach dem Ändern: committen, taggen, pushen, dann in jeder App
`claude plugin update work-convention@kornmueller-empire`.

Die Test-Suite (`hooks/tests/test-runner.sh`) failt, sobald ein Agent **ohne**
`model:` dazukommt — der Regress von v1.2.4 kann so nicht zurückkehren.

## Verifizieren

**Kurzweg (v3.2.0):** `scripts/routing-verifizieren.sh` zeigt alle Agenten mit Soll-Modell/-Effort gegen das Frontmatter und belegt Sessions aus dem Transkript. Der Healthcheck ruft die statische Prüfung mit auf.

```bash
bash scripts/routing-verifizieren.sh                      # Agenten gegen die Soll-Tabelle (ohne Modell)
bash scripts/routing-verifizieren.sh --live               # differenziell mit `claude --agent` (kostet Tokens)
bash scripts/routing-verifizieren.sh \
  --session HQ=opus=~/.claude/projects/<slug>/<hq-session>.jsonl \
  --session Bau=sonnet=~/.claude/projects/<slug>/<bau-session>.jsonl   # Modell-ID der letzten Antwort
```

Der Langweg unten bleibt der Beleg dafür, dass Claude Code die Pins auch *anwendet*.

Die Test-Suite prüft nur, dass `model:` **dasteht**. Ob Claude Code den Pin auch
*anwendet*, ist eine andere Frage — und `/agents` beantwortet sie nicht mehr, der
Wizard wurde entfernt (bestätigt in Claude Code 2.1.210).

Der Weg, der funktioniert: das Plugin per `--plugin-dir` aus dem lokalen Repo
laden, mit `--agent` einen bestimmten Subagent als Session-Agent fahren, und im
Debug-Log nachsehen, welches Modell die Requests tatsächlich benutzt haben. Das
geht **vor** Merge und Tag, ohne irgendwas zu installieren.

```bash
PLUGIN=~/Developer/KornmuellerConsulting/work-convention-plugin/plugins/work-convention
WORK=$(mktemp -d) && cd "$WORK"

for pair in reviewer:sonnet builder:sonnet debugger:sonnet tester:sonnet \
            researcher:sonnet runner:haiku scout:haiku abnahme:opus deployer:opus \
            security-reviewer:opus solver:opus; do
  a="${pair%%:*}"; want="${pair##*:}"
  claude --plugin-dir "$PLUGIN" --agent "$a" --debug-file "$WORK/m-$a.log" \
    -p "Antworte nur: OK" < /dev/null >/dev/null 2>&1
  got=$(grep -oE 'model=claude-[a-z0-9.-]+' "$WORK/m-$a.log" | head -1 | sed 's/model=//')
  bad=$(grep -c "invalid effort" "$WORK/m-$a.log")
  printf "%-18s %-7s %-22s invalid-effort=%s\n" "$a" "$want" "${got:-NICHT GEFUNDEN}" "$bad"
done
```

Form der Ausgabe (die Modell-IDs in der dritten Spalte hängen von der Claude-Code-Version
ab, deshalb hier als Platzhalter):

```
reviewer           sonnet  claude-sonnet-…        invalid-effort=0
builder            sonnet  claude-sonnet-…        invalid-effort=0
…
security-reviewer  opus    claude-opus-…          invalid-effort=0
solver             opus    claude-opus-…          invalid-effort=0
```

Der letzte echte Lauf mit Ausgabe steht im PR des jeweiligen Tickets (zuletzt
PLUGIN-028, v2.10.3, mit Opus als Hauptmodell: alle Sonnet-Agents auf Sonnet, alle
Opus-Agents auf Opus, kein `invalid effort`).

Der Test ist bewusst **differenziell**: mehrere Agents mit unterschiedlichen Pins
in einem Durchlauf. Landen alle auf demselben Modell, werden die Pins ignoriert —
ein einzelner Agent allein beweist nichts, weil man den gemessenen Wert nicht vom
Default unterscheiden kann.

Im selben Log stehen zwei weitere Antworten:

```bash
grep -iE "registered.*hook|loaded .* agents from plugin work-convention" "$WORK/m-reviewer.log"
# Registered <n> hooks from <m> plugins   (n und m hängen von allen installierten Plugins ab)
# Loaded 11 agents from plugin work-convention default directory
```

Das ist zugleich der Hook-Loader-Check aus der CLAUDE.md. Steht dort `0`, ist ein
invalides Event in der `hooks.json` — dann ist das gesamte Hook-System tot, nicht
nur der eine Hook.

> **Achtung, echte Nebenwirkungen.** Das ist eine vollwertige Claude-Code-Session:
> die SessionStart-Hooks des Plugins feuern gegen deine **echte** globale
> `~/.claude/settings.json`. Genau so hat der Advisor-Cleanup bei der v1.3.0-
> Verifikation seine einmalige Migration ausgelöst. Vorher sichern:
>
> ```bash
> cp ~/.claude/settings.json /tmp/settings.PRE-TEST
> ```
>
> Und `cd` in ein Wegwerf-Verzeichnis, nicht in eine App — sonst schreiben die
> Hooks in deren `.claude/state/`.

> **Schlimmer noch: das Rezept kann eine Einmal-Migration verbrennen.**
>
> Genau das ist bei der v1.3.0-Verifikation passiert. Ablauf:
>
> 1. Das Rezept lädt die **neue** Version per `--plugin-dir`. Deren
>    `session-start-advisor-cleanup.sh` läuft, entfernt `advisorModel` und setzt
>    seinen Marker.
> 2. Installiert ist aber noch die **alte** Version. Deren Setter schreibt
>    `advisorModel` beim nächsten Session-Start ungefragt wieder rein.
> 3. Nach dem echten `claude plugin update` sieht die Migration ihren Marker,
>    überspringt sich — und die Altlast bleibt für immer liegen.
>
> Die Migration hat also stattgefunden, ohne etwas zu bewirken. Und weil sie sich
> selbst als erledigt markiert hat, holt sie es nie nach. Symptom: nach dem
> Update ist alles „grün", aber der Wert steht noch da.
>
> **Gegenmittel:** vor dem echten Update den Marker löschen, den der Testlauf
> gesetzt hat.
>
> ```bash
> rm -f ~/.claude/.work-convention-advisor-cleanup.done
> ```
>
> **Als Regel:** Wer per `--plugin-dir` eine Version testet, die Einmal-
> Migrationen mitbringt, muss deren Marker danach aufräumen. Sonst laufen sie
> im Testlauf leer und nie wieder. Beim Bauen künftiger Migrationen mitdenken —
> das Marker-Pattern ist richtig, aber es verträgt sich schlecht mit einem
> Vorab-Test gegen eine ältere Installation.
