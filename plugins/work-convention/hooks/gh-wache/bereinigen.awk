# bereinigen.awk — Stufe 1 der gh-Wache (PLUGIN-047): Befehl lesen wie die Shell, nur Befehlstext übrig lassen.
# Heredoc-Körper, Kommentare und Text in Anführungszeichen fallen weg (-> kein Fehlalarm bei Commit-/PR-Text, echo).
# Einfache Wörter in Anführungszeichen ("60", 'abc') bleiben als Wort; alles andere wird zu Q.
# $(…) und `…` innerhalb von Doppelanführungszeichen laufen wirklich und bleiben als ( … ) erhalten.
BEGIN { sq = sprintf("%c", 39); dq = sprintf("%c", 34); bt = "`"; q = ""; hd = ""; hdd = 0; buf = "" }
function wort(s) { return (s ~ /^[A-Za-z0-9_.=:\/-]+$/) ? s : "Q" }
function substs(s,   r, i, n, d, c, start) {   # Inhalte von $(…) und `…` aus Doppelanführungszeichen
  r = ""; n = length(s); i = 1
  while (i <= n) {
    c = substr(s, i, 1)
    if (c == "$" && substr(s, i + 1, 1) == "(") {
      d = 1; start = i + 2; i = i + 2
      while (i <= n && d > 0) { c = substr(s, i, 1); if (c == "(") d++; else if (c == ")") d--; i++ }
      r = r " ( " substr(s, start, i - 1 - start) " ) "
    } else if (c == bt) {
      start = i + 1; i++
      while (i <= n && substr(s, i, 1) != bt) i++
      r = r " ( " substr(s, start, i - start) " ) "; i++
    } else i++
  }
  return r
}
{
  line = $0
  if (hd != "") {                       # innerhalb eines Heredocs: Körper verwerfen
    t = line; if (hdd) sub(/^\t+/, "", t)
    if (t == hd) hd = ""
    next
  }
  if (q == "") out = ""
  n = length(line); i = 1
  while (i <= n) {
    c = substr(line, i, 1)
    if (q == "") {
      if (c == "\\") { out = out "_"; i += 2; continue }
      if (c == "#" && (i == 1 || substr(line, i - 1, 1) ~ /[ \t;&|(]/)) break
      if (c == sq || c == dq) { q = c; buf = ""; i++; continue }
      if (c == "<" && substr(line, i + 1, 1) == "<" && substr(line, i + 2, 1) != "<") {
        rest = substr(line, i + 2); d = 0
        if (substr(rest, 1, 1) == "-") { d = 1; rest = substr(rest, 2) }
        sub(/^[ \t]*/, "", rest); sub(/^['"]/, "", rest)
        if (match(rest, /^[A-Za-z0-9_]+/)) { hd = substr(rest, 1, RLENGTH); hdd = d }
        out = out " "; i += 2; continue
      }
      out = out c; i++
    } else {
      if (q == dq && c == "\\") { buf = buf substr(line, i, 2); i += 2; continue }
      if (c == q) {
        out = out ((q == dq) ? wort(buf) substs(buf) : wort(buf))
        q = ""; i++; continue
      }
      buf = buf c; i++
    }
  }
  if (q == "") print out; else buf = buf "\n"
}
END { if (q != "") print "Q" }
