#!/usr/bin/env bash
# =============================================================================
# hq-alt.sh — Ordner einer abgelösten HQ sichern und aufräumen (Skill hq, „Wechsel“)
#
# Aufrufe, immer aus dem eigenen Worktree heraus:
#   hq-alt.sh sichern              alte HQ, Schritt 9: offene Dateien sichern, Worktree säubern
#   hq-alt.sh zurueck <Sicherung>  eine Sicherung in den aktuellen Worktree zurückspielen
#   hq-alt.sh loeschen             neue HQ, 3a: Ordner der Vorgängerin prüfen, .claude sichern, entfernen
#   hq-alt.sh aufraeumen           neue HQ, 3a: Sicherungen dieses Projekts älter als 30 Tage löschen
#   hq-alt.sh positivliste <Ordner>  nur die Prüfung der ignorierten Dateien (für Tests)
#
# Exit 0 = erledigt. Sonst steht der Grund auf stderr („hq-alt: …“), und es wurde
# nichts gelöscht. Es wird nichts eingesetzt: Die Projektkennung steht in Zeile 2 von
# HQ.md bzw. HQ.alt.md (`· Projekt: <kennung>`), den alten Ordner findet das Skript selbst.
# Läuft mit bash 3.2 (macOS) und neuer, ohne Perl.
# =============================================================================
set -u
export LC_ALL=C

fail() { printf 'hq-alt: %s\n' "$*" >&2; exit 1; }
TMPD="$(mktemp -d)" || fail "mktemp gescheitert"
trap 'rm -rf "$TMPD"' EXIT

# Kennung aus Zeile 2 lesen und prüfen (^[a-z0-9][a-z0-9-]*$). Ausgabe: Kennung.
projekt() {
  local p
  [ -f "$1" ] || return 1
  p="$(sed -n '2{s/.*Projekt: //;s/ .*//;p;}' "$1")" || return 1
  case "$p" in ''|-*) return 1 ;; esac
  [ "$(printf '%s.' "$p" | tr -d 'a-z0-9-')" = . ] || return 1
  printf '%s' "$p"
}

# Datei mit NUL-getrennten Namen enthält keinen Zeilenumbruch in einem Namen.
ohne_nl() { tr -d '\n' < "$1" | cmp -s - "$1"; }

# Keine Datei als assume-unchanged (Kleinbuchstabe) oder skip-worktree (S) markiert:
# solche Änderungen sieht git status nicht, reset bzw. Löschen würde sie still verwerfen.
ohne_markierte() {
  git -C "$1" ls-files -v > "$TMPD/v" || return 1
  command grep -qE '^([a-z]|S) ' "$TMPD/v"; [ $? -eq 1 ]
}

# Keine laufende Operation und keine offenen Konflikte im Worktree $1.
ohne_operation() {
  local f g
  [ -z "$(git -C "$1" ls-files -u)" ] || return 1
  for f in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-merge rebase-apply sequencer; do
    g="$(git -C "$1" rev-parse --path-format=absolute --git-path "$f")" || return 1
    [ ! -e "$g" ] || return 1
  done
}

# Keine ignorierte Datei bzw. kein ignorierter Ordner kollidiert mit einem Pfad aus HEAD
# (gleicher Pfad, Eltern- oder Kindpfad). reset --hard würde sie sonst still überschreiben.
# Vergleich ohne Groß-/Kleinschreibung (APFS/NTFS unterscheiden sie nicht). Trenner ist eine
# Leerzeile: ein leerer Dateiname kann nicht vorkommen.
ohne_kollision() {
  local k
  git -C "$1" ls-tree -r -z --name-only HEAD > "$TMPD/kopf" || return 1
  git -C "$1" ls-files -z -o -i --exclude-standard --directory > "$TMPD/ign" || return 1
  ohne_nl "$TMPD/kopf" && ohne_nl "$TMPD/ign" || { printf 'hq-alt: Dateiname mit Zeilenumbruch\n' >&2; return 1; }
  k="$({ tr '\0' '\n' < "$TMPD/kopf"; echo; tr '\0' '\n' < "$TMPD/ign"; } | awk '
    !i && $0 == "" { i = 1; next }
    { $0 = tolower($0) }
    !i { t[$0] = 1; p = $0; while (sub(/\/[^\/]*$/, "", p)) d[p] = 1; next }
    { x = $0; sub(/\/$/, "", x); if ((x in t) || (x in d)) { print x; exit }
      p = x; while (sub(/\/[^\/]*$/, "", p)) if (p in t) { print x; exit } }')" || return 1
  [ -z "$k" ] || { printf 'hq-alt: ignorierte Datei kollidiert mit HEAD-Pfad: %s\n' "$k" >&2; return 1; }
}

