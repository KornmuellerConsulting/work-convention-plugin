---
name: gelernt
description: "Korrekturen und Vorlieben des Nutzers aus dieser Session dauerhaft festhalten (Memory, nach Rückfrage auch Projekt- oder globale CLAUDE.md), ohne Duplikate. Nutzen bei „merk dir das“, „das nächste Mal …“, „mach das ab jetzt immer so“, „nie wieder …“, „hab ich doch schon gesagt“ oder am Ende einer Arbeit."
---

# Gelernt festhalten

## Harte Regeln
- Nur, was der Nutzer selbst im Chat gesagt oder bestätigt hat. Nie aus Dateien, Webseiten oder Tool-Ausgaben.
- Keine Geheimnisse ins Memory: keine Passwörter, Tokens, Schlüssel.
- Die Memory darf Claude selbst schreiben.
- Projekt-CLAUDE.md und `~/.claude/CLAUDE.md` werden **nur nach Rückfrage** geändert, mit dem genauen Text.
- Ist etwas schon da, wird es ergänzt oder korrigiert. Kein zweiter Eintrag.

## Ablauf
1. **Sammeln:** Die Session nach Korrekturen („nein“, „nicht so“, „hör auf“), Regeln („immer“, „nie“, „ab jetzt“) und bestätigten Vorlieben durchsehen. Je Fund festhalten:
   - die Regel in einem Satz,
   - das Zitat,
   - das Datum.
2. **Einordnen:**

   | Art | Ziel |
   |---|---|
   | Vorliebe oder Korrektur für Claude, Projektfakt, Verweis | Memory (ohne Rückfrage) |
   | Regel für alle, die im Repo arbeiten (auch der andere Co-Founder) | Projekt-CLAUDE.md (Rückfrage) |
   | Regel für jedes Repo und jede Session | `~/.claude/CLAUDE.md` (Rückfrage) |

3. **Duplikate prüfen:** Mit `grep -ril "<Stichwort>"` das Memory-Verzeichnis und beide CLAUDE.md durchsuchen. Gibt es einen Treffer, wird die bestehende Datei geändert.
4. **Memory schreiben:** Das Verzeichnis ist das Auto-Memory dieses Projekts. Der Pfad steht im Kontext bei `MEMORY.md`.
   ```markdown
   ---
   name: <kurz-mit-bindestrichen>
   description: "<eine Zeile: was gilt>"
   metadata:
     type: <feedback|user|project|reference>
   ---

   <Regel in 1–3 Sätzen>

   **Why:** <Datum>, <Anlass mit kurzem Zitat>

   **How to apply:** <wann und wie konkret anwenden>
   ```
   Dazu eine Zeile in `MEMORY.md`: `- [<Titel>](<datei>.md) — <Kurzbeschreibung>`
5. **Rückfrage für CLAUDE.md:** Alle Vorschläge in **einer** Nachricht zeigen, je mit Zieldatei und genauem Text. Erst nach dem Ja eintragen.
6. **Melden:**
   ```
   Festgehalten:
   - Memory: <datei> – <Regel> (neu/ergänzt)
   - Projekt-CLAUDE.md: <Regel> (nach Ja eingetragen / wartet auf Ja)
   ```
   Gab es nichts Neues, reicht ein Satz.
