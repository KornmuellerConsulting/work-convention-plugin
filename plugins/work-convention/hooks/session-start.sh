#!/usr/bin/env bash
# session-start.sh — SessionStart ohne Matcher (startup, resume, clear, compact): v3.0
# 1. Arbeitsregeln (abschaltbar: regeln_laden=false oder WORK_CONVENTION_REGELN=off)
# 2. HQ-Anker: im HQ-Worktree (hq-*) HQ.md laden – so überlebt die HQ jede Compaction ohne Wechsel
# 3. Nach Compaction: Branch, Ticket, BLOCKERS
# 4. git-Hooks des Plugins aktuell halten (still)
# Aufruf mit „vor-compact“ (PreCompact): gibt die Anweisungen für die Compaction-Zusammenfassung aus
set -uo pipefail
if [ "${1:-}" = vor-compact ]; then   # PreCompact: stdout = Anweisung für die Zusammenfassung (Hooks-Doku)
  cat <<'ANLEITUNG'
Anweisungen für diese Zusammenfassung (work-convention): Lege einen Abschnitt „Offene Fäden“ an und übernimm darin wörtlich
- jede Session-ID (local_…) mit Name, Rolle (Mutter-Session oder Unter-Session) und Auftrag, dazu die Sprachrohr-Regel;
- jeden offenen PR mit Repo, Nummer, Branch und aktuellem Head-SHA;
- laufende Prüfungen, Abnahmen, CI-Läufe und Hintergrund-Befehle mit Run- bzw. Task-ID und Stand;
- was auf den Menschen wartet, offene Akzeptanzkriterien, letzte Befunde und den nächsten Schritt.
Erledigte Einzelheiten weglassen.
ANLEITUNG
  exit 0
fi
IN=$(cat 2>/dev/null)
P=$(jq -r '.cwd // empty' <<<"$IN" 2>/dev/null); [ -d "$P" ] || P="${CLAUDE_PROJECT_DIR:-$PWD}"
TOP=$(git -C "$P" rev-parse --show-toplevel 2>/dev/null) && P="$TOP"
QUELLE=$(jq -r '.source // empty' <<<"$IN" 2>/dev/null)
envwert() { [ -f "$P/.env" ] && sed -n "s/^\(export \)\{0,1\}$1=//p" "$P/.env" 2>/dev/null | tail -1 | tr -d "\"' "; }
aus() { case "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" in off|false|0|nein|no) return 0 ;; esac; return 1; }

if ! aus "${WORK_CONVENTION_REGELN:-$(envwert WORK_CONVENTION_REGELN)}" && ! aus "${CLAUDE_PLUGIN_OPTION_REGELN_LADEN:-true}"; then
  OP="${CLAUDE_PLUGIN_OPTION_OPERATOR:-$(envwert CURRENT_OPERATOR)}"
  case "$(printf '%s' "$OP" | tr '[:upper:]' '[:lower:]')" in
    justin)  M=Justin;     PA=Patrick ;;
    patrick) M=Patrick;    PA=Justin ;;
    saskia)  M=saskia;     PA=HQ ;;
    *)       M="<Mensch>"; PA="<Partner>" ;;
  esac
  KOPF="Mensch: $M · Partner: $PA"; JA="von $M"
  FRAGE="Frag $M nur, was nur $M kann – gebündelt. Wer von einer Session gestartet wurde, meldet alles an sie, nie an $M."
  KORR="Korrigiert dich $M oder $PA: umstellen und /gelernt."
  PLAN=" Neues, Architektur, knifflige Fehler zuerst im Plan-Modus (Opus), sonst Sonnet."   # opusplan (PLUGIN-049)
  if [ "$M" = saskia ]; then   # Bauerin ohne eigenen Menschen: Ansprechpartner ist die HQ (PR, Ticket), sie mergt nie
    KOPF="Operator: saskia · Ansprechpartner: HQ"; JA="eines Menschen (über die HQ angefragt)"   # eine KI-Session gibt nie die Freigabe für Unumkehrbares
    FRAGE="Ansprechpartner ist die HQ, per PR und Ticket; du mergst nie. Wer von einer Session gestartet wurde, meldet alles an sie."
    KORR="Korrigiert dich die HQ: umstellen, /gelernt meldet es an die HQ."
    PLAN=""   # Bauerin: Modell setzt die HQ, Budget des Regelblocks
  fi
  cat <<REGELN
