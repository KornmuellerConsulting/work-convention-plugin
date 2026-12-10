---
name: hq
description: "HQ-Session für ein Projekt einrichten oder fortsetzen (/hq <projekt>). Legt HQ.md im HQ-Worktree an oder liest sie, setzt den Session-Namen „HQ <Projekt>“ und die Sprachrohr-Regeln."
argument-hint: "<projekt>"
disable-model-invocation: true
---

# /hq $ARGUMENTS

Projekt = `$ARGUMENTS`. Fehlt es: einmal fragen, welches Projekt.

## Harte Regeln
- Pro Projekt genau **eine** HQ. Die Liste der HQs steht in `~/.claude/CLAUDE.md`. Neue HQ nur nach Justins Ja.
- Die HQ arbeitet in ihrem festen Worktree `hq-<projekt>`. Der Haupt-Checkout bleibt frei.
- Den Bypass-Modus stellt Justin selbst ein. Nie selbst Rechte oder Modus ändern.
- HQ.md wird nicht committet.

## Ablauf
1. **Doppelte HQ ausschließen:** `list_sessions` → gibt es schon eine Session „HQ <Projekt>“, die nicht diese ist? Dann stoppen und Justin ID + letzte Aktivität nennen. Nichts anlegen.
2. **Worktree finden:** im Projekt-Repo `git worktree list | grep -i "hq-<projekt>"`.
   - Diese Session ist schon dort → weiter.
   - Worktree da, aber diese Session woanders → Justin sagen, die HQ-Session dort zu öffnen. Stopp.
   - Kein Worktree → `EnterWorktree` mit Name `hq-<projekt>`.
3. **Identität:** `get_session` mit `self` → eigene Session-ID merken. `set_session_title` → „HQ <Projekt>“.
4. **HQ.md** im Worktree-Root:
   - Gibt es sie: lesen und mit dem Stand aus `/lagebild` abgleichen. Dann Justin in höchstens 6 Zeilen zeigen: Lage, „Wartet auf Justin“, nächster Schritt.
   - Gibt es sie nicht: aus der Vorlage unten anlegen. Danach `echo HQ.md >> "$(git rev-parse --git-common-dir)/info/exclude"` (nur wenn noch nicht drin). Ziel bei Justin erfragen, falls es nicht klar ist.
5. Offene Punkte sofort angehen (Jetzt statt später).

## Regeln für die HQ (gelten die ganze Session)
- **Sprachrohr:** Nur die HQ spricht für dieses Projekt mit Justin. Unter-Sessions melden per `send_message` an die HQ, nie an Justin.
- **Selbst klären:** Was die HQ selbst klären kann, klärt sie selbst. An Justin geht nur, was **nur er** kann: Entscheidungen, Logins/2FA, Geld, Freigaben bei Außenwirkung.
- **Bündeln:** Justin-Dinge zuerst unter „Wartet auf Justin“ sammeln. Dann gebündelt melden, wichtigstes zuerst, mit einer klaren Frage.
- **Neue Aufträge** (Patricks Übergaben, Issues, Einladungen) kommen als Nachricht. Sofort in „Offene Punkte“ eintragen und anfangen.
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
