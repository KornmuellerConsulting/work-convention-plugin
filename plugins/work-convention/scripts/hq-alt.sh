#!/usr/bin/env bash
# =============================================================================
# hq-alt.sh — Ordner einer abgelösten HQ in die Sicherung verschieben (Skill hq, „Wechsel“, 3a)
#
# Justin, 11.12.2026: „Ja, verschieben“ – der alte HQ-Ordner wird als Ganzes in die
# Sicherung verschoben, statt Teile zu sichern und den Rest zu löschen. Kein Sonderfall
# (ignorierte Dateien, .env, skip-worktree, verschachtelte Repos, ungepushte Commits …)
# kann so Daten kosten. Gelöscht wird erst nach 30 Tagen, mit der ganzen Sicherung.
#
# Aufrufe, immer aus dem eigenen Worktree der neuen HQ:
#   hq-alt.sh verschieben   alten HQ-Ordner nach ~/.claude/backups/hq-alt/<projekt>-hq-alt-<zeit>/ordner
#                           (ein abgebrochener Lauf wird beim nächsten Aufruf fortgesetzt)
#   hq-alt.sh aufraeumen    Sicherungen dieses Projekts älter als 30 Tage löschen
#
# Was git-seitig gesichert wird (gc-fest, unter refs/hq-alt/<sicherung>/):
#   head            HEAD-Commit des alten Worktrees
#   index           `git stash create` (Index und Arbeitsstand der versionierten Dateien, ändert nichts;
#                   gelingt nicht bei Konflikten oder index.lock – dafür gibt es blob/)
#   blob/<sha>      jeder gestagte Blob aus der kopierten Index-Datei, der nicht schon im HEAD-Baum
#                   steckt (auch Konflikt-Stufen 1–3); scheitert das Lesen, wird nichts verschoben
#   reflog/<sha>    jeder Commit aus dem HEAD-Reflog des alten Worktrees
# Der Verwaltungsordner (.git/worktrees/<name>, mit Reflog und Index) liegt zusätzlich als Kopie bei.
#
# Exit 0 = erledigt. Sonst steht der Grund auf stderr („hq-alt: …“). Läuft mit bash 3.2
# (macOS) und neuer, ohne Perl; aus zsh als `bash hq-alt.sh …` aufrufen.
# =============================================================================
set -u
export LC_ALL=C

fail() { printf 'hq-alt: %s\n' "$*" >&2; exit 1; }
warn() { printf 'hq-alt: %s\n' "$*" >&2; }
TMPD="$(mktemp -d)" || fail "mktemp gescheitert"
trap 'rm -rf "$TMPD"' EXIT

BR="$HOME/.claude/backups/hq-alt"       # eigener Ordner, nicht zwischen Claude Codes Sicherungen
BR_ALT="$HOME/.claude/backups"          # Ort der Sicherungen bis 2.10.1 (nur für aufraeumen)

# Kennung aus Zeile 2 lesen und prüfen (^[a-z0-9][a-z0-9-]*$). Ausgabe: Kennung.
projekt() {
  local p
  [ -f "$1" ] || return 1
  p="$(sed -n '2{s/.*Projekt: //;s/ .*//;p;}' "$1")" || return 1
  case "$p" in ''|-*) return 1 ;; esac
  [ "$(printf '%s.' "$p" | tr -d 'a-z0-9-')" = . ] || return 1
  printf '%s' "$p"
}

