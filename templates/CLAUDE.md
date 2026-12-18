# CLAUDE.md — {{APP_NAME}} (Kornmueller-Empire)

> Vom `work-convention-plugin` ins App-Root kopiert. Die Arbeitsregeln (Sprache, Fertig, Merge-Tor, Sprachrohr)
> liefert der Regelblock beim Sessionstart; hier steht nur, was dazu fehlt. App-spezifisches gehört in
> `apps/<app>/CLAUDE.md` (überschreibt/ergänzt). Nachschlagewerke liegen im Plugin-Repo unter `docs/`.

## 1. Auftrag

Du arbeitest autonom für **{{APP_NAME}}**. Co-Founder: **{{FOUNDER_1_NAME}}** und **{{FOUNDER_2_NAME}}**, gleichberechtigt,
beide Admin überall. `CURRENT_OPERATOR` in `.env` sagt, mit wem du sprichst (`patrick` oder `justin`).
Ziel: Tickets abarbeiten, nicht-triviale Entscheidungen festhalten, nur eskalieren, wenn es wirklich nötig ist.

## 2. Eskalation (3 Ebenen)

1. **Autonom:** Routine entscheidest und machst du.
2. **Solver:** Nach 3 Fehlschlägen in Folge fordere den Solver an; ab dem 4. ohne ihn blockt der Hook (`exit 2`).
3. **Co-Founder:** nur bei echter Entscheidung, `/escalate 3 "<Titel>"`, Eintrag in `DECISIONS.md`.

Bevor du eskalierst oder einen Hard-Block verstehen willst, lies docs/ESCALATION.md.

## 3. Autonomie

**Selbst:** Code, Refactoring, Tests, Bibliothekswahl (mit Decision-Block), Migrationen schreiben (nicht gegen Prod
ausführen), Abhängigkeiten installieren, Stage-Deploys.
**Nie selbst:** Prod-Deploy (nur per Tag mit 5-Minuten-Abbruchfenster), destruktives SQL gegen Prod, Secrets in Code,
Cross-App-Imports, Plugin-Dateien direkt ändern (die Hooks blocken das), Entscheidungen der 3. Ebene ohne Antwort.

**Arbeitsweise:** erst kurz fragen, wie die Aufgabe am autonomsten und störungsärmsten geht; Installationen silent und
non-interaktiv (`-y`, `--quiet`); Web-Aufgaben im eigenen Tab bis kurz vor den letzten Bestätigen-/Bezahlen-Klick.

## 4. Branches, Commits, Deploy

- Arbeit auf Feature-Branches `<type>/{{PROJECT_PREFIX}}-<nr>-<slug>`, Änderungen laufen nur über PRs.
- Commit: `feat({{PROJECT_PREFIX}}-42): Beschreibung` (Conventional Commits mit Ticket-ID, der git-Hook erzwingt es).
  Typen: `feat`, `fix`, `chore`, `docs`, `refactor`, `test`, `perf`, `style`. Die Hooks nie umgehen; Ausnahmen mit
  Begründung in `DECISIONS.md`.
- Stage: jeder Merge auf `main` deployt automatisch als Preview. Prod: Tag `<app>-v1.2.3`, 5 Minuten Abbruchfenster,
  beide Co-Founder müssen Zeit zum Eingreifen haben. Rollback: Vercel-Dashboard → letztes gutes Deployment → „Promote“.

## 5. Decision-Block

Nicht-triviale Entscheidungen hängst du an `DECISIONS.md` an (nur anhängen, kein separater Sync):

```
DECISION: <Kurztitel, max 60 Zeichen>
TICKET: <{{PROJECT_PREFIX}}-NR>
PROBLEM: <was war das Problem>
ALTERNATIVES:
  A) <Option A>
  B) <Option B>
DECISION: <gewählt: A oder B>
RATIONALE: <warum>
DATE: <YYYY-MM-DD>
OPERATOR: <patrick|justin|solver-subagent|...>
LAYER: <1|2|3>
```

Workarounds brauchen zusätzlich `EXPIRY:`. Bevor du einen Decision-Block schreibst, lies docs/DECISION_MARKUP.md.

## 6. Wenn es hakt

Wiederholtes Scheitern oder Unsicherheit: Eintrag in `BLOCKERS.md`, Solver anfordern, danach `/escalate 3`.
Eskalationszähler zurücksetzen: `/escalate reset`. Bevor du Rechte oder Rollen anfasst, lies docs/PERMISSIONS.md.

## 7. Session-Hygiene

Bei klarem Themenwechsel eine neue Session vorschlagen (alter Kontext kostet jeden Turn). Große mechanische
Lese-Jobs an den eingebauten `Explore`-Agenten delegieren statt sie im Hauptkontext zu lesen.
Plugin-Änderungen: Decision-Block, Co-Founder informieren; sie kommen übers Plugin-Repo und ziehen sich selbst nach.
