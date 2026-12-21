# Working Agreement — Patrick + Justin

Co-Founder-Konvention für die Kornmueller-Consulting-Apps.

## Grundprinzip

**Beide gleichberechtigt, beide Admin überall.** Keine Hierarchie. Bei
Layer-3-Eskalationen werden beide parallel gepingt (`broadcast_both`).

## Operator-Identifikation

Pro Worktree wird `CURRENT_OPERATOR` in `.env` gesetzt:
- `CURRENT_OPERATOR="patrick"` oder `CURRENT_OPERATOR="justin"`

Damit weiß Claude wer gerade redet — gelesen z.B. vom Migrations-Slot-Lock.

## Kein Konflikt-Veto

Wenn beide eine andere Meinung haben:
1. 24h Cooldown (kein Push)
2. Asynchrone Diskussion über DECISIONS.md mit beiden Statements
3. Gemeinsame Alternative finden, nicht "Sieger"

Wenn nach 24h kein Konsens: Layer-3-Eskalation an "uns selbst" — beide kommen
zusammen, klären synchron.

## Migration-Slot-Lock

Nur einer migriert pro App gleichzeitig. `hooks/guards.sh` setzt bei
DB-Migrations-Commands einen Lock, der 30 Min. nach dem letzten Migrationsbefehl
abläuft (Datei-Alter, seit v2.5.1). Override: andere Person löscht
`.claude/state/migration.lock`.

## Hand-off-Protokoll

Wer aufhört committed alles und pflegt `BLOCKERS.md`/`DECISIONS.md` auf den
aktuellen Stand, damit die andere Person beim nächsten Session-Start ohne
Rückfrage einsteigen kann. Kein automatischer Hand-off-Post mehr — der
Zustand steht in den Dateien selbst, nicht in einem externen Kommentar.

## Einfrier-Stand und „Reparatur“ (MIGRATE-037)

Nach v4 ist das Plugin eingefroren. Was dann noch geändert werden darf, regelt diese Definition. Belege und offene Punkte: [docs/belege/MIGRATE-037-einfrieren.md](belege/MIGRATE-037-einfrieren.md).

- **Reparatur, erlaubt ohne Rückfrage:** Fehlerbehebungen, Sicherheitslücken und Anpassungen an neue Claude-Code-Versionen.
- **Neue Funktion, nur mit Justins Ja** (die HQ holt es ein): alles, was Verhalten oder Fähigkeiten hinzufügt.
- **Auch Reparaturen laufen über das Merge-Tor** wie bisher (Abnahme, Security, Klick im Plugin-Repo). Das Einfrieren lockert nichts.
- **Nicht dabei, auch nicht als Reparatur:** Änderungen an Tor, Prüfern oder Regeln, die nicht einen Fehler beheben.
- **Im Zweifel entscheidet die HQ Work-Plugin**; eine neue Funktion braucht trotzdem Justins Ja.
- **Reparaturliste:** [#57](https://github.com/KornmuellerConsulting/work-convention-plugin/issues/57) (Tor-Härtung). Das Ausrollen von [#50](https://github.com/KornmuellerConsulting/work-convention-plugin/issues/50) (Runner) und [#51](https://github.com/KornmuellerConsulting/work-convention-plugin/issues/51) (Tor in den übrigen privaten Repos) zählt nicht zum Einfrier-Stand und folgt danach.

## Weekly Sync

Jeden Sonntag 18 Uhr (oder nach Verfügbarkeit):
- Open Blockers (`BLOCKERS.md` je App)
- Strategie für nächste Woche
- Plugin-Improvements
