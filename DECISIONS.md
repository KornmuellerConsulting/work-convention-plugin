# DECISIONS — work-convention-plugin

> Append-Only Log aller architektonischen Entscheidungen.
> Format-Spec: docs/DECISION_MARKUP.md.

## 2026-12-10 — HQ-Wechsel startet die Nachfolgerin als „user_asked“

```
DECISION: Automatischer Start der neuen HQ ohne Zustimmungskarte
TICKET: PLUGIN-010
PROBLEM: Beim HQ-Wechsel startet die alte HQ ihre Nachfolgerin per start_session. Läuft der Wechsel automatisch (Hook hq-kontext, Turn nach einem Unter-Session-Ende), hat der Mensch den Turn nicht selbst ausgelöst. Das Security-Review zu PR #26 merkte an, dass „user_asked“ die Herkunft dann ungenau angibt.
ALTERNATIVES:
  A) initiation "user_asked": Start ohne Karte, Wechsel läuft im Hintergrund
  B) initiation "own_initiative": Startkarte, Justin muss klicken (am 10.12. bei der HQ Bewerbungspipeline: falscher Ordner, kein Pin, alte HQ blieb stehen)
DECISION: A
RATIONALE: Die HQ meldet den automatischen Start ihrer Nachfolgerin als „user_asked“, damit der Wechsel ohne Zustimmungskarte im Hintergrund läuft (Justin 10.12.2026: „Ja, immer automatisch“). Der Hook stößt nur zu Zeitpunkten an, an denen die App den Start zulässt (Mensch oder Unter-Session-Ende).
DATE: 2026-12-10
OPERATOR: justin
LAYER: 1
```
