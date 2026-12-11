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
#   hq-alt.sh verschieben   alten HQ-Ordner nach ~/.claude/backups/<projekt>-hq-alt-<zeit>/ordner
#   hq-alt.sh aufraeumen    Sicherungen dieses Projekts älter als 30 Tage löschen
#
# Exit 0 = erledigt. Sonst steht der Grund auf stderr („hq-alt: …“), und nichts wurde
# verschoben. Es wird nichts eingesetzt: Die Projektkennung steht in Zeile 2 von HQ.md bzw.
# HQ.alt.md (`· Projekt: <kennung>`), den alten Ordner findet das Skript selbst.
# Läuft mit bash 3.2 (macOS) und neuer, ohne Perl; aus zsh als `bash hq-alt.sh …` aufrufen.
# =============================================================================
set -u
export LC_ALL=C

fail() { printf 'hq-alt: %s\n' "$*" >&2; exit 1; }
warn() { printf 'hq-alt: %s\n' "$*" >&2; }

# Kennung aus Zeile 2 lesen und prüfen (^[a-z0-9][a-z0-9-]*$). Ausgabe: Kennung.
projekt() {
  local p
  [ -f "$1" ] || return 1
  p="$(sed -n '2{s/.*Projekt: //;s/ .*//;p;}' "$1")" || return 1
  case "$p" in ''|-*) return 1 ;; esac
  [ "$(printf '%s.' "$p" | tr -d 'a-z0-9-')" = . ] || return 1
  printf '%s' "$p"
}

# Alle Worktrees außer dem Haupt-Checkout, ein Pfad je Zeile.
worktrees() { git worktree list --porcelain | awk '$1 == "worktree" { k++; if (k > 1) print substr($0, 10) }'; }