# git worktree list einmal lesen (-z, Rückgabewert geprüft), nach $TMPD/wl als Zeilen.
# Ein Pfad mit Zeilenumbruch führt zum Abbruch.
wl_lesen() {
  git worktree list --porcelain -z > "$TMPD/wl0" || fail "git worktree list gescheitert"
  tr -d '\n' < "$TMPD/wl0" | cmp -s - "$TMPD/wl0" || fail "Worktree-Pfad mit Zeilenumbruch"
  tr '\0' '\n' < "$TMPD/wl0" > "$TMPD/wl" || fail "git worktree list nicht lesbar"
}
# Alle Worktree-Pfade ($1=alle: mit Haupt-Checkout), ein Pfad je Zeile.
worktrees() { awk -v alle="${1:-}" '$1 == "worktree" { k++; if (alle != "" || k > 1) print substr($0, 10) }' "$TMPD/wl"; }
haupt() { awk '$1 == "worktree" { print substr($0, 10); exit }' "$TMPD/wl"; }
# Feld eines Worktrees: $1 = Ordner, $2 = Feld (HEAD|branch|locked|prunable)
wt_feld() {
  W="$1" F="$2" awk '
    $1 == "worktree" { n++; t = (substr($0, 10) == ENVIRON["W"] && n > 1) }
    t && $1 == ENVIRON["F"] { sub(/^[^ ]+ ?/, ""); sub(/^refs\/heads\//, ""); print ($0 == "" ? "ja" : $0); exit }' "$TMPD/wl"
}

# Gerätenummer eines Pfads (gleiches Laufwerk = mv benennt nur um). GNU zuerst, dann BSD/macOS.
geraet() {
  local d
  d="$(stat -c %d "$1" 2>/dev/null)" || d="$(stat -f %d "$1" 2>/dev/null)" || d=""
  case "$d" in ''|*[!0-9]*) return 1 ;; esac
  printf '%s' "$d"
}

# Commits unter refs/hq-alt/<name>/ festhalten, damit git gc sie nie verwirft.
# Alle Refs in EINER Transaktion (git update-ref --stdin, „create“ überschreibt nie etwas).
# Läuft aus der Wurzel des eigenen Worktrees (verschieben macht cd "$T"), sonst sähen
# ls-files/ls-tree nur einen Unterordner.
refs_sichern() { # $1 = Sicherungsname, $2 = alter Ordner, $3 = HEAD-Commit, $4 = Sicherungsordner
  local n="$1" W="$2" h="$3" B="$4" s c
  : > "$TMPD/refs" || return 1
  printf 'create refs/hq-alt/%s/head %s\n' "$n" "$h" >> "$TMPD/refs"
  # Gestagte Blobs aus der KOPIE der Index-Datei (geht auch bei Konflikt und index.lock).
  # Nur normale Dateien und Symlinks (keine Submodul-Commits), nur was nicht schon im HEAD-Baum steckt.
  if [ -f "$B/git-worktree/index" ]; then
    GIT_INDEX_FILE="$B/git-worktree/index" git ls-files -s > "$TMPD/idx" || { warn "Index-Kopie nicht lesbar"; return 1; }
    git ls-tree -r --full-tree "$h" > "$TMPD/kopf" || { warn "HEAD-Baum nicht lesbar"; return 1; }
    awk '{ print $3 }' "$TMPD/kopf" | sort -u > "$TMPD/kopfblobs"
    awk '$1 == "100644" || $1 == "100755" || $1 == "120000" { print $2 }' "$TMPD/idx" | sort -u | comm -23 - "$TMPD/kopfblobs" > "$TMPD/neublobs"
    while IFS= read -r c; do
      case "$c" in *[!0-9a-f]*|'') continue ;; esac
      printf 'create refs/hq-alt/%s/blob/%s %s\n' "$n" "$c" "$c" >> "$TMPD/refs"
    done < "$TMPD/neublobs"
  fi
  s="$(git -C "$W" stash create 2>/dev/null)" || s=""
  case "$s" in ''|*[!0-9a-f]*) ;; *) printf 'create refs/hq-alt/%s/index %s\n' "$n" "$s" >> "$TMPD/refs" ;; esac
  git -C "$W" log -g --format=%H HEAD 2>/dev/null | sort -u > "$TMPD/reflog" || :
  while IFS= read -r c; do
    case "$c" in *[!0-9a-f]*|'') continue ;; esac
    printf 'create refs/hq-alt/%s/reflog/%s %s\n' "$n" "$c" "$c" >> "$TMPD/refs"
  done < "$TMPD/reflog"
  git update-ref --stdin < "$TMPD/refs" || { warn "Refs unter refs/hq-alt/$n/ nicht anlegbar"; return 1; }
}

