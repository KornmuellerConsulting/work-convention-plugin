#!/usr/bin/env bash
# Urteil des Merge-Tors aus den strukturierten Ausgaben von Stufe 2 (fail-closed).
# Env: ABNAHME SECURITY (JSON oder leer), KLASSE, SECURITY_NOETIG (ja|nein)
set -uo pipefail
OUT="${GITHUB_OUTPUT:-/dev/stdout}"; SUM="${GITHUB_STEP_SUMMARY:-/dev/stderr}"
# Die Zusammenfassung ist öffentlich: Freitext der Prüfer gekürzt, Token-Muster geschwärzt.
schwaerzen() { sed -E 's/sk-ant-[A-Za-z0-9_-]+/[geschwärzt]/g; s/gh[pousr]_[A-Za-z0-9]{20,}/[geschwärzt]/g; s/github_pat_[A-Za-z0-9_]+/[geschwärzt]/g; s/AKIA[0-9A-Z]{16}/[geschwärzt]/g' | cut -c1-300; }
j() { jq -r "$2" <<<"${1:-}" 2>/dev/null; }
BEST=true; FREI=false; GRUND=()
[ "$(j "${ABNAHME:-}" '.pass == true')" = true ] || { BEST=false; GRUND+=("Abnahme: pass ist nicht true (oder keine Ausgabe)"); }
[ "$(j "${ABNAHME:-}" '[.kriterien[]? | select(.status != "erfuellt")] | length')" = 0 ] \
  || { BEST=false; GRUND+=("Abnahme: nicht jedes Kriterium erfüllt"); }
[ "$(j "${ABNAHME:-}" '(.kriterien // []) | length')" -ge 1 ] 2>/dev/null || { BEST=false; GRUND+=("Abnahme: keine Kriterien geprüft"); }
if [ "${SECURITY_NOETIG:-nein}" = ja ]; then
  A=$(j "${SECURITY:-}" '.ampel // empty')
  case "$A" in gruen|gelb) ;; *) BEST=false; GRUND+=("Security: Ampel ${A:-fehlt}") ;; esac
  [ "$(j "${SECURITY:-}" '.unbehebbar == true')" = true ] && FREI=true
fi
[ "$(j "${ABNAHME:-}" '.freigabe_noetig == true')" = true ] && FREI=true
[ "${KLASSE:-}" = tor ] && { FREI=true; GRUND+=("Klasse tor: Änderung am Merge-Tor braucht die Freigabe des Menschen"); }
[ "${SCHARF:-nein}" = ja ] && { FREI=true; GRUND+=("Migration oder SQL im PR: Merge kann scharf schalten, Freigabe des Menschen"); }
echo "bestanden=$BEST" >> "$OUT"; echo "freigabe=$FREI" >> "$OUT"
{
  echo "## Abnahme: $([ "$BEST" = true ] && echo BESTANDEN || echo NICHT BESTANDEN)"
  echo "Klasse: ${KLASSE:-?} · Freigabe nötig: $FREI"
  for g in ${GRUND[@]+"${GRUND[@]}"}; do echo "- $g"; done
  echo "### Kriterien"
  j "${ABNAHME:-}" '.kriterien[]? | "- [\(.status)] \(.kriterium) – \(.beleg // "")"'
  echo "### Befunde"
  j "${ABNAHME:-}" '.befunde[]? | "- " + .'
  j "${SECURITY:-}" '.befunde[]? | "- Security: " + .'
  echo "### Scharfschalten braucht ein Ja"
  j "${ABNAHME:-}" '.scharfschalten_ja[]? | "- " + .'
  echo "### Nicht geprüft"
  j "${ABNAHME:-}" '.nicht_geprueft[]? | "- " + .'
} | schwaerzen >> "$SUM"
echo "bestanden=$BEST freigabe=$FREI"