# Feld eines Worktrees aus git worktree list --porcelain: $1 = Ordner, $2 = Feld (HEAD|branch|locked)
wt_feld() {
  git worktree list --porcelain | W="$1" F="$2" awk '
    $1 == "worktree" { n++; t = (substr($0, 10) == ENVIRON["W"] && n > 1) }
    t && $1 == ENVIRON["F"] { sub(/^[^ ]+ ?/, ""); sub(/^refs\/heads\//, ""); print ($0 == "" ? "ja" : $0); exit }'
}

# Dateisystem eines Pfads (mv soll nur umbenennen, nicht kopieren).
fs() { df -P "$1" 2>/dev/null | awk 'NR == 2 { print $1 }'; }

verschieben() {
  local T p W d n h b G B z ref out
  T="$(git rev-parse --show-toplevel)" || fail "kein git-Worktree"
  p="$(projekt "$T/HQ.md")" || fail "Zeile 2 der eigenen HQ.md hat keine gültige '· Projekt: <kennung>'"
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
  [ "$n" -eq 1 ] || fail "nicht genau ein alter HQ-Ordner des Projekts $p gefunden ($n)"
  [ "$(sed -n '2{s/.*Worktree: //;s/ · .*//;p;}' "$W/HQ.alt.md")" = "$W" ] || fail "Zeile 2 von $W/HQ.alt.md nennt einen anderen Pfad"
  # Kein anderer Worktree darf im alten Ordner liegen (er würde mitwandern)
  while IFS= read -r d; do
    case "$d" in "$W"/*) fail "im alten Ordner liegt ein weiterer Worktree: $d" ;; esac
  done <<EOF
$(worktrees)
EOF
  case "$T/" in "$W"/*) fail "der eigene Worktree liegt im alten Ordner" ;; esac
  [ -z "$(wt_feld "$W" locked)" ] || fail "$W ist gesperrt (git worktree lock)"
  h="$(wt_feld "$W" HEAD)"; [ -n "$h" ] || fail "HEAD von $W nicht lesbar"
  b="$(wt_feld "$W" branch)"   # leer bei detached HEAD
  G="$(git -C "$W" rev-parse --absolute-git-dir)" || fail "Verwaltungsordner von $W nicht lesbar"
  case "$G" in */worktrees/*) ;; *) fail "$W ist kein verknüpfter Worktree" ;; esac

  mkdir -p "$HOME/.claude/backups" || fail "$HOME/.claude/backups nicht anlegbar"
  [ "$(fs "$W")" = "$(fs "$HOME/.claude/backups")" ] || fail "$W liegt auf einem anderen Laufwerk als ~/.claude/backups"
  z="$(date +%Y%m%d-%H%M%S)"
  B="$HOME/.claude/backups/$p-hq-alt-$z"
  mkdir -m 700 "$B" || fail "Sicherungsordner $B nicht anlegbar (gibt es ihn schon?)"
  # Verwaltungsordner mit Reflog, Index und HEAD mitsichern; HEAD-Commit per Ref erreichbar halten
  # (ohne Ref könnte git gc einen ungepushten, detached Commit nach dem prune verwerfen).
  cp -Rp "$G" "$B/git-worktree" || { rm -rf "$B"; fail "Verwaltungsordner nicht kopierbar"; }
  ref="refs/hq-alt/$p-hq-alt-$z"
  git update-ref "$ref" "$h" || { rm -rf "$B"; fail "Ref $ref nicht anlegbar"; }
  printf 'ordner=%s\nhead=%s\nbranch=%s\nref=%s\nrepo=%s\n' "$W" "$h" "$b" "$ref" "$(git rev-parse --path-format=absolute --git-common-dir)" > "$B/info"
  mv "$W" "$B/ordner" || { git update-ref -d "$ref"; rm -rf "$B"; fail "Verschieben gescheitert, $W unverändert"; }
  git worktree prune || warn "git worktree prune gescheitert"
  if worktrees | grep -qxF -- "$W"; then warn "git kennt $W noch (git worktree prune prüfen)"; fi
  # Branch nur löschen, wenn er der Branch des Worktrees war und ganz auf einem Remote liegt.
  if [ -n "$b" ]; then
    # Remote-Stände auffrischen, ohne nach Zugangsdaten zu fragen; scheitert es, gelten die
    # vorhandenen (der HEAD-Commit bleibt ohnehin per refs/hq-alt erreichbar).
    GIT_TERMINAL_PROMPT=0 git fetch -q --prune </dev/null 2>/dev/null || :
    out="$(git log "refs/heads/$b" --not --remotes --oneline --)" || out="?"
    if [ -z "$out" ]; then
      git branch -d "$b" >/dev/null 2>&1 || warn "Branch $b bleibt stehen (git branch -d lehnt ab)"
    else
      warn "Branch $b bleibt stehen (nicht vollständig auf einem Remote)"
    fi
  fi
  printf 'hq-alt: %s verschoben nach %s/ordner\n' "$W" "$B"
}

aufraeumen() {
  local T p d r
  T="$(git rev-parse --show-toplevel)" || fail "kein git-Worktree"
  p="$(projekt "$T/HQ.md")" || fail "Zeile 2 der eigenen HQ.md hat keine gültige '· Projekt: <kennung>'"
  [ -d "$HOME/.claude/backups" ] || return 0
  find "$HOME/.claude/backups" -maxdepth 1 -type d -name "$p-hq-alt-*" -mtime +30 | while IFS= read -r d; do
    chmod -R u+w "$d" 2>/dev/null; rm -rf "$d" || { warn "$d nicht gelöscht"; continue; }
    printf 'hq-alt: Sicherung gelöscht (älter als 30 Tage, Inhalt nicht geprüft): %s\n' "$d"
    r="refs/hq-alt/${d##*/}"
    if git rev-parse -q --verify "$r" >/dev/null; then git update-ref -d "$r"; fi
  done
}

case "${1:-}" in
  verschieben) verschieben ;;
  aufraeumen) aufraeumen ;;
  *) fail "Aufruf: hq-alt.sh verschieben | aufraeumen" ;;
esac
