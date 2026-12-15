# MIGRATE-027 – Rohausgaben zu den Fragen 1, 3, 4, 6, 9, 10, 12 und zum Deckel

Wörtliche Auszüge aus Werkzeugausgaben vom 14.12.2026 (UTC). Session-IDs sind gekürzt, Prompt-Inhalte nicht enthalten.

## Frage 1 – /clear der Eltern-Session, Meldungen der Unter-Session

```
23:25:43  Test-HQ vorher:  {"vorher_cli":"ed9ea969-…","model":"claude-sonnet-5-5","spawnedFrom":"local_c5e98e93-…"}
          Kind:            {"kind_cli":"8cefacf3-…","kind_model":"claude-haiku-5-5","kind_parent":"local_2da247e0-…"}
clear_session(local_2da247e0) → Cleared session local_2da247e0-… ("P0-Test-HQ (Wegwerf, Haiku)"): its conversation now starts over empty (folder, model and settings kept).
23:25:51  list_events(Test-HQ) → (no messages);  {"nachher_cli":null,"model":"claude-sonnet-5-5","spawnedFrom":"local_c5e98e93-…"}
SendMessage(Kind, "ECHO: P0-1B Meldung des Kindes nach clear der Eltern-Session, gesendet 23:26 UTC") → delivered
23:26:01  neue CLI-ID der Test-HQ: f222bebf-…
list_events(Test-HQ):
  [user] <cross-session-message from="local_4e1714fd-…" from-name="P0-Kind B (Wegwerf, Haiku)"> … ECHO: P0-1B Meldung des Kindes nach clear der Eltern-Session, gesendet 23:26 UTC
  [user] <system-reminder> The session "P0-Kind B (Wegwerf, Haiku)" you started (local_4e1714fd-…) finished a turn … <side-sessions-event>
         Linked sessions now: … p0-kind-b = local_4e1714fd-… (done, …)
```

## Frage 3 – set_session_model kippt den globalen Standard nicht

```
vorher:  49f027d1…  ~/.claude/settings.json   model: opus
set_session_model(local_2da247e0, claude-sonnet-5-5) → Session … will use "claude-sonnet-5-5" from its next turn on.
nachher: 49f027d1…  ~/.claude/settings.json   model: opus   (mtime unverändert 00:04 Ortszeit)
App-Metadaten der Session: "model": "claude-sonnet-5-5"
```
Startflags der App-Sessions (`ps`): `--effort=high --model=claude-opus-5-5 … --setting-sources=user,project,local … --project-config-root <Haupt-Checkout>`.
Unter-Sessions mit `start_session(model: sonnet)`: im Transkript 94 bzw. 137 Antworten von `claude-sonnet-5-5`.

## Frage 4 – PreToolUse fängt start_session ab

Antwort der Test-HQ, Schritt 2 (23:10:43):
```
PreToolUse:mcp__ccd_session__start_session hook error: [command hook 2]: P0-Test: start_session ohne model geblockt
```
Der Hook sah `tool_input.model = null` und `title = "P0-Kind ohne Modell"`. Beim zweiten Aufruf (23:10:46) sah er `model = "claude-haiku-5-5"` und ließ ihn durch.

## Frage 6 – MCP-Definitionen

`get_usage` dieser Session (Opus, App): beim Start `"MCP tools": 26407`, nach dem Nachladen von Werkzeugen `31281`. Test-HQ (Haiku/Sonnet): `31281`. HQ: `32416`.
Immer voll geladene App-Werkzeuge laut Werkzeugliste der Session: Browser-Pane 21, Artifacts 7, Docs 3, Sitzung/Turn 6, Visualize 2, Terminal 1, Simulator 1. Die übrigen rund 330 Werkzeuge stehen nur als Namen in der Aufschub-Liste.

## Frage 9 – UserPromptSubmit bei Session-Nachrichten

Hook-Protokoll (Ereignis, Zeit, Session, Anfang des Prompts):
```
UserPromptSubmit 23:08:22 HQ        <cross-session-message from=…   (Marker-Test: geblockt)
UserPromptSubmit 23:10:34 Test-HQ   <system-reminder> Linked ses…   (Brief beim Start)
UserPromptSubmit 23:10:51 P0-Sess.  <system-reminder> The user s…   (App-Ereignis)
UserPromptSubmit 23:11:16 HQ        <cross-session-message from=…
UserPromptSubmit 23:11:27 P0-Sess.  <task-notification> (2×)
UserPromptSubmit 23:11:52 HQ        <system-reminder> Linked ses…
```
Bei der HQ folgte um 23:08:22 nur der Systemeintrag „UserPromptSubmit operation blocked by hook: … P0-Test: Prompt mit Marker geblockt“, keine Antwort des Modells.

## Frage 10 – Haiku-Subagent mit Bash

```
Vordergrund: P0-HAIKU-VORDERGRUND 2026-12-14T23:11:22Z 57883   (subagent_tokens 71998, tool_uses 1)
Hintergrund: P0-HAIKU-HINTERGRUND 2026-12-14T23:11:24Z 57932   (subagent_tokens 72055, tool_uses 1)
```

## Frage 12 – Kontextgröße aus transcript_path

```
get_usage (23:09:30):           "tokensUsed": 248333
letzte usage im Transkript:     {"ts":"2026-12-14T23:09:30.185Z","kontext":248194,"out":616}
```

## Deckel 300k in der App

```
Diese Session (Start 22:54, vor dem Setzen):  "contextWindow": 1000000, "autoCompactsAtPercent": 97
HQ Work-Plugin (Start vor 23:04), 23:22:      "contextWindow": 1000000, "autoCompactsAtPercent": 97
Test-HQ (Start 23:10, Haiku), Schritt 1:      contextWindow 300000, autoCompactsAtPercent 89
Test-HQ (nach set_session_model Sonnet), 23:22: "tokensUsed": 108412, "contextWindow": 300000, "autoCompactsAtPercent": 89
Neue Opus-Bau-Session local_7bf0e61d (Start 23:34:31, get_usage 23:34:35): contextWindow 300000, autoCompactsAtPercent 89, tokensUsed 111381
HQ Work-Plugin local_cb4ffdc2 nach Prozess-Neustart (Opus, ~23:36):  "tokensUsed": 135644, "contextWindow": 300000, "autoCompactsAtPercent": 89
```
