# analyse.awk — Stufe 2 der gh-Wache (PLUGIN-047): bereinigter Befehl (Ausgabe von bereinigen.awk) auf Dauer-Abfragen prüfen.
# Ausgabe: leer = frei; sonst eine Zeile  WATCH <Intervall oder ->|<gh run watch|gh pr checks --watch>  bzw.  LOOP <kleinstes sleep>
# Befehle werden an ; & | ( ) { } ` und Zeilenenden getrennt; vorn werden Schlüsselwörter, Zuweisungen und
# Wrapper (env, nohup, time, timeout N …) abgestreift. Unklare Werte ($VAR, Q) blocken nicht (keine Fehlalarme).
BEGIN { depth = 0; ghin = 0; minsl = -1 }
function basename(s) { sub(/^.*\//, "", s); return s }
function sekunden(a,   z, e) {   # sleep-Argument -> Sekunden, -1 wenn nicht lesbar
  if (a !~ /^[0-9]+(\.[0-9]+)?[smhd]?$/) return -1
  e = substr(a, length(a), 1); z = a + 0
  if (e == "m") z *= 60; else if (e == "h") z *= 3600; else if (e == "d") z *= 86400
  return z
}
function ghpruefen(   k, sub1, sub2, w, iv, t, nxt) {   # f[1]=gh
  k = 2
  while (k <= nf && f[k] ~ /^-/) { if ((f[k] == "-R" || f[k] == "--repo") && f[k] !~ /=/) k++; k++ }
  sub1 = f[k]; sub2 = f[k + 1]
  if (sub1 == "run" && sub2 == "watch") { w = 1; art = "gh run watch"; k += 2 }
  else if (sub1 == "pr" && sub2 == "checks") { w = 0; art = "gh pr checks --watch"; k += 2 }
  else return
  iv = "-"
  for (; k <= nf; k++) {
    t = f[k]
    if (t == "--watch" || (t ~ /^-[A-Za-z]+$/ && t ~ /w/ && t !~ /^--/)) w = 1
    if (t ~ /^--interval=/) iv = substr(t, 12)
    else if (t ~ /^-[A-Za-z]*i[0-9]+$/) { iv = t; sub(/^-[A-Za-z]*i/, "", iv) }
    else if (t ~ /^-i=/) iv = substr(t, 4)
    else if (t == "--interval" || t ~ /^-[A-Za-z]*i$/) { nxt = f[k + 1]; iv = (nxt == "") ? "?" : nxt; k++ }
  }
  if (!w) return
  if (iv == "-") { found = "WATCH -|" art; return }
  if (iv ~ /^[0-9]+$/ && iv + 0 < 60) found = "WATCH " iv "|" art
}
function befehl(   k, c, s) {
  # führende Schlüsselwörter, Zuweisungen und Wrapper abstreifen
  while (nf > 0) {
    c = f[1]
    if (c ~ /^(then|do|else|elif|if|time|!|nohup|exec|command|builtin|env|nice)$/ || c ~ /^[A-Za-z_][A-Za-z0-9_]*=/) { shift(1); continue }
    if (c == "timeout") { shift(1); while (nf > 0 && f[1] ~ /^-/) shift(1); if (nf > 0) shift(1); continue }
    break
  }
  if (nf == 0) return
  c = basename(f[1])
  if (c == "gh") { if (depth > 0) ghin = 1; ghpruefen() }
  else if (c == "sleep" && depth > 0) {
    s = sekunden(f[2])
    if (s >= 0 && s < 60 && (minsl < 0 || s < minsl)) minsl = s
  }
}
function shift(n,   k) { for (k = 1; k <= nf - n; k++) f[k] = f[k + n]; nf -= n }
function schleifenende() { if (ghin && minsl >= 0 && found == "") found = "LOOP " minsl; ghin = 0; minsl = -1 }
{
  gsub(/&&|\|\||[;&|(){}`]/, "\n"); n = split($0, seg, "\n")
  for (si = 1; si <= n; si++) {
    nf = split(seg[si], f, /[ \t]+/)
    while (nf > 0 && f[1] == "") shift(1)
    if (nf == 0) continue
    # Schleifenschlüsselwörter: for/while/until öffnen, done schließt
    if (f[1] == "for") { depth++; continue }
    if (f[1] == "while" || f[1] == "until") { depth++; shift(1) }
    else if (f[1] == "done") { depth--; if (depth <= 0) { depth = 0; schleifenende() } continue }
    befehl()
  }
}
END { if (depth > 0) schleifenende(); if (found != "") print found }