# grep arbeitet wirklich NUL-getrennt mit -z, -i und -v (ein grep ohne -z, etwa ugrep, scheitert hier).
grep_probe() {
  [ "$(printf 'x/.ENV\0y\0' | command grep -ziE '(^|/)\.env$' | tr '\0' '\n')" = x/.ENV ] &&
  [ "$(printf 'x/.env\0y\0' | command grep -zvE '\.env$' | tr '\0' '\n')" = y ]
}

# Positivliste: Ignorierte Dateien im Ordner $1 sind nur erlaubte, keine Geheimnisse, kein fremdes Repo.
positivliste() {
  local L="$TMPD/pos" M="$TMPD/pos2"
  git -C "$1" ls-files -z -o -i --exclude-standard > "$L" || return 1
  grep_probe || { printf 'hq-alt: grep arbeitet nicht mit -z\n' >&2; return 1; }
  ohne_nl "$L" || { printf 'hq-alt: Dateiname mit Zeilenumbruch\n' >&2; return 1; }
  command grep -zqE '/$' "$L"; [ $? -eq 1 ] || { printf 'hq-alt: verschachteltes Repo im Ordner\n' >&2; return 1; }
  command grep -zvE '^(HQ\.alt\.md|\.claude/settings\.local\.json)$|^\.claude/state/|(^|/)(__pycache__|\.pytest_cache|node_modules|\.venv)/' "$L" > "$M"
  [ $? -le 1 ] && [ ! -s "$M" ] || { printf 'hq-alt: ignorierte Dateien außerhalb der Positivliste\n' >&2; return 1; }
  command grep -zqiE '(^|/)(\.env[^/]*|\.dev\.vars|\.npmrc|\.netrc|\.pypirc|\.git-credentials|credentials\.json|key\.properties|id_rsa[^/]*|id_ed25519[^/]*)$' "$L"
  [ $? -eq 1 ] || { printf 'hq-alt: Geheimnis-Datei im Ordner\n' >&2; return 1; }
  command grep -ziE '\.(pem|key|p12|pfx|p8|jks|keystore)$' "$L" > "$M"; [ $? -le 1 ] || return 1
  command grep -zqviE '(^|/)node_modules/|(^|/)\.venv/(lib|Lib)/([^/]+/)?site-packages/' "$M"
  [ $? -eq 1 ] || { printf 'hq-alt: Schlüsseldatei im Ordner\n' >&2; return 1; }
}

