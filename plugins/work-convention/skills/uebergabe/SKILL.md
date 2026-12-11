---
name: uebergabe
description: "Übergabe schreiben: an den anderen Co-Founder (Justin bzw. Patrick) über den im Projekt vereinbarten Kanal (z. B. Übergabe-Issue oder Slack) oder an eine andere Session per send_message mit vollständigem Brief. Nutzen bei „Übergabe“, „übergib an Patrick“, „übergib an Justin“, „gib das an Session X ab“, „Patrick soll weitermachen“, „Justin soll weitermachen“, „ich höre hier auf“."
argument-hint: "<partner | session-name/-id> [thema]"
disable-model-invocation: true
---

# Übergabe

Empfänger aus `$ARGUMENTS`. Fehlt er: einmal fragen.

`<Mensch>` = dein Operator laut Plugin-Einstellung `operator` (Justin oder Patrick), `<Partner>` = der andere Co-Founder. Die Arbeitsregeln beim Sessionstart nennen beide Namen; sind sie abgeschaltet: `CURRENT_OPERATOR` der App-`.env`, sonst einmal fragen.

## Harte Regeln
- Nie Geheimnisse übergeben: keine Tokens, Passwörter, Schlüssel, `.env`-Inhalte. Nur sagen, *wo* etwas liegt.
- Eine Unter-Session übergibt nur an ihre HQ (= Mutter-Session), nicht direkt an <Mensch> oder <Partner>.
- Bittet <Mensch> um die Übergabe, wird sie direkt gesendet, nicht als Entwurf liegen gelassen. Danach Text und Link melden.
- Jeder Brief muss für sich allein verständlich sein, ohne Rückfrage.

## Ablauf
1. **Dateien aktualisieren:**
   - In einer App: `BLOCKERS.md` und `DECISIONS.md` auf den Stand bringen. `DECISIONS.md` nur ergänzen, nichts ändern.
   - In einer HQ: `HQ.md` auf den Stand bringen.
2. **Sichern:** Commit im Format `<type>(<PREFIX>-<nr>): …` und Push. Es darf nichts nur lokal liegen.
3. **Brief schreiben** mit diesen Abschnitten:
   ```
   Übergabe <Thema> (<Ticket>) – <Datum>
   Ziel: <was am Ende stehen soll>
   Stand: <was fertig ist, mit Beleg: PR/Commit>
   Offen: <nummerierte Liste, nächster Schritt zuerst>
   Blocker: <was fehlt, wer es lösen kann>
   Dateien/Orte: <Repo, Branch, Worktree, PR, wichtige Dateien>
   Fertig heißt: <prüfbares Kriterium>
   Achtung: <Fallen, Entscheidungen, die schon gefallen sind>
   ```
4. **Senden:**
   - **An <Partner>:** über den Kanal, den das Projekt vereinbart hat (steht in der Projekt-CLAUDE.md oder im Memory, z. B. Übergabe-Issue oder Slack-DM). Ist kein Kanal vereinbart: einmal fragen.
   - **An eine Session:** per `send_message` an die Session-ID. Ist es eine neue Unter-Session, gehört der Sprachrohr-Block dazu: die eigene Session-ID als ihre HQ (`get_session self`) und die Regel, dass sie nur an ihre HQ meldet.
   - **An die HQ:** ebenfalls per `send_message`. Die HQ trägt es selbst in HQ.md ein.
5. **Melden:** an wen, über welchen Kanal, mit Link oder Session-ID.