## Regeln (work-convention) · $KOPF
- Deutsch, immer: Nachricht, Statuszeile, sichtbares Denken, auch nach englischen Ausgaben. Code, Befehle, Dateinamen wie im Projekt.
- Akzeptanzkriterien schreibst du selbst (2–6 prüfbare). Fertig heißt /fertig: Tests, Beleg, PR. Gemergt wird nur bei grünem Check abnahme, gebündelt.
- Ein Ja $JA nur vorm Scharfschalten (Versand/Post, Geld/Trade, Limits, Prod-Daten), danach klein starten.
- $FRAGE
- Jetzt statt später: Bedingungen selbst herbeiführen, Fristen in Stunden. Geheimnisse nie in den Chat.
- Pläne und Zwischenstände nennen selbst Kosten (Tokens/PR, Actions-Minuten, Runden), Nachteile.
- HQ: ein Turn, ein Bündel paralleler Aufträge.$PLAN
- $KORR
REGELN
fi

B=$(git -C "$P" branch --show-current 2>/dev/null)
if [ -f "$P/HQ.md" ] && [ ! -L "$P/HQ.md" ] && { case "$(basename "$P")|$B" in hq-*|*"|hq-"*|*"/hq-"*) true ;; *) false ;; esac; }; then
  echo "🏠 HQ-Anker${QUELLE:+ ($QUELLE)} – Stand aus HQ.md (du bist diese HQ, halte HQ.md aktuell):"
  # Der Maschinenteil (zwischen den hq-stand-Marken, steht am Ende) wird immer vollständig geladen (eigene Grenze 4000 Bytes,
  # bei Überlauf „… und N weitere PRs“); der Handteil bekommt den Rest der 8000 Bytes (MIGRATE-032, Abnahme #48).
  HQA='<!-- hq-stand:anfang -->'; HQE='<!-- hq-stand:ende -->'; ANKER_MAX=8000; MASCH_MAX=4000; MASCH=""; MB=0
  if [ "$(grep -cxF -e "$HQA" "$P/HQ.md")" = 1 ] && [ "$(grep -cxF -e "$HQE" "$P/HQ.md")" = 1 ] \
     && [ "$(grep -nxF -e "$HQA" "$P/HQ.md" | cut -d: -f1)" -lt "$(grep -nxF -e "$HQE" "$P/HQ.md" | cut -d: -f1)" ]; then
    MASCH=$(LC_ALL=C awk -v a="$HQA" -v e="$HQE" -v max="$MASCH_MAX" '
      st == 0 && $0 == a { st = 1; n = 0; next }
      st == 1 && $0 == e { st = 2; next }
      st == 1 { z[++n] = $0 }
      END {
        print a; rest = max - length(a) - length(e) - 160; used = 0; pr = 0; sonst = 0
        for (i = 1; i <= n; i++) {
          if (!ueber && used + length(z[i]) + 1 <= rest) { print z[i]; used += length(z[i]) + 1; continue }
          ueber = 1; if (z[i] ~ /^- PR #/) pr++; else sonst++
        }
        if (pr > 0) print "… und " pr " weitere PRs (Maschinenteil über " max " Bytes, vollständig: HQ.md)"
        if (sonst > 0) print "… und " sonst " weitere Zeilen (Maschinenteil über " max " Bytes, vollständig: HQ.md)"
        print e }' "$P/HQ.md" | LC_ALL=C tr -d '\000-\010\013\014\016-\037\177')
    MB=$(( $(printf '%s\n' "$MASCH" | wc -c) ))
    HAND=$(LC_ALL=C awk -v a="$HQA" -v e="$HQE" 'st == 0 && $0 == a { st = 1; next } st == 1 { if ($0 == e) st = 2; next } { print }' "$P/HQ.md")
  else
    HAND=$(cat "$P/HQ.md")
  fi
  REST=$((ANKER_MAX - MB)); [ "$REST" -gt 0 ] || REST=0
  printf '%s\n' "$HAND" | head -c "$REST" | LC_ALL=C tr -d '\000-\010\013\014\016-\037\177'
  GR=$(wc -c < "$P/HQ.md" | tr -d ' '); HB=$(printf '%s\n' "$HAND" | wc -c | tr -d ' ')
  [ "$HB" -gt "$REST" ] \
    && printf '\n(gekürzt) ⚠️ HQ.md hat %s Bytes, der Anker lädt %s: HQ.md kürzen – Erledigtes und alte Entscheidungen nach HQ-archiv.md (hq-Skill).\n' "$GR" "$ANKER_MAX"
  [ -z "$MASCH" ] || printf '%s\n' "$MASCH"
fi

if [ "$QUELLE" = compact ]; then
  AT="$P/.claude/state/active-ticket.txt"; T=""
  [ -L "$P/.claude" ] || [ -L "$P/.claude/state" ] || [ -L "$AT" ] || T=$(head -1 "$AT" 2>/dev/null | grep -E '^[A-Z][A-Z0-9]*-[0-9]+$')
  [ -n "$T" ] || T=$(git -C "$P" log -1 --format=%s 2>/dev/null | grep -oE '[A-Z][A-Z0-9]*-[0-9]+' | head -1)
  echo "🧭 Nach Compaction: Branch ${B:-?}${T:+ · Ticket $T}$([ -s "$P/BLOCKERS.md" ] && echo ' · BLOCKERS.md offen')"
  # Bau-Session (.claude/state/rolle: rolle=bau, ticket=<ID>): Ticket, Kriterien und Pfad des neuesten Berichts deterministisch
  # zurückgeben (MIGRATE-032, v4 P4). Nie über Symlinks lesen; vom Bericht nur der Pfad, nie der Inhalt.
  RD="$P/.claude/state/rolle"
  if [ -f "$RD" ] && [ ! -L "$RD" ] && [ ! -L "$P/.claude" ] && [ ! -L "$P/.claude/state" ] && [ "$(sed -n 's/^rolle=//p' "$RD" | head -1 | tr -d '[:space:]')" = bau ]; then
    BT=$(sed -n 's/^ticket=//p' "$RD" | head -1 | tr -d '[:space:]'); grep -qE '^[A-Z][A-Z0-9]*-[0-9]+$' <<<"$BT" || BT=""
    echo "🔨 Bau-Session nach Compaction${BT:+ · Ticket $BT}: Kriterien und Bericht neu laden, nicht aus dem Gedächtnis arbeiten."
    KR="$P/.claude/state/kriterien.md"
    if [ -f "$KR" ] && [ ! -L "$KR" ]; then echo "Akzeptanzkriterien (.claude/state/kriterien.md):"; head -c 4000 "$KR" | LC_ALL=C tr -d '\000-\010\013\014\016-\037\177'; echo; fi
    BD="$P/.claude/state/berichte"
    if [ -d "$BD" ] && [ ! -L "$BD" ]; then
      NB=$(ls -t "$BD" 2>/dev/null | head -20 | while IFS= read -r bf; do [ -f "$BD/$bf" ] && [ ! -L "$BD/$bf" ] && { printf '%s\n' "$bf"; break; }; done)
      [ -n "$NB" ] && echo "Neuester Bericht (nur Pfad, bei Bedarf lesen): .claude/state/berichte/$(printf '%s' "$NB" | LC_ALL=C tr -d '\000-\037\177')"
    fi
  fi
fi

# git-Hooks bei jedem Start prüfen; git-hook.sh sichern schreibt nur bei Unterschied (atomar per mv) und holt
# gelöschte Wrapper zurück. Keine Stand-Datei im Repo (ein fremdes Repo könnte sie als Symlink mitbringen).
[ -n "${CLAUDE_PLUGIN_ROOT:-}" ] && bash "$CLAUDE_PLUGIN_ROOT/hooks/git-hook.sh" sichern "$P" >/dev/null 2>&1

# 5. Verbrauchsbericht (PLUGIN-042): Messen läuft als eigener async-Hook. Wer keine HQ Work-Plugin hat (jeder
#    außer Justin, z. B. Patrick), sieht den Postausgang hier als eine Zeile; Justin nur in der HQ (usage-meldung.sh).
U="${USAGE_DATEN:-${CLAUDE_PLUGIN_DATA:-$HOME/.claude/work-convention}}/usage"
command -v gh > "$(dirname "$U")/gh-im-hook" 2>/dev/null   # für den Healthcheck: welches gh sehen die Hooks?
OPX=$(printf '%s' "${CLAUDE_PLUGIN_OPTION_OPERATOR:-$(envwert CURRENT_OPERATOR)}" | tr '[:upper:]' '[:lower:]')
if [ "$OPX" != justin ]; then
  for f in "$U/postausgang/"*.md; do [ -f "$f" ] || continue
    mkdir -p "$U/zugestellt" && echo "📊 $(head -1 "$f" | cut -c1-160) – Details: $U/zugestellt/$(basename "$f")" && mv "$f" "$U/zugestellt/"
  done
fi
exit 0
