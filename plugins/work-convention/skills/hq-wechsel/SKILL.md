---
name: hq-wechsel
description: "HQ-Neuaufbau (HQ.md frisch laden, Kontext leeren) bei Themenende, nach mehr als 60 min Pause oder bei Kontext über der Schwelle. Läuft nur mit einem von zwei Auslösern: die Ruhe-Wache hat eine frische Marke gelegt (.claude/state/hq-wechsel-marke, einmalig, höchstens 2 h alt), oder der aktuelle Turn kommt vom Menschen. Sonst bricht das Tor ab."
---

# hq-wechsel

Der Neuaufbau ersetzt den Wechsel in eine neue HQ-Session: Die HQ leert ihren Kontext selbst und lädt HQ.md neu. App-Session-ID, Titel, Pin, Verknüpfung zu den Unter-Sessions und Postfach bleiben, die CLI-Session-ID wechselt (docs/belege/MIGRATE-032.md). Das PreToolUse-Tor `hq-wechsel-tor.sh` prüft beide Auslöser und verbraucht die Marke; ohne sie bricht der Aufruf ab, dann nicht erneut versuchen und nicht um das Tor herumbauen.

1. **Nur in der HQ** (Worktree `hq-*` mit HQ.md). Läuft Arbeit (Turn einer Unter-Session, Hintergrund-Befehl, Prüfung), wartet die HQ darauf: Ein Clear wird sonst abgelehnt.
2. **HQ.md nachziehen** (Handteil: Ziel, Lage, Offene Punkte, Wartet auf <Mensch>, Entscheidungen), dann den Maschinenteil: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/hq-stand.sh"`. Scheitert es (gh nicht erreichbar), nicht räumen: erst beheben.
3. **Neuaufbau:** `clear_session` auf die eigene Session (ein Mensch tippt stattdessen `/clear`). Keine Rückfrage an <Mensch>, wenn die Marke oder sein Turn der Auslöser ist.
4. **Danach:** Der SessionStart-Hook lädt HQ.md als Anker. Daraus die Lage lesen, `hq-stand.sh` einmal laufen lassen und Meldungen der Unter-Sessions verarbeiten, die inzwischen eingetroffen sind (sie kommen auch nach dem Clear an, kennen aber den Zusammenhang nicht mehr).
