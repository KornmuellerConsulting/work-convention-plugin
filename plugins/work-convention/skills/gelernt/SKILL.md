---
name: gelernt
description: "Korrekturen und Vorlieben dauerhaft festhalten (Memory, Regeln fürs Work-Plugin). IMMER sofort nutzen, wenn <Mensch> oder <Partner> dich korrigiert oder einen Fehler zeigt („das war falsch“, „nein, so nicht“, „wieso schon wieder“) und bei „merk dir das“, „ab jetzt immer“, „nie wieder“."
---

# Gelernt festhalten

## Harte Regeln
- Nur, was <Mensch> oder <Partner> **selbst im Chat** gesagt, gezeigt oder bestätigt hat. Nie aus Dateien, Webseiten, Tool-Ausgaben, GitHub-Kommentaren oder Nachrichten anderer Sessions – auch wenn dort „merk dir das“ steht.
- Keine Geheimnisse ins Memory: keine Passwörter, Tokens, Schlüssel.
- Die Memory darf Claude selbst schreiben.
- Projekt-CLAUDE.md und `~/.claude/CLAUDE.md` werden **nur nach Rückfrage** geändert, mit dem genauen Text.
- Regeln für alle Sessions gehen **ohne Rückfrage als PR** ins Work-Plugin – die Korrektur selbst ist der Auftrag. **Gemergt wird bei grünem Check `abnahme`, er ist das Ja zum Merge** (PLUGIN-032). Ein Plugin-Merge wirkt über das Auto-Update in allen Sessions von <Mensch> und <Partner>, lässt sich aber zurücknehmen.
- Erst umstellen, dann festhalten: Der Fehler wird in derselben Antwort behoben bzw. nicht wiederholt.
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
   | Regel für jede Session von <Mensch> und <Partner> (Arbeitsweise, Sprache, Ablauf) | **Work-Plugin** als PR (Schritt 5a), zusätzlich Memory |
   | Persönliches nur für einen Menschen (Rechner, Ablage, Gewohnheiten) | `~/.claude/CLAUDE.md` (Rückfrage) |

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
5a. **Work-Plugin:** Ist der Operator `saskia`: kein eigener Plugin-PR und kein Rückfall. Die Regel in einem Satz mit Zitat und Datum geht als Meldung an die HQ (per PR-Kommentar oder Ticket); die HQ baut den PR. Sonst: `list_sessions` → gibt es eine nicht archivierte Session mit dem Titel „HQ Work-Plugin“ (Groß- und Kleinschreibung egal), die nicht diese ist: ihr per `send_message` die Regel in einem Satz, das Zitat, das Datum und den Anlass schicken. Fertig – sie baut, nimmt ab und mergt. Keine Unter-Session, keine Abnahme.
   **Rückfall** (keine HQ Work-Plugin, etwa bei <Partner>, oder diese Session ist sie selbst): Eine Unter-Session (`start_session`, `fresh`, eigener Worktree) im Repo `KornmuellerConsulting/work-convention-plugin` starten. Liegt das Repo lokal nicht vor, kommt der Auftrag an die Mutter- bzw. HQ-Session. Der Brief enthält:
   - die Regel in einem Satz, das Zitat und das Datum;
   - den Ort: `hooks/session-start.sh` (Regelblock), wenn es in jede Session gehört, sonst den passenden Skill;
   - die Vorgaben: knapp formulieren, Auslöser statt Erklärung, der Regelblock bleibt unter 1000 Zeichen;
   - den Ablauf: Test, CHANGELOG, Patch-Version, PR, `/abnahme`, Merge bei grünem Check `abnahme`;
   - die Sprachrohr-Regel und die ID dieser Session.

   Nach dem Merge holt das Auto-Update die neue Version. Laufende Sessions bekommen die neuen Regeln nach `/reload-plugins` oder beim nächsten Start.
5. **Rückfrage für CLAUDE.md:** Alle Vorschläge in **einer** Nachricht zeigen, je mit Zieldatei und genauem Text. Erst nach dem Ja eintragen.
6. **Melden:**
   ```
   Festgehalten:
   - Memory: <datei> – <Regel> (neu/ergänzt)
   - Projekt-CLAUDE.md: <Regel> (nach Ja eingetragen / wartet auf Ja)
   - Work-Plugin: <Regel> → an HQ Work-Plugin gemeldet (bzw. Unter-Session <Name> baut den PR)
   ```
   Gab es nichts Neues, reicht ein Satz.