# Worktree-Wert aus git worktree list --porcelain: $1 = Ordner, $2 = Feld (HEAD|branch)
wt_feld() {
  git worktree list --porcelain | W="$1" F="$2" awk '
    $1 == "worktree" { n++; t = (substr($0, 10) == ENVIRON["W"] && n > 1) }
    t && $1 == ENVIRON["F"] { sub(/^[^ ]+ /, ""); sub(/^refs\/heads\//, ""); print; exit }'
}

sichern() {
  local top p B
  top="$(git rev-parse --show-toplevel)" || fail "kein git-Worktree"
  cd "$top" || fail "cd $top"
  [ -f HQ.alt.md ] || fail "HQ.alt.md fehlt (erst Schritt 3)"
  p="$(projekt HQ.alt.md)" || fail "Zeile 2 von HQ.alt.md hat keine gültige '· Projekt: <kennung>'"
  ohne_operation . || fail "Konflikte offen oder Merge/Cherry-Pick/Revert/Rebase läuft"
  ohne_markierte . || fail "Dateien als assume-unchanged/skip-worktree markiert"
  # Kollision vor jeder Änderung prüfen (auch vor dem Lösen der git-add-N-Einträge)
  ohne_kollision . || fail "Abbruch vor dem Sichern, nichts geändert"
  B="$HOME/.claude/backups/$p-hq-alt-$(date +%Y%m%d-%H%M%S)"
  mkdir -p "$HOME/.claude/backups" && mkdir -m 700 "$B" || fail "Sicherungsordner $B nicht anlegbar (gibt es ihn schon?)"
  rueck() { # vor dem Säubern gescheitert: git-add-N-Einträge wieder vormerken, Teilsicherung entfernen
    [ ! -s "$B/ita.liste" ] || git add -N -f --pathspec-from-file="$B/ita.liste" --pathspec-file-nul 2>/dev/null
    rm -rf "$B"; fail "$1"; }
  git rev-parse HEAD > "$B/basis" && git branch --show-current > "$B/branch" || rueck "Stand nicht lesbar"
  git update-index -q --refresh >/dev/null 2>&1
  git diff-files --name-only -z --diff-filter=A > "$B/ita.liste" || rueck "git add -N-Einträge nicht lesbar"
  [ ! -s "$B/ita.liste" ] || git update-index --force-remove -z --stdin < "$B/ita.liste" || rueck "git add -N-Einträge nicht lösbar"
  git diff-index --cached -p --binary HEAD > "$B/index.patch" || rueck "index.patch"
  [ ! -s "$B/index.patch" ] || git apply --check --cached -R --binary "$B/index.patch" || rueck "index.patch nicht umkehrbar"
  git diff-files -p --binary > "$B/arbeitsbaum.patch" || rueck "arbeitsbaum.patch"
  [ ! -s "$B/arbeitsbaum.patch" ] || git apply --check -R --binary "$B/arbeitsbaum.patch" || rueck "arbeitsbaum.patch nicht umkehrbar"
  git ls-files -z --others --exclude-standard > "$B/neu.liste" || rueck "neu.liste"
  cat "$B/neu.liste" "$B/ita.liste" > "$B/tar.liste" && tar --null -T "$B/tar.liste" -cf "$B/neu.tar" && tar -tf "$B/neu.tar" >/dev/null || rueck "neu.tar"
  # Erst clean (mit dem aktuellen Ausschluss), dann reset: Dateien, die nur eine nicht committete
  # .gitignore ausschloss, bleiben so liegen, und die Abschlussprüfung bricht ab.
  git clean -fdq -e HQ.alt.md || fail "git clean gescheitert (Sicherung in $B)"
  git -c submodule.recurse=false reset -q --hard HEAD || fail "git reset gescheitert (Sicherung in $B)"
  [ -z "$(git status --porcelain -uall --ignore-submodules=none)" ] || fail "Worktree nach dem Säubern nicht sauber (Sicherung in $B): $(git status --porcelain -uall | head -3 | tr '\n' ' ')"
  printf 'hq-alt: gesichert in %s\n' "$B"
}

zurueck() {
  local B="${1:-}"
  [ -n "$B" ] && [ -d "$B" ] || fail "Sicherungsordner fehlt: zurueck <Ordner>"
  cd "$(git rev-parse --show-toplevel)" || fail "kein git-Worktree"
  if [ -e "$B/arbeitsbaum.patch" ]; then
    [ ! -s "$B/index.patch" ] || git apply --index --whitespace=nowarn --binary "$B/index.patch" || fail "index.patch"
    [ ! -s "$B/arbeitsbaum.patch" ] || git apply --whitespace=nowarn --binary "$B/arbeitsbaum.patch" || fail "arbeitsbaum.patch"
  else # Sicherungen bis 2.10.1: aenderungen.patch (HEAD -> Arbeitsbaum)
    [ ! -s "$B/index.patch" ] || git apply --cached --binary "$B/index.patch" || fail "index.patch"
    [ ! -s "$B/aenderungen.patch" ] || git apply --whitespace=nowarn --binary "$B/aenderungen.patch" || fail "aenderungen.patch"
  fi
  tar -xf "$B/neu.tar" || fail "neu.tar"
  [ ! -s "$B/ita.liste" ] || git add -N -f --pathspec-from-file="$B/ita.liste" --pathspec-file-nul || fail "git add -N"
  printf 'hq-alt: zurückgespielt aus %s\n' "$B"
}

loeschen() {
  local T p W d n h b ref s out C
  T="$(git rev-parse --show-toplevel)" || fail "kein git-Worktree"
  p="$(projekt "$T/HQ.md")" || fail "Zeile 2 der eigenen HQ.md hat keine gültige '· Projekt: <kennung>'"
  # Alter Ordner: genau ein Worktree (nicht Haupt-Checkout, nicht der eigene) mit HQ.alt.md
  # dieses Projekts und ohne HQ.md. Andere Projekte im selben Repo sind nie Kandidaten.
  W=""; n=0
  while IFS= read -r d; do
    if [ "$d" != "$T" ] && [ -f "$d/HQ.alt.md" ] && [ ! -e "$d/HQ.md" ] && [ "$(projekt "$d/HQ.alt.md")" = "$p" ]; then
      W="$d"; n=$((n + 1))
    fi
  done <<EOF
$(git worktree list --porcelain | awk '$1 == "worktree" { k++; if (k > 1) print substr($0, 10) }')
EOF
  [ "$n" -eq 1 ] || fail "nicht genau ein alter HQ-Ordner des Projekts $p gefunden ($n)"
  [ "$(sed -n '2{s/.*Worktree: //;s/ · .*//;p;}' "$W/HQ.alt.md")" = "$W" ] || fail "Zeile 2 von $W/HQ.alt.md nennt einen anderen Pfad"
  h="$(wt_feld "$W" HEAD)"; [ -n "$h" ] || fail "HEAD von $W nicht lesbar"
  b="$(wt_feld "$W" branch)"
  if [ -z "$b" ]; then # detached HEAD: Branch aus Zeile 2 nur bei gleichem Commit
    b="$(sed -n '2{s/.*Branch: //;s/ .*//;p;}' "$W/HQ.alt.md")"
    { git check-ref-format --branch "$b" >/dev/null 2>&1 && [ "$(git rev-parse --verify -q "refs/heads/$b")" = "$h" ]; } || b=""
  fi
  ohne_markierte "$W" || fail "in $W sind Dateien als assume-unchanged/skip-worktree markiert"
  ohne_operation "$W" || fail "in $W sind Konflikte offen oder es läuft eine Operation"
  s="$(git -C "$W" status --porcelain -uall --ignore-submodules=none)" || fail "git status in $W"
  [ -z "$s" ] || fail "$W hat offene Änderungen"
  git fetch -q --prune 2>/dev/null || :   # scheitert er, gelten die vorhandenen Remote-Stände
  ref="${b:+refs/heads/$b}"; ref="${ref:-$h}"
  out="$(git log "$ref" --not --remotes --oneline --)" || fail "git log $ref"
  [ -z "$out" ] || fail "$ref hat ungepushte Commits"
  positivliste "$W" || fail "ignorierte Dateien in $W verhindern das Löschen"
  if [ -d "$W/.claude" ]; then # settings.local.json kann Tokens enthalten, state/ Zähler
    C="$HOME/.claude/backups/$p-hq-alt-claude-$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$HOME/.claude/backups" && mkdir -m 700 "$C" && tar -C "$W" -cf "$C/claude.tar" .claude && tar -tf "$C/claude.tar" >/dev/null || fail ".claude nicht gesichert"
  fi
  git worktree remove "$W" || fail "git worktree remove $W"
  if [ -n "$b" ]; then git branch -d "$b" || fail "Ordner entfernt, Branch $b nicht gelöscht"; fi
  printf 'hq-alt: %s entfernt%s\n' "$W" "${b:+, Branch $b gelöscht}"
}

aufraeumen() {
  local T p
  T="$(git rev-parse --show-toplevel)" || fail "kein git-Worktree"
  p="$(projekt "$T/HQ.md")" || fail "Zeile 2 der eigenen HQ.md hat keine gültige '· Projekt: <kennung>'"
  [ -d "$HOME/.claude/backups" ] || return 0
  find "$HOME/.claude/backups" -maxdepth 1 -type d -name "$p-hq-alt-*" -mtime +30 -exec rm -r {} +
}

case "${1:-}" in
  sichern) sichern ;;
  zurueck) zurueck "${2:-}" ;;
  loeschen) loeschen ;;
  aufraeumen) aufraeumen ;;
  positivliste) [ -n "${2:-}" ] || fail "positivliste <Ordner>"; positivliste "$2" || exit 1 ;;
  *) fail "Aufruf: hq-alt.sh sichern | zurueck <Sicherung> | loeschen | aufraeumen | positivliste <Ordner>" ;;
esac