# Alle Refs unter refs/hq-alt/<name>/ in einem Prozess löschen (nur genau diesen Namen).
refs_loeschen() { # $1 = Sicherungsname
  git for-each-ref --format='delete %(refname) %(objectname)' "refs/hq-alt/$1/" > "$TMPD/del" || return 1
  [ -s "$TMPD/del" ] || return 0
  git update-ref --stdin < "$TMPD/del"
}

# Nach dem Verschieben (oder beim Fortsetzen): git den alten Worktree vergessen lassen, Branch prüfen.
nacharbeit() { # $1 = alter Ordner, $2 = Branch (leer bei detached), $3 = Sicherung, $4 = fort (Fortsetzung)
  local W="$1" b="$2" B="$3" out
  git worktree prune || fail "Ordner liegt in $B/ordner, aber git worktree prune ist gescheitert (erneut aufrufen)"
  wl_lesen
  if worktrees | grep -qxF -- "$W"; then fail "Ordner liegt in $B/ordner, aber git kennt $W noch (erneut aufrufen)"; fi
  # Branch nur löschen, wenn er der Branch des Worktrees war und ganz auf einem Remote liegt.
  if [ -n "$b" ] && ! git rev-parse -q --verify "refs/heads/$b" >/dev/null; then
    b=""   # Branch gibt es nicht mehr (etwa schon beim ersten Lauf gelöscht): nichts zu tun
  fi
  if [ -n "$b" ]; then
    # Remote-Stände auffrischen, ohne nach Zugangsdaten zu fragen; scheitert es, gelten die
    # vorhandenen (die Commits bleiben ohnehin per refs/hq-alt erreichbar).
    GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh} -o BatchMode=yes" git fetch -q --prune </dev/null 2>/dev/null || :
    out="$(git log "refs/heads/$b" --not --remotes --oneline --)" || out="?"
    if [ -z "$out" ]; then
      git branch -d "$b" >/dev/null 2>&1 || warn "Branch $b bleibt stehen (git branch -d lehnt ab)"
    else
      warn "Branch $b bleibt stehen (nicht vollständig auf einem Remote)"
    fi
  fi
  if [ "${4:-}" = fort ]; then
    printf 'hq-alt: Fortsetzung: %s lag schon seit einem früheren Lauf in %s/ordner; jetzt hat git den Eintrag vergessen\n' "$W" "$B"
  else
    printf 'hq-alt: %s verschoben nach %s/ordner\n' "$W" "$B"
  fi
}

