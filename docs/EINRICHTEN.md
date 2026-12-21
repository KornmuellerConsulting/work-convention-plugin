# Einrichten: gemeinsame Werte

Was alle Operatoren (justin, patrick, saskia) gleich haben wollen, steht im Plugin und wird vom Plugin gesteuert: Regelblock, Skills, Agents, Wachen, Merge-Tor. **Ein Plugin kann vier Dinge der Haupt-Session nicht setzen** (laut Claude-Code-Doku): Modell, Denkstufe, Modus und Rechte. Sie stehen hier als eine Liste. `scripts/healthcheck.sh` meldet Abweichungen als Warnung, es ändert nichts. Es gibt kein Soll-Profil, kein Angleich-Skript und keine tägliche Prüfung.

| Wert | Gemeinsamer Sollwert | Wo | Healthcheck |
|---|---|---|---|
| Modell | `"model": "opusplan"` (Plan-Modus auf Opus, alles andere auf Sonnet; Begründung: `docs/MODEL_ROUTING.md`); HQs stellt `/hq` auf Opus (`set_session_model`), Bau-Sessions starten als Sonnet | `~/.claude/settings.json` | ok bei `opusplan` und `sonnet`, warnt bei `opus` oder fehlendem Wert |
| Subagent-Modell | `"env": {"CLAUDE_CODE_SUBAGENT_MODEL": "sonnet"}`; `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` und `CLAUDE_CODE_EFFORT_LEVEL` nicht setzen (sie überstimmen die Opus-Prüfer) | `~/.claude/settings.json` | warnt |
| Denkstufe (Effort) | `"effortLevel": "high"` | `~/.claude/settings.json` | warnt |
| Compact-Deckel | alle `modelSettings.*.autoCompactWindow` auf 300000 (wirkt erst nach Neustart laufender Sessions) | `~/.claude/settings.json` | warnt |
| Modus (Permission Mode) | stellt der Mensch je Session selbst ein; weder Plugin noch HQ ändern ihn | Sitzung | nicht prüfbar |
| Rechte (Permissions) | Rechte-Freigaben, auch für MCP, setzt der Mensch selbst; der Rechner hat kein Admin-Login von `gh`, nur das fein granulare Token je Besitzer (`docs/MERGE_TOR.md`, Einrichten B) | `~/.claude/settings.json`, Rechner | warnt bei Admin-Login und Token-Resten |
| Operator | Plugin-Einstellung `operator` (justin, patrick oder saskia), sonst `CURRENT_OPERATOR` in der App-`.env` | Plugin-Einstellungen | warnt, wenn keiner gesetzt ist |

## Operator saskia
`saskia` ist die Bauerin auf dem zweiten Bau-Rechner und hat keinen eigenen Menschen als Ansprechpartner:
- Der Regelblock nennt die HQ als Ansprechpartner (über PR und Ticket), keinen Menschen.
- ntfy und Slack sind aus (`scripts/notify.sh`).
- Sie mergt nie; `/gelernt` meldet an die HQ, statt selbst einen Plugin-PR zu bauen.
- Persönliche Werte (Pfade, Mailadressen, Tokens, Session-IDs) stehen nie im Plugin, nur in den lokalen Einstellungen.

## Fremd-Plugins
Gemeinsame Fremd-Plugins kommen nur über `dependencies` in `plugin.json`, und nur, wenn die Messung (#46 K5) sie behält. Stand: keine.
