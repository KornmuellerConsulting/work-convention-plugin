# MIGRATE-032: Session-ID nach /clear (Beleg für v4 P4)

Frage aus dem Ticket (Punkt 2): Bleibt die Session-ID erhalten, wenn die HQ ihren Kontext per `/clear` bzw. `clear_session` leert? Wenn nicht, startet der Neuaufbau eine neue HQ-Session und übernimmt die ID.

## Ergebnis

Es gibt zwei IDs, und sie verhalten sich verschieden:

- **App-Session-ID** (`local_…`, die ID, die `list_sessions`, `send_message` und die Verknüpfung zu Unter-Sessions benutzen): **bleibt** nach `clear_session`. Mit ihr bleiben Titel, Pin, Verknüpfung (`parentSessionId`), Worktree, Modell und Denkstufe.
- **CLI-Session-ID** (die `session_id` in Hook-Eingaben und der Name des Transkripts): **wechselt** bei jedem Clear. Ein neuer HQ-Prozess ist deshalb nicht nötig, die HQ muss aber nach dem Clear ihren Zusammenhang neu laden (HQ.md über den SessionStart-Hook).

Folge für P4: Der Neuaufbau braucht keine ID-Übernahme. Wer die CLI-Session-ID irgendwo festhält (Transkript-Pfad, Marken), darf sie nicht über einen Clear hinaus für dieselbe Session halten. Die Marke `hq-wechsel-marke` liegt deshalb im Worktree (`.claude/state/`), nicht unter einer Session-ID.

## Belege

1. **Eigene Messung (MIGRATE-026/027, Wegwerf-HQ auf Haiku, 11.12. und 14.12.2026):** Nach `clear_session` bleiben App-Session-ID, Titel, Pin, Verknüpfung, Worktree, Modell und Denkstufe. Die CLI-Session-ID wechselte bei jedem Clear (00969f4b → af787650 → 3b000f03 sowie ed9ea969 → f222bebf). SessionStart meldet in der App „startup“, nicht „clear“; der HQ-Anker lädt deshalb für jede Quelle. Meldungen der Unter-Sessions (`<cross-session-message>`, `<side-sessions-event>`) kamen nach dem Clear in der geleerten Session an. Ein Clear wird abgelehnt, solange ein Turn oder Hintergrundarbeit läuft. Quelle mit allen Ausgaben: [`MIGRATE-027-p0.md`](MIGRATE-027-p0.md), Abschnitt 2.1, und [`MIGRATE-027/fragen-ausgaben.md`](MIGRATE-027/fragen-ausgaben.md) (Frage 1).
2. **Dokumentation (abgerufen 17.12.2026, <https://code.claude.com/docs/en/sessions> und <https://code.claude.com/docs/en/hooks>):** `/clear` „start fresh with an empty context. Claude Code saves the previous session; resume it with `/resume`“, die neue Session „starts unnamed“. Die Hooks-Doku nennt für SessionStart die Quelle `clear` („after /clear“) und für SessionEnd den Grund `clear`. Das heißt, dass `/clear` im CLI eine neue Session beginnt und die alte als eigene Session ablegt, also die CLI-Session-ID wechselt. Zur App-Session-ID und zu `clear_session` steht dort nichts: nicht belegt in der Doku, belegt nur durch die Messung unter 1.

## Nicht belegt

- Ob die Dokumentation das Verhalten von `clear_session` (App-Werkzeug) beschreibt: nicht belegt, die Doku behandelt nur `/clear`.
- Ob die CLI-Session-ID in einer künftigen App-Version bei Clear stabil bleibt: nicht belegt; die Messung gilt für den Stand vom 11. und 14.12.2026.
- Der Prüflauf K6 (drei HQ-Neuaufbauten auf Justins Mac, Cache-Schreiben unter 5 %) ist nicht Teil dieses Belegs und steht aus.
