#!/usr/bin/env bash
# Prüfer-Lauf des Tors (v4 P5, MIGRATE-033): ruft `claude` in EINEM Schritt auf, mit genau einer Wiederholung bei
# Rate-Limit oder Zeitlimit. Der Abbruch ist kein Urteil: beim zweiten Scheitern endet der Lauf mit abgebrochen=ja
# (Exit 0). urteil.sh wertet das als „abgebrochen“ (nie als bestanden, nie als „nicht bestanden“, keine Befunde), und der
# Endjob abnahme bleibt nicht grün, bis der Prüf-Lauf wiederholt wurde. Jeder andere Fehler: keine Wiederholung, Exit 1.
#
# Aufruf:  PROMPT="…" bash .github/abnahme/pruefer.sh <claude-Argumente…>
#   Die Argumente (--model, --effort, --max-turns, --permission-mode, --tools, --allowedTools, --disallowedTools,
#   --json-schema …) gehen 1:1 an `claude`; dazu kommen nur -p und --output-format json. Der Prompt kommt aus der Env
#   PROMPT über stdin (nie als Argument). Das Token (CLAUDE_CODE_OAUTH_TOKEN) kommt nur über die Umgebung.
# Env:     PROMPT (Pflicht), CLAUDE_CODE_OAUTH_TOKEN, PRUEFER_PAUSE (Sekunden vor der Wiederholung, Standard 60),
#          PRUEFER_ZEIT (optional: Zeitlimit je Versuch in Sekunden, nur wenn `timeout`/`gtimeout` da ist – sonst
#          deckt das Job-Zeitlimit beide Versuche; Exit 124 gilt immer als Zeitlimit).
# Ausgabe: $GITHUB_OUTPUT: structured_output=<JSON, eine Zeile>, structured_output_b64=<dasselbe als base64, eine Zeile>,
#          abgebrochen=ja|nein, versuche=<n>
#          $GITHUB_STEP_SUMMARY: total_cost_usd und num_turns je Versuch, bei Abbruch die Zeile "abgebrochen".
set -uo pipefail

OUT="${GITHUB_OUTPUT:-/dev/null}"
SUM="${GITHUB_STEP_SUMMARY:-/dev/null}"
PAUSE="${PRUEFER_PAUSE:-60}"
[ -n "${PROMPT:-}" ] || { echo "pruefer.sh: Env PROMPT fehlt." >&2; exit 2; }
command -v claude >/dev/null || { echo "pruefer.sh: claude nicht im PATH." >&2; exit 2; }
command -v jq >/dev/null || { echo "pruefer.sh: jq fehlt." >&2; exit 2; }

# Zeitlimit nur, wenn portabel machbar (GNU timeout oder gtimeout; macOS ohne beides läuft ohne eigenes Limit).
ZEIT=()
if [ -n "${PRUEFER_ZEIT:-}" ]; then
  if command -v timeout >/dev/null; then ZEIT=(timeout "$PRUEFER_ZEIT")
  elif command -v gtimeout >/dev/null; then ZEIT=(gtimeout "$PRUEFER_ZEIT"); fi
fi

TMPD=$(mktemp -d); trap 'rm -rf "$TMPD"' EXIT
O="$TMPD/stdout"; E="$TMPD/stderr"

# Ergebnisobjekt aus der claude-Ausgabe (Objekt oder Liste von Meldungen); leer, wenn kein gültiges JSON.
ergebnis() {
  jq -c 'if type=="array" then (map(select(type=="object" and .type=="result")) | last // empty)
         elif type=="object" then . else empty end' "$O" 2>/dev/null | tail -n 1
}

# Ein Versuch: Exit-Code von claude (124 = Zeitlimit).
versuch() {
  : > "$O"; : > "$E"
  printf '%s' "$PROMPT" | ${ZEIT[@]+"${ZEIT[@]}"} claude -p --output-format json "$@" >"$O" 2>"$E"
}