verschieben() {
  local T p W d n h b G C M B z name info fort
  T="$(git rev-parse --show-toplevel)" || fail "kein git-Worktree"
  # Aus der Wurzel arbeiten: aus einem Unterordner sähen ls-files/ls-tree nur diesen Teil.
  cd "$T" || fail "Wurzel des eigenen Worktrees $T nicht erreichbar"
  p="$(projekt "$T/HQ.md")" || fail "Zeile 2 der eigenen HQ.md hat keine gültige '· Projekt: <kennung>'"
  C="$(git rev-parse --path-format=absolute --git-common-dir)" || fail "git-common-dir nicht lesbar"
  wl_lesen

  # Fortsetzen: Ein früherer Lauf hat den Ordner schon verschoben, aber prune bzw. die
  # Branch-Prüfung nicht mehr geschafft. Erkennbar an einem fehlenden Worktree, für den es eine
  # Sicherung mit genau diesem ordner=, HEAD UND Branch gibt (ein wiederverwendeter Pfad hat oft
  # denselben HEAD, aber einen anderen Branch). Danach geht die normale Suche
  # weiter (ein echter Kandidat wird trotzdem verschoben).
  fort=0
  if [ -d "$BR" ]; then
    while IFS= read -r d; do
      [ -n "$d" ] && [ ! -e "$d" ] || continue
      h="$(wt_feld "$d" HEAD)"; [ -n "$h" ] || continue
      b="$(wt_feld "$d" branch)"
      for info in "$BR/$p"-hq-alt-*/info; do
        [ -f "$info" ] && grep -qxF -- "ordner=$d" "$info" && grep -qxF -- "head=$h" "$info" && grep -qxF -- "branch=$b" "$info" && [ -d "${info%/info}/ordner" ] || continue
        ( nacharbeit "$d" "$b" "${info%/info}" fort ) || exit 1
        fort=1; wl_lesen; break
      done
    done <<EOF
$(worktrees)
EOF
  fi

  # Alter Ordner: genau ein Worktree (nicht Haupt-Checkout, nicht der eigene) mit HQ.alt.md
  # dieses Projekts und ohne HQ.md. Andere Projekte im selben Repo sind nie Kandidaten.
  W=""; n=0
  while IFS= read -r d; do
    if [ -n "$d" ] && [ "$d" != "$T" ] && [ -f "$d/HQ.alt.md" ] && [ ! -e "$d/HQ.md" ] && [ "$(projekt "$d/HQ.alt.md")" = "$p" ]; then
      W="$d"; n=$((n + 1))
    fi
  done <<EOF
$(worktrees)
EOF
  if [ "$n" -eq 0 ] && [ "$fort" -eq 1 ]; then return 0; fi
  [ "$n" -eq 1 ] || fail "nicht genau ein alter HQ-Ordner des Projekts $p gefunden ($n)"
  [ ! -L "$W" ] || fail "$W ist ein Symlink"
  [ "$(sed -n '2{s/.*Worktree: //;s/ · .*//;p;}' "$W/HQ.alt.md")" = "$W" ] || fail "Zeile 2 von $W/HQ.alt.md nennt einen anderen Pfad"
  # Nichts anderes darf im alten Ordner liegen und mitwandern: kein Worktree, nicht der
  # Haupt-Checkout, nicht das git-Verzeichnis, nicht der eigene Worktree.
  M="$(haupt)"
  while IFS= read -r d; do
    case "$d/" in "$W"/?*) fail "im alten Ordner liegt ein weiterer Worktree: $d" ;; esac
  done <<EOF
