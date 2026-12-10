---
name: hq
description: "HQ-Session für ein Projekt einrichten, fortsetzen oder an eine frische HQ übergeben (/hq <projekt> [wechsel]). Legt HQ.md im HQ-Worktree an oder liest sie, setzt den Session-Namen „HQ <Projekt>“ und die Sprachrohr-Regeln."
argument-hint: "<projekt> [wechsel]"
disable-model-invocation: true
---

# /hq $ARGUMENTS

Projekt = erstes Wort von `$ARGUMENTS`. Fehlt es: einmal fragen, welches Projekt. Steht danach `wechsel`: direkt zum Abschnitt **Wechsel** unten.

## Harte Regeln
- Pro Projekt genau **eine** HQ. Die Liste der HQs steht in `~/.claude/CLAUDE.md`. Neue HQ nur nach Justins Ja.
- Die HQ arbeitet in ihrem festen Worktree `hq-<projekt>`. Der Haupt-Checkout bleibt frei.
- Den Bypass-Modus stellt Justin selbst ein. Nie selbst Rechte oder Modus ändern.
- HQ.md wird nicht committet.

## Ablauf
1. **Doppelte HQ ausschließen:** `list_sessions` → gibt es schon eine Session „HQ <Projekt>“, die nicht diese ist? Ausgenommen sind Sessions mit „(alt)“ im Titel und die im eigenen Brief genannte Vorgänger-ID (Wechsel). Gibt es dann noch eine: stoppen und Justin ID + letzte Aktivität nennen. Nichts anlegen.
2. **Worktree finden:** im Projekt-Repo `git worktree list | grep -i "hq-<projekt>"`.
   - Diese Session ist schon dort → weiter.
   - Worktree da, aber diese Session woanders → Justin sagen, die HQ-Session dort zu öffnen. Stopp.
   - Kein Worktree → `EnterWorktree` mit Name `hq-<projekt>`.
3. **Identität:** `get_session` mit `self` → eigene Session-ID merken. `set_session_title` → „HQ <Projekt>“.
4. **HQ.md** im Worktree-Root:
   - Gibt es sie: Der Hook `hq-anker` hat sie beim Start schon geladen – nicht neu lesen, kein `/lagebild`, nicht das ganze Memory durchgehen. Nur prüfen, ob seit „Zuletzt aktualisiert“ neue PRs/Übergaben kamen (`gh pr list`, Nachrichten). Dann Justin in höchstens 6 Zeilen: Lage, „Wartet auf Justin“, nächster Schritt.
   - Gibt es sie nicht: aus der Vorlage unten anlegen. Danach `echo HQ.md >> "$(git rev-parse --git-common-dir)/info/exclude"` (nur wenn noch nicht drin). Ziel bei Justin erfragen, falls es nicht klar ist.
5. Offene Punkte sofort angehen (Jetzt statt später).

## Wechsel (frische HQ statt vollem Kontext)
Auslöser: Hinweis des Hooks `hq-kontext` (ca. 60 % Kontext) oder `/hq <projekt> wechsel`.
1. **HQ.md vollständig aktualisieren:** Lage, offene Punkte, „Wartet auf Justin“, alle Unter-Sessions mit ID/Auftrag/Stand, laufende Abnahmen, nächste Schritte, Zeitstempel. Die neue HQ kennt nur HQ.md.
2. **Diese Session zuerst stilllegen:** `set_session_title` → „HQ <Projekt> (alt)“ – **vor** dem Start der neuen, sonst hält die neue HQ sie für eine Doppel-HQ und bricht ab.
3. **Frische HQ starten:** `start_session` (context `fresh`, im selben HQ-Worktree: `cwd` = Worktree-Pfad, `use_worktree: false`), Titel „HQ <Projekt>“, Brief: „Du bist die neue HQ <Projekt>. Führe `/hq <projekt>` aus; HQ.md ist dein vollständiger Stand. Vorgänger-Session (ausgenommen von der Doppel-HQ-Prüfung): <alte ID>.“
4. **Übergabe melden:** jeder laufenden Unter-Session per `send_message` die neue HQ-ID schicken. Justin in einer Zeile mit Link auf die neue HQ informieren.
5. **Keine weitere Arbeit** in dieser Session. Archivieren nur auf Justins ausdrückliches Wort (kein Auto-Archiv). Scheitert der Start der neuen HQ: Titel zurück auf „HQ <Projekt>“ und Justin Bescheid geben.

## Regeln für die HQ (gelten die ganze Session)
- **Sprachrohr:** Nur die HQ spricht für dieses Projekt mit Justin. Unter-Sessions melden per `send_message` an die HQ, nie an Justin.
- **Selbst klären:** Was die HQ selbst klären kann, klärt sie selbst. An Justin geht nur, was **nur er** kann: Entscheidungen, Logins/2FA, Geld, Freigaben bei Außenwirkung.
- **Bündeln:** Justin-Dinge zuerst unter „Wartet auf Justin“ sammeln. Dann gebündelt melden, wichtigstes zuerst, mit einer klaren Frage.
- **Neue Aufträge** (Patricks Übergaben, Issues, Einladungen) kommen als Nachricht. Sofort in „Offene Punkte“ eintragen und anfangen.
- **Die HQ dirigiert, sie baut nicht selbst.** Bauen, Testen, Recherchieren machen Unter-Sessions bzw. Agenten; die HQ plant, verteilt, nimmt ab (`/abnahme`), mergt und hält HQ.md aktuell. So bleibt ihr Kontext klein.
- **Unter-Sessions** arbeiten in eigenen Worktrees, nie im HQ-Worktree. Jeder Brief enthält den Block unten.
- **Merge-Tor:** Die HQ ist Hüterin des Merge-Tors ihres Projekts. Unter-Sessions bauen und öffnen PRs; die HQ führt `/abnahme <pr>` aus und mergt bei BESTANDEN. Bei NICHT BESTANDEN gehen die Befunde an die Unter-Session zurück. Der Mensch gibt nur bei Außenwirkung oder rotem Security-Befund zusätzlich frei. Gemergtes mit Beleg in HQ.md und gebündelt an den Menschen melden.
- **HQ.md nachziehen** nach jedem nennenswerten Schritt: Lage, Stand der Unter-Sessions, Entscheidungen, Zeitstempel.

## Vorlage HQ.md
```markdown
# HQ <Projekt>
Session-ID: <id> · Worktree: <pfad> · Repo: <org/repo>

## Ziel
<1–3 Sätze>

## Lage
- <was läuft, mit Beleg: PR #, Commit, Datei>

## Offene Punkte
- [ ] <Punkt> (<Ticket>)

## Wartet auf Justin
- <nur was nur Justin kann> – <seit wann / Frist>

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
Sprachrohr-Regel: Du bist Unter-Session der HQ <Projekt> (Session-ID <HQ-ID>).
Fragen, Blocker, Zugänge und Ergebnisse schickst du per send_message an <HQ-ID>.
Du fragst Justin nie selbst und wartest nie in deiner Session auf ihn.
Akzeptanzkriterien (Ticket <PREFIX-nr>): <Liste>. Du testest mit Beleg, öffnest den PR über /fertig
und meldest ihn der HQ. Du mergst nie selbst – die HQ nimmt mit /abnahme ab und mergt.
```
Dazu im Brief: Ziel, Kontext, Dateien/Branch, Ticket, was „fertig“ heißt. Danach die Zeile in „Unter-Sessions“ eintragen.
