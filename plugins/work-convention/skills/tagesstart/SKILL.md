---
name: tagesstart
description: "Morgen-Überblick über alle HQ-Sessions: Lage je Projekt, was nur der Mensch (Operator) kann, Fristen heute, Vorschlag für die Reihenfolge."
disable-model-invocation: true
---

# Tagesstart

Ziel: **ein** kurzer Überblick, mit dem dein Mensch (Operator) sofort loslegen kann. ADHS-freundlich: kurz, priorisiert, keine Romane.

## Ablauf
1. **HQs finden:**
   - `list_sessions` → alle Sessions mit Titel „HQ …“.
   - Mit der HQ-Liste in `~/.claude/CLAUDE.md` abgleichen. Fehlt eine HQ, kommt das unter „Wartet auf dich“.
2. **Lage je HQ einsammeln:**
   - Das Arbeitsverzeichnis der HQ steht in `list_sessions` bzw. `get_session`. Dort `HQ.md` lesen.
   - Ist „Zuletzt aktualisiert“ älter als 12 h, fehlt HQ.md oder ist die HQ gerade aktiv: per `send_message` an die HQ schreiben:
     > Tagesstart: Bitte HQ.md jetzt nachziehen und mir (<eigene ID aus `get_session self`>) per send_message antworten: 1 Zeile Lage, was nur der Mensch kann, Fristen heute.
   - Alle Anfragen auf einmal schicken. Höchstens ~3 Minuten auf Antworten warten. Danach mit dem arbeiten, was da ist, und alte Stände mit Uhrzeit kennzeichnen.
3. **Fristen heute:** aus den HQ.md-Dateien und den Antworten. Ist ein Kalender verbunden, die heutigen Termine dazu.
4. **Priorisieren:**
   - zuerst Fristen in den nächsten Stunden,
   - dann Dinge, die andere blockieren (Unter-Sessions, der andere Co-Founder),
   - dann der Rest.

## Ausgabe (höchstens ~20 Zeilen)
```
**Tagesstart <Wochentag, TT.MM.>**

**Zuerst:** <der eine nächste Schritt für dich>

**Wartet auf dich** (nur du kannst das)
1. <Projekt>: <was genau> – <Frist/warum jetzt>

**Fristen heute**
- <Uhrzeit> <was> (<Projekt>)

**Projekte**
- <HQ-Name>: <1–2 Zeilen Lage>

**Vorschlag Reihenfolge**
1. <…>
```

## Harte Regeln
- „Wartet auf dich“ enthält nur, was wirklich nur der Mensch kann. Höchstens 5 Punkte, das wichtigste zuerst.
- Keine Vermutungen. Was keine HQ gemeldet hat, heißt „kein Stand (seit <Zeit>)“.
- In der Ausgabe keine Session-IDs, Pfade oder Logs. Die nur auf Nachfrage.
- Nichts selbst erledigen, mergen oder senden außer den Lage-Anfragen an die HQs.
