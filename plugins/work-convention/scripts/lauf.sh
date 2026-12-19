#!/usr/bin/env bash
# lauf.sh <label> [--daten echt] -- <befehl …>  –  Befehl ausführen, Kurzbericht statt Ausgabeflut (v4 P3, MIGRATE-031).
# Exit = Exit des Befehls (pipefail). Bericht höchstens 60 Zeilen: HEAD-SHA, Worktree-Status, Befehl, Exit, Dauer, Zähler,
# Fehlerzeilen, Log-Hash. Volllog (redigiert nach den Mustern der Secret-Wache in guards.sh) unter $CLAUDE_PLUGIN_DATA/laeufe
# (Ordner 0700, Datei 0600 mit zufälligem Namen per mktemp), Logs älter als 7 Tage werden bei jedem Lauf gelöscht.
# Gehört BASIS oder der Log-Ordner einem anderen Nutzer oder ist ein Symlink, bricht lauf.sh mit Exit 2 ab, der Befehl läuft nicht.
# Ein roter Lauf gibt Exit ≠ 0: Claude Code meldet den Bash-Aufruf als Fehlschlag, das PostToolUse(Failure)-Hook zählt
# genau einen Schritt des Solver-Zählers; ein grüner Lauf setzt ihn zurück (hooks/post-tool-state.sh).
# --daten echt: echte Kundendaten im Spiel – im Bericht und im Log keine Ausgabezeilen, nur Exit, Zähler und Testnamen („FAIL: <name>“).
# Runde 8 (MIGRATE-032): Die Ausgabe wird per Pipe geschwärzt, bevor sie die Platte erreicht (keine Roh-Datei, auch nicht kurzzeitig);
# die Zeile „Befehl:“ und das Label werden mit denselben Mustern geschwärzt. Ist im Projekt .claude/state/rolle mit rolle=bau
# vorhanden, liegt eine Kopie des Kurzberichts unter .claude/state/berichte/<STAMP>-<label>.md (session-start.sh liest sie nach Compact).
set -uo pipefail

# Redaktion nach den Mustern der Secret-Wache (guards.sh: GEHEIM + Schlüsselkopf); ein Sicherheitsnetz, kein Freibrief
GEHEIM='sk-[A-Za-z0-9_-]{20,}|xoxb-[0-9]{10,}-[A-Za-z0-9]{20,}|xox[aprs]-[0-9A-Za-z-]{20,}|xapp-[0-9]-[A-Za-z0-9-]{20,}|gh[pousr]_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{50,}|AIza[0-9A-Za-z_-]{35}|AKIA[0-9A-Z]{16}|[rs]k_(live|test)_[A-Za-z0-9]{24,}|pk_[0-9]{6,}_[A-Z0-9]{30,}|glpat-[A-Za-z0-9_-]{20}|-----BEGIN ([A-Z]+ )?PRIVATE KEY-----'
# Privater Schlüssel (Runde 9): nicht nur die Kopfzeile, der ganze Block von -----BEGIN … PRIVATE KEY----- bis -----END … PRIVATE KEY-----
# wird durch eine Zeile ersetzt; fehlt END, gilt alles bis zum Ausgabeende als Schlüssel. Weiter in der Pipe (keine Roh-Datei).
# Die Skriptteile stehen einzeln (-e), damit BSD-sed (macOS) die Sprungmarke und die Klammern ebenso liest wie GNU-sed.
schwaerzen() {
  LC_ALL=C sed -E \
    -e '/-----BEGIN ([A-Z]+ )?PRIVATE KEY-----/{' \
    -e ':schluessel' \
    -e '/-----END ([A-Z]+ )?PRIVATE KEY-----/!{' \
    -e '$!{' \
    -e 'N' \
    -e 'b schluessel' \
    -e '}' \
    -e '}' \
    -e 's/-----BEGIN ([A-Z]+ )?PRIVATE KEY-----.*-----END ([A-Z]+ )?PRIVATE KEY-----/[REDIGIERT: privater Schlüssel]/' \
    -e 's/-----BEGIN ([A-Z]+ )?PRIVATE KEY-----.*$/[REDIGIERT: privater Schlüssel]/' \
    -e '}' \
    -e "s#($GEHEIM)#[REDIGIERT]#g"
}

fehler() { printf 'lauf.sh: %s\n' "$*" >&2; exit 2; }
LABEL="${1:-}"; [ -n "$LABEL" ] && [ "$LABEL" != -- ] || fehler "Aufruf: lauf.sh <label> [--daten echt] -- <befehl …>"
LABEL=$(printf '%s' "$LABEL" | schwaerzen)
shift
ECHT=""
while [ $# -gt 0 ] && [ "$1" != -- ]; do
  case "$1" in
    --daten) [ "${2:-}" = echt ] || fehler "--daten kennt nur »echt«"; ECHT=1; shift 2 ;;
    *) fehler "unbekanntes Argument: $1" ;;
  esac
