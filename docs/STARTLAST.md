# Startlast senken (v4 P2, MIGRATE-030)

Eine frische Session soll mit wenig Kontext starten: HQ höchstens 50k, Bau-Session höchstens 45k Tokens, ohne eine
benötigte Fähigkeit zu verlieren. Dieses Dokument beschreibt die Hebel, das Einrichtungsskript, den Rückweg und den Messweg.

## Was das Plugin selbst tut

| Hebel | Wirkung | Beleg |
|---|---|---|
| `disallowedTools: mcp__*` in allen Agents | Subagenten erben keine MCP-Werkzeuge (Büro-Connectoren, Browser u. a.) | Claude-Code-Doku „Subagents“, Tabelle der Frontmatter-Felder; Eintrag `mcp__*` entfernt „every MCP tool from any server“ |
| `omitClaudeMd: true` bei `runner` und `researcher` | Diese beiden starten ohne CLAUDE.md des Nutzers und des Projekts | Claude-Code-Doku „Subagents“, Feld `omitClaudeMd`; gilt auch für Plugin-Agents (ignoriert werden dort nur `hooks`, `mcpServers`, `permissionMode`) |
| Kürzere `description` | Alle Beschreibungen stehen in jeder Session im Kontext | `healthcheck.sh` zählt: Skills ≤ 300, Agents ≤ 250 Zeichen (Ausnahme `abnahme`, `security-reviewer`) |
| Schlanke Vorlage `templates/CLAUDE.md` | ≤ 80 Zeilen, keine Doppelung mit dem Regelblock | Test `test-p2-opus.sh` (Abschnitt B) |

Die Prüf-Agenten (`abnahme`, `security-reviewer`, `solver`, `deployer`) behalten Modell, Aufwand, Werkzeuge und `maxTurns`
unverändert; neu ist nur `disallowedTools`.

## Skript `scripts/startlast-einrichten.sh`

Läuft im Projekt-Wurzelordner und fasst **nur Dateien des Projekts** an, nie den Nutzerbereich (`~/.claude/settings.json`).
Es kennt keine `--global`-Option und arbeitet ausschließlich mit `--scope project`.

```bash
bash ~/.claude/plugins/cache/kornmueller-empire/work-convention/<version>/scripts/startlast-einrichten.sh              # Trockenlauf (Standard)
bash …/startlast-einrichten.sh --anwenden                       # ändern (zweimal ausführen = gleicher Stand)
bash …/startlast-einrichten.sh --anwenden --behalte playwright  # ein Plugin zusätzlich an lassen
bash …/startlast-einrichten.sh --zurueck                        # Ausgangsstand wiederherstellen
```

- **Trockenlauf:** zeigt nur, was passieren würde. Er ändert weder Projekt noch Home und ruft `claude` nur lesend auf.
- **`--anwenden`:** legt zuerst eine Sicherung an (einmalig, beim zweiten Lauf wird sie nicht überschrieben), schaltet dann
  jedes aktive Plugin außer `work-convention` und LSP-Plugins mit `claude plugin disable <id> --scope project` ab und
  sperrt die Büro-Connectoren (Mail, Kalender, Drive, Slack, ClickUp, Microsoft 365) über `deniedMcpServers` in
  `.claude/settings.local.json`. `--scope local`-Einstellungen, die ein Plugin nur für ein Repo einschalten, werden nicht
  zurückgedreht (lokal geht vor Projekt).
- **Sicherung:** `${CLAUDE_PLUGIN_DATA:-~/.claude/work-convention}/startlast/<Hash des Projektpfads>/` (außerhalb des Projekts).

## Rückgängig machen

`startlast-einrichten.sh --zurueck` stellt `.claude/settings.json` und `.claude/settings.local.json` auf den Stand vor dem
ersten `--anwenden` zurück (eine Datei, die es vorher nicht gab, wird wieder entfernt) und löscht die Sicherung.
Von Hand: in `.claude/settings.json` die Einträge `enabledPlugins` mit `false` und in `.claude/settings.local.json` den
Schlüssel `deniedMcpServers` entfernen.

## Messen mit `/context`

1. Frische Session im Projekt starten, **vor** der ersten Eingabe `/context` ausführen und die Zeile „Total“ sowie die
   Zeilen „MCP tools“, „Custom agents“, „Skills“ und „Memory files“ notieren (nur Zahlen, keine Pfade).
2. `startlast-einrichten.sh --anwenden` ausführen, Session beenden, neue starten, wieder `/context`.
3. Vergleichen: Ziel HQ ≤ 50k, Bau-Session ≤ 45k. Kann eine Session `/context` nicht selbst ausführen, misst man aus den
   `usage`-Zahlen des Transcripts (erste Antwort nach dem Start: `input_tokens + cache_creation_input_tokens + cache_read_input_tokens`).
4. Summe der Skill- und Agent-Beschreibungen: `healthcheck.sh` meldet sie in der Zeile „Beschreibungen im Budget“.

## Grenzen

- Die globale `~/.claude/CLAUDE.md` und globale Plugin-Einstellungen sind **nicht** Teil davon (Entscheidung der Operatoren).
- Kürzere Beschreibungen können Skills seltener auslösen; deshalb bleiben die Auslöse-Wörter stehen.
- Die gekürzte Vorlage gilt nur für neu eingerichtete Repos; bestehende stellt das Skript nur mit `--anwenden` um.
