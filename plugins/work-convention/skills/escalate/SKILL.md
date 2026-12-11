---
name: escalate
description: "Manuelle Eskalation. Argument bestimmt den Layer: 2 = Solver-Subagent, 3 = beide Co-Founder pingen (ntfy + Slack), reset = Zähler und Flags löschen. Nutzen bei „eskalieren“, „Solver aktivieren“, „Layer 3“, oder wenn der Solver nach 3 Hypothesen scheitert."
argument-hint: "<2|3|reset> [grund]"
disable-model-invocation: true
---

# /escalate $ARGUMENTS

Erstes Wort von `$ARGUMENTS` = Layer (`2`, `3` oder `reset`). Der Rest ist der Grund (`$REASON`).
Ohne gültiges Layer: einmal fragen.

State-Ordner wie in den Hooks: `${CLAUDE_PROJECT_DIR}/.claude/state`. `$REASON` beim Ausführen durch den Grund ersetzen.

## Layer 2: Solver-Subagent
```bash
S="${CLAUDE_PROJECT_DIR:-$(pwd)}/.claude/state"; mkdir -p "$S"
touch "$S/solver-activated.flag"
echo "Aktiviere Solver-Subagent für: $REASON"
```
Danach den Subagent `solver` mit dem Problem starten. Er arbeitet diagnose-orientiert, nicht patch-orientiert.

## Layer 3: beide Co-Founder pingen
1. Ist das eine Unter-Session, wird nicht selbst gepingt (Sprachrohr). Stattdessen den Blocker per `send_message` an ihre HQ (= Mutter-Session) schicken. Die HQ entscheidet über Layer 3.
2. Einen Eintrag in `BLOCKERS.md` schreiben. In `DECISIONS.md` einen Decision-Block mit `LAYER: 3` anhängen.
3. Pingen:
   ```bash
   bash ${CLAUDE_PLUGIN_ROOT}/scripts/notify.sh blocker "Layer-3-Eskalation: $REASON" "<Ticket, Branch, was versucht wurde, was gebraucht wird>"
   ```
   Der Transport ist ntfy + Slack und steckt in `notify.sh`. Ohne Notify-Keys in `.env` kommt die Meldung nur lokal im Chat. Das ehrlich sagen.

## Reset
```bash
S="${CLAUDE_PROJECT_DIR:-$(pwd)}/.claude/state"
rm -f "$S/escalation-3fail.flag" "$S/solver-activated.flag" "$S/escalation-counter.state"
```
Danach melden, dass Zähler und Flags zurückgesetzt sind.