done
[ "${1:-}" = -- ] || fehler "»--« vor dem Befehl fehlt"
shift
[ $# -gt 0 ] || fehler "kein Befehl nach »--«"

# Label: nie ein Pfad (nur Buchstaben, Ziffern, _ und -)
SAUBER=$(printf '%s' "$LABEL" | LC_ALL=C tr -c 'A-Za-z0-9_-' '_' | cut -c1-40); [ -n "$SAUBER" ] || SAUBER=lauf

# Log-Ordner: $CLAUDE_PLUGIN_DATA/laeufe, sonst außerhalb des Projekts im Temp-Verzeichnis
if [ -n "${CLAUDE_PLUGIN_DATA:-}" ]; then BASIS="$CLAUDE_PLUGIN_DATA"; else BASIS="${TMPDIR:-/tmp}/work-convention-$(id -u 2>/dev/null || echo 0)"; fi
LD="$BASIS/laeufe"
LOG=""
# BASIS und Log-Ordner müssen dem aufrufenden Nutzer gehören und dürfen kein Symlink sein (sonst könnte ein anderer Nutzer
# per vorab angelegtem Ordner oder Symlink im Temp-Verzeichnis Logs mitlesen oder umlenken): sonst Abbruch, der Befehl läuft nicht.
eigen() { [ -d "$1" ] && [ -O "$1" ] && [ ! -L "$1" ]; }
umask 077; mkdir -p "$LD" 2>/dev/null
eigen "$BASIS" && eigen "$LD" || fehler "Abbruch, der Befehl wurde nicht ausgeführt: Log-Ordner $LD fehlt, gehört nicht dir oder ist ein Symlink (BASIS $BASIS)"
chmod 700 "$BASIS" "$LD" 2>/dev/null
find "$LD" -type f -name 'lauf-*' -mmin +10080 -delete 2>/dev/null   # älter als 7 Tage
STAMP=$(date -u +%Y%m%dT%H%M%SZ)
LOG=$(mktemp "$LD/lauf-$STAMP-$SAUBER-XXXXXX" 2>/dev/null) || fehler "Log-Datei in $LD nicht anlegbar"   # kein vorhersagbarer Name

# HEAD und Worktree-Status vor dem Lauf
if git rev-parse --git-dir >/dev/null 2>&1; then
  HEAD_=$(git rev-parse --short=10 HEAD 2>/dev/null || echo "ohne Commit")
  BRANCH=$(git symbolic-ref --short -q HEAD 2>/dev/null || echo "losgelöst")
  GEAENDERT=$(git status --porcelain 2>/dev/null | wc -l | tr -d ' ')
  if [ "$GEAENDERT" = 0 ]; then WT="sauber"; else WT="geändert ($GEAENDERT Dateien)"; fi
else
  HEAD_="kein Git-Arbeitsbaum"; BRANCH="-"; WT="unbekannt (kein Git)"
fi

# Befehl einzeilig und gekürzt (jedes Argument höchstens 60 Zeichen), damit auch lange »bash -c«-Skripte lesbar bleiben
BEFEHL=""
for a in "$@"; do
  a=$(printf '%s' "$a" | tr '\n\t' '  ' | schwaerzen)   # erst schwärzen, dann kürzen (ein gekürztes Token würde das Muster nicht mehr treffen)
  [ "${#a}" -le 60 ] || a="${a:0:40}…"
  BEFEHL="$BEFEHL $a"
done
BEFEHL="${BEFEHL# }"; [ "${#BEFEHL}" -le 240 ] || BEFEHL="${BEFEHL:0:240}…"

# Lauf
T0=$SECONDS
# Die Ausgabe geht per Pipe durch die Redaktion, bevor sie die Platte erreicht; Exit des Befehls aus PIPESTATUS.
if [ -n "$ECHT" ]; then
  # echte Daten: nur die Testnamen aus „FAIL: <name>“ bleiben, nichts sonst aus der Ausgabe (awk liest bis zum Ende,
  # damit der Befehl kein SIGPIPE bekommt)
  "$@" 2>&1 </dev/null | LC_ALL=C sed -n 's/^.*FAIL: *\([A-Za-z0-9_.:/-]*\).*$/FAIL: \1/p' | awk 'NR <= 200' > "$LOG"
  RC=${PIPESTATUS[0]}
else
  "$@" 2>&1 </dev/null | schwaerzen > "$LOG"
  RC=${PIPESTATUS[0]}
fi
DAUER=$((SECONDS - T0))
chmod 600 "$LOG" 2>/dev/null
if command -v sha256sum >/dev/null 2>&1; then HASH=$(sha256sum "$LOG" | cut -c1-64); else HASH=$(shasum -a 256 "$LOG" | cut -c1-64); fi
ZEILEN=$(wc -l < "$LOG" | tr -d ' ')

# Kurzbericht (erst in eine Variable, damit er für Bau-Sessions zusätzlich als Datei abgelegt werden kann)
BERICHT=$(
  printf '== lauf: %s ==\n' "$LABEL"
  printf 'HEAD: %s (%s)\n' "$HEAD_" "$BRANCH"
  printf 'Worktree: %s\n' "$WT"
  printf 'Befehl: %s\n' "$BEFEHL"
  if [ "$RC" = 0 ]; then
    printf 'Exit: 0 (grün)\n'
  else
    printf 'Exit: %s (rot)\n' "$RC"
  fi
  printf 'Dauer: %s s\n' "$DAUER"
  if [ "$RC" = 0 ]; then printf 'Zähler: grün, der Solver-Zähler wird zurückgesetzt\n'; else printf 'Zähler: rot, ein Schritt im Solver-Zähler (PostToolUse-Hook)\n'; fi
  if [ -n "$ECHT" ]; then
    printf 'Daten: echt, keine Ausgabezeilen im Bericht und im Log\n'
    if [ "$RC" != 0 ]; then
      printf 'Testnamen:\n'; head -n 25 "$LOG" | sed 's/^/  /'
      [ "$ZEILEN" -le 25 ] || printf '  … und %s weitere\n' "$((ZEILEN - 25))"
    fi
  else
    if [ "$RC" != 0 ]; then
      FEHLERZ=$(grep -nE '(^|[^A-Za-z])(FAIL|FAILED|ERROR|Error|error:|Traceback|AssertionError|not ok|✘|✗)' "$LOG" 2>/dev/null | cut -c1-200)
      if [ -n "$FEHLERZ" ]; then
        N=$(printf '%s\n' "$FEHLERZ" | wc -l | tr -d ' ')
        printf 'Fehlerzeilen (%s):\n' "$N"; printf '%s\n' "$FEHLERZ" | head -n 25 | sed 's/^/  /'
        [ "$N" -le 25 ] || printf '  … und %s weitere im Volllog\n' "$((N - 25))"
      fi
    fi
    printf 'Ende der Ausgabe (%s Zeilen insgesamt):\n' "$ZEILEN"
    tail -n 8 "$LOG" | cut -c1-200 | sed 's/^/  /'
  fi
  printf 'Log: %s\n' "$LOG"
  printf 'Log-Hash: %s\n' "${HASH:0:16}"
)
printf '%s\n' "$BERICHT"

# Bau-Session (.claude/state/rolle mit rolle=bau): Kopie des Kurzberichts (nie des Volllogs) unter .claude/state/berichte/,
# damit session-start.sh sie nach Compact findet. Gleiche Prüfungen wie dort: keine Symlinks auf dem Weg. Ohne rolle=bau passiert nichts.
PTOP=$(git rev-parse --show-toplevel 2>/dev/null) || PTOP=""
if [ -n "$PTOP" ]; then
  RD="$PTOP/.claude/state/rolle"
  if [ -f "$RD" ] && [ ! -L "$RD" ] && [ ! -L "$PTOP/.claude" ] && [ ! -L "$PTOP/.claude/state" ] \
     && [ "$(sed -n 's/^rolle=//p' "$RD" 2>/dev/null | head -1 | tr -d '[:space:]')" = bau ]; then
    BD="$PTOP/.claude/state/berichte"
    if [ ! -L "$BD" ]; then
      mkdir -p "$BD" 2>/dev/null && [ -d "$BD" ] && [ ! -L "$BD" ] && [ -O "$BD" ] && chmod 700 "$BD" 2>/dev/null
      if [ -d "$BD" ] && [ ! -L "$BD" ]; then
        # set -C: kein Überschreiben (auch kein Folgen eines vorab gelegten Symlinks); bei Namensgleichheit Zähler anhängen
        for n in "" -2 -3 -4 -5 -6 -7 -8 -9; do
          ( set -C; printf '%s\n' "$BERICHT" > "$BD/$STAMP-$SAUBER$n.md" ) 2>/dev/null && break
        done
      fi
    fi
  fi
fi

# Exit des Befehls durchreichen
exit "$RC"