# Rate-Limit nur aus der echten Fehlermeldung (nie aus beliebigem Text oder Hex-IDs mit „429“): Das Ergebnisobjekt ist
# ein Fehler (is_error=true oder subtype beginnt mit error) und sein Meldungstext ist „API Error: 429 …“ oder ein
# Fehlerobjekt mit "type":"rate_limit_error" bzw. "status":429; ohne Ergebnisobjekt gilt nur eine stderr-Zeile, die mit
# „API Error: 429“ beginnt oder „rate_limit_error“ als Fehlertyp nennt. Wird der Exit-Code nicht geprüft, ist das
# Aufrufers Sache: rate_limit gilt nur nach einem Exit ≠ 0 (siehe Schleife).
rate_limit() {
  local r; r=$(ergebnis || true)
  if [ -n "$r" ]; then
    jq -e '(.is_error == true or ((.subtype // "") | startswith("error")))
           and ((.result // "") | tostring
                | test("^API Error: *429([^0-9]|$)|\"type\" *: *\"rate_limit_error\"|\"status\" *: *429([^0-9]|$)"))' <<<"$r" >/dev/null 2>&1
  else
    grep -Eqs '^(API Error: *429([^0-9]|$)|.*"type" *: *"rate_limit_error"|rate_limit_error( |:|$))' "$E"
  fi
}

n=0; rc=0; res=""
while [ "$n" -lt 2 ]; do
  n=$((n + 1))
  versuch "$@"; rc=$?
  res=$(ergebnis || true)
  if [ -n "$res" ]; then
    kosten=$(jq -r '.total_cost_usd // "unbekannt"' <<<"$res" 2>/dev/null || echo unbekannt)
    turns=$(jq -r '.num_turns // "unbekannt"' <<<"$res" 2>/dev/null || echo unbekannt)
    printf -- '- Prüfer-Versuch %s: total_cost_usd=%s num_turns=%s (Exit %s)\n' "$n" "$kosten" "$turns" "$rc" >> "$SUM"
  else
    printf -- '- Prüfer-Versuch %s: ohne Ergebnis (Exit %s)\n' "$n" "$rc" >> "$SUM"
  fi
  [ "$rc" -eq 0 ] && break
  if [ "$rc" -eq 124 ]; then grund="Zeitlimit"
  elif rate_limit; then grund="Rate-Limit"
  else
    echo "pruefer.sh: claude endete mit Exit $rc (kein Rate-Limit, keine Wiederholung)." >&2
    tail -n 5 "$E" >&2
    exit 1
  fi
  echo "pruefer.sh: Versuch $n abgebrochen ($grund)." >&2
  if [ "$n" -lt 2 ]; then echo "pruefer.sh: eine Wiederholung nach ${PAUSE}s." >&2; sleep "$PAUSE"; fi
done

if [ "$rc" -ne 0 ]; then
  { echo "abgebrochen=ja"; echo "versuche=$n"; } >> "$OUT"
  printf '\n**Prüfer abgebrochen** (zweimal Rate-Limit oder Zeitlimit): kein Urteil, der Prüf-Lauf muss wiederholt werden.\n' >> "$SUM"
  echo "pruefer.sh: abgebrochen nach $n Versuchen (kein Urteil)." >&2
  exit 0
fi

so=$(jq -c '.structured_output // empty' <<<"$res" 2>/dev/null || true)
if [ -z "$so" ]; then
  echo "pruefer.sh: claude lieferte kein structured_output." >&2
  exit 1
fi
# MIGRATE-038: GitHub verwirft Job-Outputs, die es für ein Geheimnis hält („Skip output … since it may contain secret“).
# Welcher Wert anschlägt, ist von außen nicht feststellbar; darum geht das Ergebnis zusätzlich als base64 (eine Zeile,
# ohne Umbruch) auf den Weg. Die Zeile structured_output= bleibt für den Job pruefung (Abnahme).
b64=$(printf '%s' "$so" | base64 | tr -d '\n')
{ echo "structured_output=$so"; echo "structured_output_b64=$b64"; echo "abgebrochen=nein"; echo "versuche=$n"; } >> "$OUT"
echo "pruefer.sh: fertig nach $n Versuch(en)."
exit 0