$(worktrees alle)
EOF
  case "$M/" in "$W"/*) fail "der Haupt-Checkout liegt im alten Ordner" ;; esac
  case "$C/" in "$W"/*) fail "das git-Verzeichnis liegt im alten Ordner" ;; esac
  case "$T/" in "$W"/*) fail "der eigene Worktree liegt im alten Ordner" ;; esac
  [ -z "$(wt_feld "$W" locked)" ] || fail "$W ist gesperrt (git worktree lock)"
  h="$(wt_feld "$W" HEAD)"; [ -n "$h" ] || fail "HEAD von $W nicht lesbar"
  b="$(wt_feld "$W" branch)"   # leer bei detached HEAD
  G="$(git -C "$W" rev-parse --path-format=absolute --absolute-git-dir)" || fail "Verwaltungsordner von $W nicht lesbar"
  case "$G" in "$C/worktrees/"?*) ;; *) fail "$W ist kein verknüpfter Worktree dieses Repos" ;; esac

  mkdir -p "$BR" && chmod 700 "$BR" || fail "$BR nicht anlegbar"
  d="$(geraet "$W")" && [ "$d" = "$(geraet "$BR")" ] || fail "$W liegt auf einem anderen Laufwerk als $BR (oder Laufwerk nicht feststellbar)"
  # Eigener, neuer Sicherungsordner; gibt es den Namen schon (zwei Läufe in derselben Sekunde),
  # mit Zähler. mkdir ohne -p: ein vorhandener Ordner wird nie mitbenutzt. Ein Name, unter dem es
  # schon Refs gibt (verwaiste Sicherung), wird ebenfalls übersprungen: abbruch löscht so nur,
  # was dieser Lauf angelegt hat.
  z="$(date +%Y%m%d-%H%M%S)"; name="$p-hq-alt-$z"; B="$BR/$name"; n=1
  until [ -z "$(git for-each-ref --count=1 --format=x "refs/hq-alt/$name/")" ] && mkdir -m 700 "$B" 2>/dev/null; do
    n=$((n + 1)); [ "$n" -le 9 ] || fail "Sicherungsordner $BR/$p-hq-alt-$z nicht anlegbar"
    name="$p-hq-alt-$z-$n"; B="$BR/$name"
  done
  abbruch() { refs_loeschen "$name" || warn "Refs unter refs/hq-alt/$name/ nicht gelöscht"
              rm -rf "$B"; fail "$1"; }
  cp -Rp "$G" "$B/git-worktree" || abbruch "Verwaltungsordner nicht kopierbar"
  refs_sichern "$name" "$W" "$h" "$B" || abbruch "refs/hq-alt/$name nicht anlegbar, nichts verschoben"
  printf 'ordner=%s\nhead=%s\nbranch=%s\nrefs=refs/hq-alt/%s/\nrepo=%s\n' "$W" "$h" "$b" "$name" "$C" > "$B/info" || abbruch "info nicht schreibbar"
  if ! mv "$W" "$B/ordner"; then
    # Gleiches Laufwerk: mv benennt nur um. Liegt trotzdem schon etwas in ordner/, nichts löschen.
    [ -e "$B/ordner" ] && fail "mv gescheitert, Teile liegen in $B/ordner – nichts gelöscht, von Hand prüfen"
    abbruch "Verschieben gescheitert, $W unverändert"
  fi
  nacharbeit "$W" "$b" "$B"
}

aufraeumen() {
  local T p wurzel d nm
  T="$(git rev-parse --show-toplevel)" || fail "kein git-Worktree"
  cd "$T" || fail "Wurzel des eigenen Worktrees $T nicht erreichbar"
  p="$(projekt "$T/HQ.md")" || fail "Zeile 2 der eigenen HQ.md hat keine gültige '· Projekt: <kennung>'"
  for wurzel in "$BR" "$BR_ALT"; do
    [ -d "$wurzel" ] || continue
    find "$wurzel" -mindepth 1 -maxdepth 1 -type d -name "$p-hq-alt-[0-9]*" -mtime +30 -print0 > "$TMPD/alt" || { warn "find in $wurzel gescheitert"; continue; }
    while IFS= read -r -d '' d; do
      nm="${d##*/}"
      # Nur absolute Pfade direkt in der Wurzel, Name genau <projekt>-hq-alt-JJJJMMTT-HHMMSS[-…]
      case "$d" in "$wurzel/$nm") ;; *) continue ;; esac
      case "$nm" in "$p-hq-alt-"[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9][0-9][0-9]*) ;; *) continue ;; esac
      case "$nm" in *[!A-Za-z0-9._-]*) continue ;; esac
      chmod -R u+w "$d" 2>/dev/null; rm -rf "$d" || { warn "$d nicht gelöscht"; continue; }
      printf 'hq-alt: Sicherung gelöscht (älter als 30 Tage, Inhalt nicht geprüft): %s\n' "$d"
      refs_loeschen "$nm" || warn "Refs unter refs/hq-alt/$nm/ nicht gelöscht"
    done < "$TMPD/alt"
  done
}

case "${1:-}" in
  verschieben) verschieben ;;
  aufraeumen) aufraeumen ;;
  *) fail "Aufruf: hq-alt.sh verschieben | aufraeumen" ;;
esac
