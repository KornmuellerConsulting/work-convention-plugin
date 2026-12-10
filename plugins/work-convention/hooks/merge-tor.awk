# =============================================================================
# merge-tor.awk — liest einen Bash-Befehl so in Wörter und Teilbefehle, wie
# bash/zsh es tun, und meldet, ob und wie er einen Pull Request mergt.
# Aufruf: printf '%s' "$CMD" | LC_ALL=C awk -f merge-tor.awk
# Genutzt von pre-bash-guards.sh (Abschnitt 4b, Merge-Tor, seit v2.5.0).
#
# Nachgebildet: '…', "…" (mit \-Regeln), \, Zeilenfortsetzung, $(…), `…`,
# ${…}, $'…', <(…), Kommentare, Here-Docs/-Strings, Umleitungen (fd-Nummern),
# ; & && || | ( ) und Zeilenumbrüche als Trenner.
#
# Ausgabe (KEY=wert je Zeile), immer mit OK=1 am Ende:
#   UNTERM   1 = Anführungszeichen/Klammer/Here-Doc nicht geschlossen
#   MERGES   Zahl der Teilbefehle der Form  gh [Flags] pr [Flags] merge …
#   MENTION  1 = Merge in anderer Form (eval, bash -c, env, xargs, sudo,
#              Variable statt gh, Alias, Text, Kommentar, Here-Doc …)
#   für den (ersten) Merge-Teilbefehl:
#   M_DEPTH M_SEP UNSAFE GLOB FDR ASSIGN_OTHER GHREPO GHREPO_F PR PR_F REPO REPO_F
#   MATCH MATCH_F AUTO ADMIN DISABLE_AUTO ERW STRENG CD=<flags>\t<ziel>
#   Wort-Flags: q = zitiert/maskiert, $ = Expansion ($, `…`, $(…)),
#               g = Platzhalter (* ? [ {), ~ = Tilde am Wortanfang
# =============================================================================

{ S = (NR == 1) ? $0 : S "\n" $0 }

END {
  N = length(S); ncmd = 0; UNTERM = 0
  # merge als eigenes Wort irgendwo (ohne Zitate/Maskierung). Links zählt auch -
  # als Grenze: ${X:-merge}, ${X-merge} ergeben zur Laufzeit genau merge. Seit v2.5.2 nur als
  # Wort: Pfade wie …/migrate-020-merge-wache/ oder /tmp/merge-x lösten sonst bei
  # jedem $var- oder [-Befehl einen Fehlalarm aus. Teile davon zur Laufzeit
  # herauszuschneiden (${M%-x}) zählt wie Zusammensetzen – siehe MERGE_TOR.md.
  T = S; gsub(/["'\\]/, "", T); HASMERGE = (tolower(T) ~ /(^|[^a-z0-9_])merge([^a-z0-9_-]|$)/)
  # gh-artiges Token irgendwo (auch Pfad, g[h], g?, g*)
  HASGH = (T ~ /(^|[^A-Za-z0-9_.-])(gh|[gh?*\[\]][gh?*\[\]][gh?*\[\]]*)([^A-Za-z0-9_.-]|$)/ && \
           T ~ /(^|[^A-Za-z0-9_.-])(gh|[g?*\[][^ \t\n]*[h?*\]]|[?*][h?*])([^A-Za-z0-9_.-]|$)/)
  RECHEN_T = 0                     # Rechenauswertung, vom Leser gesehen (nicht in '…'/<<'E')
  NEULESEN_T = 0                   # zsh ${(e)…}
  tok(1, 0, 0, 0)
  analyse()
}

# ---------- Tokenizer -------------------------------------------------------
function newcmd(depth, sep,   c) {
  c = ++ncmd; C_depth[c] = depth; C_sep[c] = sep; C_nw[c] = 0; C_kind[c] = "K"; C_fdr[c] = 0
  return c
}
function adddata(depth, text, live,   c) {
  c = ++ncmd; C_depth[c] = depth; C_sep[c] = "X"; C_kind[c] = "X"; C_nw[c] = 1; C_fdr[c] = 0
  CW[c, 1] = text; CF[c, 1] = ""; C_live[c] = (live == 1)
}
function startw(L) { if (!Win[L]) { Win[L] = 1; Wt[L] = ""; Wf[L] = "" } }
function endw(L) {
  if (!Win[L]) return
  Win[L] = 0
  if (Rd[L] == 1) { Rd[L] = 0; return }                                   # Ziel einer Umleitung
  if (Rd[L] == 2) { Rd[L] = 0; HDn[L]++; HDd[L, HDn[L]] = Wt[L]; HDs[L, HDn[L]] = Hs[L]; HDq[L, HDn[L]] = (Wf[L] ~ /q/); return }
  if (Rd[L] == 3) { Rd[L] = 0; adddata(Dp[L] + 1, Wt[L]); return }        # Here-String = Daten
  if (Cc[L] == 0) Cc[L] = newcmd(Dp[L], Sep[L])
  C_nw[Cc[L]]++; CW[Cc[L], C_nw[Cc[L]]] = Wt[L]; CF[Cc[L], C_nw[Cc[L]]] = Wf[L]
}
# Teilbefehl beenden. Ein Zeilenumbruch ohne Wörter (z. B. nach &&) ändert den Trenner nicht.
function endc(L, newsep) {
  endw(L)
  if (Cc[L]) { Cc[L] = 0; Sep[L] = newsep }
  else if (newsep != "NL") Sep[L] = newsep
}
function heredocs(i, L,   k, j, line, cmp, body, found) {
  for (k = 1; k <= HDn[L]; k++) {
    body = ""; found = 0
    while (i <= N) {
      j = index(substr(S, i), "\n")
      line = j ? substr(S, i, j - 1) : substr(S, i)
      i = j ? i + j : N + 1
      cmp = line; if (HDs[L, k]) sub(/^\t+/, "", cmp)
      if (cmp == HDd[L, k]) { found = 1; break }
      body = body line " "
    }
    if (!found) UNTERM = 1
    if (!HDq[L, k] && rechenmarker(body)) RECHEN_T = 1
    adddata(Dp[L] + 1, body, !HDq[L, k])
  }
  HDn[L] = 0
  return i
}
# Expansion ab Position i ($…, `…`); liefert die Position danach, Text in T_TEXT.
function subst(i, L,   nx, j, d, e, lvl, end) {
  if (substr(S, i, 1) == "`") {
    j = i + 1
    while (j <= N) { d = substr(S, j, 1); if (d == "\\") { j += 2; continue }; if (d == "`") break; j++ }
    if (j > N) { UNTERM = 1; T_TEXT = substr(S, i); adddata(Dp[L] + 1, substr(S, i + 1), 1); return N + 1 }
    adddata(Dp[L] + 1, substr(S, i + 1, j - i - 1), 1); T_TEXT = substr(S, i, j - i + 1); return j + 1
  }
  nx = substr(S, i + 1, 1)
  if (nx == "(") {
    if (naechstes(i + 1) == "(") RECHEN_T = 1                            # $(( … ))
    end = tok(i + 2, L + 1, Dp[L] + 1, 1); T_TEXT = substr(S, i, end - i); return end
  }
  if (nx == "[") RECHEN_T = 1                                             # $[ … ]
  if (nx == "{") {
    j = i + 2; lvl = 1
    while (j <= N && lvl > 0) { d = substr(S, j, 1); if (d == "{") lvl++; else if (d == "}") lvl--; j++ }
    if (lvl > 0) UNTERM = 1
    if (rechenparam(substr(S, i + 2, j - i - 3))) RECHEN_T = 1
    if (substr(S, i + 2, j - i - 3) ~ /^\([^)]*e/) NEULESEN_T = 1             # zsh ${(e)…}
    adddata(Dp[L] + 1, substr(S, i + 2, j - i - 3), 1); T_TEXT = substr(S, i, j - i); return j
  }
  if (nx == "'") {
    j = i + 2
    while (j <= N) { e = substr(S, j, 1); if (e == "\\") { j += 2; continue }; if (e == "'") break; j++ }
    if (j > N) { UNTERM = 1; T_TEXT = substr(S, i); return N + 1 }
    T_TEXT = substr(S, i, j - i + 1); return j + 1
  }
  if (nx ~ /[A-Za-z_]/) {
    j = i + 1; while (j <= N && substr(S, j, 1) ~ /[A-Za-z0-9_]/) j++
    if (substr(S, j, 1) == "[" && substr(S, j + 1, 1) !~ /[@*]/) RECHEN_T = 1   # zsh: $a[…]
    T_TEXT = substr(S, i, j - i); return j
  }
  if (nx ~ /[0-9@*#?$!-]/) { T_TEXT = substr(S, i, 2); return i + 2 }
  T_TEXT = "$"; return i + 1                                              # $" … oder einzelnes $
}
# Liest ab i; stop = 1: bis zur schließenden ) einer $( … ). Liefert die Position danach.
function tok(i, L, depth, stop,    ch, nx, d, e, closed, op) {
  Win[L] = 0; Cc[L] = 0; Sep[L] = "^"; Rd[L] = 0; HDn[L] = 0; Dp[L] = depth
  while (i <= N) {
    ch = substr(S, i, 1)
    if (ch == "\\") {
      nx = substr(S, i + 1, 1)
      if (nx == "\n") { i += 2; continue }
      if (i >= N) { i++; continue }
      startw(L); Wt[L] = Wt[L] nx; Wf[L] = Wf[L] "q"; i += 2; continue
    }
    if (ch == "'") {
      startw(L); Wf[L] = Wf[L] "q"; d = index(substr(S, i + 1), "'")
      if (d == 0) { UNTERM = 1; Wt[L] = Wt[L] substr(S, i + 1); i = N + 1; continue }
      Wt[L] = Wt[L] substr(S, i + 1, d - 1); i += d + 1; continue
    }
    if (ch == "\"") {
      startw(L); Wf[L] = Wf[L] "q"; i++; closed = 0
      while (i <= N) {
        d = substr(S, i, 1)
        if (d == "\"") { closed = 1; i++; break }
        if (d == "\\") {
          e = substr(S, i + 1, 1)
          if (e == "\n") { i += 2; continue }
          if (e == "$" || e == "`" || e == "\"" || e == "\\") { Wt[L] = Wt[L] e; i += 2; continue }
          Wt[L] = Wt[L] d; i++; continue
        }
        if (d == "$" || d == "`") { i = subst(i, L); Wt[L] = Wt[L] T_TEXT; Wf[L] = Wf[L] "$"; continue }
        Wt[L] = Wt[L] d; i++
      }
      if (!closed) UNTERM = 1
      continue
    }
    if (ch == "$" || ch == "`") { startw(L); i = subst(i, L); Wt[L] = Wt[L] T_TEXT; Wf[L] = Wf[L] "$"; continue }
    if (ch == " " || ch == "\t" || ch == "\r") { endw(L); i++; continue }
    if (ch == "\n") { endc(L, "NL"); i++; if (HDn[L]) i = heredocs(i, L); continue }
    if (ch == "#" && !Win[L]) {
      d = index(substr(S, i), "\n")
      if (d) { adddata(Dp[L], substr(S, i + 1, d - 2)); i += d - 1 } else { adddata(Dp[L], substr(S, i + 1)); i = N + 1 }
      continue
    }
    if (ch == ";") { endc(L, ";"); i++; if (substr(S, i, 1) == ";") i++; continue }
    if (ch == "&") {
      nx = substr(S, i + 1, 1)
      if (nx == "&") { endc(L, "&&"); i += 2; continue }
      if (nx == ">") { endw(L); i += 2; if (substr(S, i, 1) == ">") i++; Rd[L] = 1; continue }
      endc(L, "&"); i++; continue
    }
    if (ch == "|") {
      nx = substr(S, i + 1, 1)
      if (nx == "|") { endc(L, "||"); i += 2; continue }
      endc(L, "|"); i += (nx == "&") ? 2 : 1; continue
    }
    if (ch == "(") { if (naechstes(i) == "(") RECHEN_T = 1; endc(L, "("); Dp[L]++; i++; continue }
    if (ch == ")") {
      if (Dp[L] == depth) {
        endc(L, ")")
        if (stop) return i + 1
        UNTERM = 1; i++; continue
      }
      endc(L, ")"); Dp[L]--; i++; continue
    }
    if (ch == "<" || ch == ">") {
      if (substr(S, i + 1, 1) == "(") {                                   # <( … ) / >( … )
        startw(L); d = tok(i + 2, L + 1, Dp[L] + 1, 1)
        Wt[L] = Wt[L] substr(S, i, d - i); Wf[L] = Wf[L] "$"; i = d; continue
      }
      # Zahl direkt vor der Umleitung = Dateideskriptor, kein Argument.
      # Mehrstellig liest zsh evtl. anders -> FDR markiert den Teilbefehl.
      if (Win[L] && Wf[L] == "" && Wt[L] ~ /^[0-9]+$/) {
        if (length(Wt[L]) > 1) { if (Cc[L] == 0) Cc[L] = newcmd(Dp[L], Sep[L]); C_fdr[Cc[L]] = 1 }
        Win[L] = 0
      } else endw(L)
      op = ch; i++
      while (i <= N && index("<>&|-", substr(S, i, 1))) { op = op substr(S, i, 1); i++ }
      if (op ~ /^<<</) Rd[L] = 3
      else if (op ~ /^<<-/) { Rd[L] = 2; Hs[L] = 1 }
      else if (op ~ /^<</) { Rd[L] = 2; Hs[L] = 0 }
      else if (op ~ /&-$/) Rd[L] = 0                                       # >&- schließt nur
      else Rd[L] = 1
      continue
    }
    if (!Win[L] && ch == "~") { startw(L); Wf[L] = Wf[L] "~" }
    startw(L)
    if (ch ~ /[*?[{]/) Wf[L] = Wf[L] "g"
    Wt[L] = Wt[L] ch; i++
  }
  endc(L, "END")
  if (HDn[L]) UNTERM = 1
  if (stop) UNTERM = 1
  return i
}

# ---------- Auswertung ------------------------------------------------------
function base(t) { sub(/.*\//, "", t); return t }
function isassign(t) { return t ~ /^[A-Za-z_][A-Za-z0-9_]*=/ }
function nassign(c,   k) { k = 0; while (k < C_nw[c] && isassign(CW[c, k + 1])) k++; return k }
function isgh(c, k) { return k <= C_nw[c] && CF[c, k] !~ /[$g]/ && base(CW[c, k]) == "gh" }
# Nach gh bei k nur noch Flags bzw. "pr"? (xargs gh …, xargs gh pr …: Argumente kommen erst zur Laufzeit)
function ghtail(c, k,   j, n) {
  n = 0
  for (j = k + 1; j <= C_nw[c]; j++) {
    if (CW[c, j] ~ /^-/) continue
    n++
    if (n == 1 && CW[c, j] == "pr") continue
    return 0
  }
  return 1
}
# Enthält der GANZE Befehl (auch zitiert) eine Befehlsersetzung $(…) oder `…`?
# Nicht nur die Wörter von c: x='a[$(…)]'; [[ x -eq 0 ]] holt sie über eine
# Variable aus demselben Befehl (Security-Review PR #13, Runde 2).
# Rechen-Marker in Here-Doc-Inhalt (unzitierter Begrenzer: die Shell expandiert ihn).
function rechenmarker(t,   r, s) {
  if (t ~ /\$\(\(|\$\[|\$[A-Za-z_][A-Za-z0-9_]*\[[^@*]/) return 1
  s = t
  while (match(s, /\$\{[^}]*\}/)) {
    r = substr(s, RSTART + 2, RLENGTH - 3); s = substr(s, RSTART + RLENGTH)
    if (rechenparam(r)) return 1
  }
  return 0
}
# Inhalt von ${…} mit Rechenauswertung? ${!x}, ${a[i]}, ${#a[i]}, ${x:n}, ${@:n} –
# nicht aber ${a[@]}, ${a[*]}, ${#name}, ${x:-…}/${x:=…}/${x:+…}/${x:?…}.
function rechenparam(r) {
  if (r ~ /^!/) return 1
  if (r ~ /^#?[A-Za-z_0-9]+\[/ && r !~ /^#?[A-Za-z_0-9]+\[[@*]\]/) return 1
  if (r ~ /^#?[A-Za-z_@*0-9]+:([^-=+?]|$)/) return 1
  return 0
}
# Nächstes Zeichen nach i, Zeilenfortsetzungen (\ + Umbruch) übersprungen.
function naechstes(i,   j) {
  j = i + 1
  while (substr(S, j, 2) == "\\\n") j += 2
  return substr(S, j, 1)
}
# Wortname ohne einfache $'…'-Hülle ($'let' -> let).
function wortname(w) {
  if (w ~ /^\$'[A-Za-z_.][A-Za-z0-9_.]*'$/) w = substr(w, 3, length(w) - 3)
  return base(w)
}
# Erstes echtes Befehlswort ab w0: überspringt builtin/command/exec/env/xargs …,
# deren Flags, Zuweisungen und Zahlen (timeout 5). Liefert den Index oder 0.
function befehlswort(c, w0,   k, t, hulle) {
  hulle = 0
  for (k = w0; k <= C_nw[c]; k++) {
    t = wortname(CW[c, k])
    # env/command/exec/xargs … vor einem Platzhalter- oder Variablen-Befehl
    # (env $SHELL -c, env /bin/b?sh -c) oder env -S: die Shell ist unklar.
    if (hulle && CF[c, k] ~ /[$g]/) NEULESEN = 1
    if (hulle && t ~ /^(-S|--split-string(=.*)?)$/) NEULESEN = 1
    if (t ~ /^(builtin|command|exec|nohup|time|nice|env|timeout|xargs|sudo|doas|stdbuf|setsid|caffeinate)$/) { hulle = 1; continue }
    if (t ~ /^(if|then|elif|else|while|until|do|!|\{|coproc)$/) continue
    if (k > w0 && (t ~ /^-/ || t ~ /^[A-Za-z_][A-Za-z0-9_]*=/ || t ~ /^[0-9.]+[smhd]?$/)) continue
    return k
  }
  return 0
}
function isfalse(v) { return v ~ /^(0|f|F|false|FALSE|False)$/ }
# gh-artiges Token in freiem Text: "/usr/bin/gh", "=gh", "(gh", "gh;" …
function ghtok(t) {
  sub(/[^A-Za-z0-9_.-]+$/, "", t); sub(/^.*[^A-Za-z0-9_.-]/, "", t)
  return t == "gh"
}
function clean(t) { sub(/[^A-Za-z0-9_.=\/-]+$/, "", t); return t }
# ${X:-merge}, ${X-pr}, ${X:=gh}, ${X/a/merge} -> der Teil, den die Shell einsetzt,
# wenn X leer ist (v2.6.1: eval/bash -c mit Standardwert).
function ohnestandard(t) { if (t ~ /^\$\{/) sub(/^\$\{[^}]*[-=+?\/]/, "", t); return t }
# c ab Wort k0 = "gh [Flags] pr [Flags] merge"? Liefert Index von "merge", 0 (kein
# Merge) oder -1 (Unterbefehl unklar: $X, {a,b} … – könnte ein Merge sein).
# -R/--repo zählt vor und nach "pr" (gh nimmt beides an).
function ghmerge(c, k0,   k, t, seenpr) {
  PRE_REPO = ""; PRE_REPO_F = ""; seenpr = 0
  for (k = k0 + 1; k <= C_nw[c]; k++) {
    t = CW[c, k]
    if (t == "-R" || t == "--repo") { PRE_REPO = CW[c, k + 1]; PRE_REPO_F = CF[c, k + 1]; k++; continue }
    if (t ~ /^--repo=/) { PRE_REPO = substr(t, 8); PRE_REPO_F = CF[c, k]; continue }
    if (t ~ /^-R/) { PRE_REPO = substr(t, 3); sub(/^=/, "", PRE_REPO); PRE_REPO_F = CF[c, k]; continue }
    if (t ~ /^-/) continue
    if (CF[c, k] ~ /[$g]/) return -1
    if (!seenpr) { if (t == "pr") { seenpr = 1; continue }; return 0 }
    if (t == "merge") return k
    return 0
  }
  return 0
}
# Nennt der Teilbefehl (als freier Text gelesen) "gh … pr … merge" oder "gh alias … merge"?
# Text, den eine Shell später selbst ausführt (eval, bash -c, Here-Doc, `…`, ${…}),
# wird ohne Zitate und \ gelesen; "$X pr … merge" zählt wie gh.
function mentions(c,   k, all, m, toks, i, j, t, seenpr) {
  all = ""
  for (k = 1; k <= C_nw[c]; k++) all = all " " CW[c, k]
  gsub(/["'\\]/, "", all)
  m = split(all, toks, /[ \t\n]+/)
  for (i = 1; i <= m; i++) {
    if (!ghtok(toks[i]) && toks[i] !~ /^[^ ]*[$`]/) continue
    if (clean(toks[i + 1]) == "alias") {
      for (j = i + 2; j <= m; j++) if (toks[j] ~ /merge/) return 1
      continue
    }
    seenpr = 0
    for (j = i + 1; j <= m; j++) {
      t = ohnestandard(clean(toks[j]))
      if (!seenpr) {
        if (t == "pr") { seenpr = 1; continue }
        if (t == "-R" || t == "--repo") { j++; continue }
        if (t ~ /^-/) continue
        break
      }
      if (t == "merge") return 1
      if (t == "-R" || t == "--repo") { j++; continue }
      if (t ~ /^-/) continue
      break
    }
  }
  return 0
}
function analyse(   c, na, w0, km, k, t, f, p, ch, name, val, vf, hasval, dd, m, kmm, t0, toks, havepr) {
  MERGES = 0; MENTION = 0; m = 0; RECHEN = 0; NEULESEN = 0
  for (c = 1; c <= ncmd; c++) {
    if (C_kind[c] == "X") {
      if (mentions(c)) MENTION = 1
      # v2.6.1: verschachtelter, ausgeführter Text (`…`, ${…:-$(…)}, <<E ohne Zitat)
      if (C_live[c]) {
        if (CW[c, 1] ~ /(^|[^A-Za-z0-9_.-])(eval|source|trap|bash|sh|zsh|dash|ksh|mksh|busybox)([^A-Za-z0-9_.-]|$)/) NEULESEN = 1
        if (CW[c, 1] ~ /(^|[^A-Za-z0-9_.-])(let|integer|float|repeat)([^A-Za-z0-9_.-]|$)|\(\(/) RECHEN = 1
      }
      continue
    }
    na = nassign(c); w0 = na + 1
    if (w0 > C_nw[c]) continue
    # v2.6.1: Rechenauswertung und Shells, die Text neu einlesen. Das Befehlswort
    # zählt auch zitiert (\let, 'let') und hinter builtin/command/env/xargs ….
    p = befehlswort(c, w0)
    if (p) {
      t0 = wortname(CW[c, p])
      if (t0 ~ /^(let|integer|float|repeat)$/) RECHEN = 1
      if (t0 ~ /^(declare|typeset|local|export|readonly)$/) for (k = p + 1; k <= C_nw[c]; k++) if (CW[c, k] ~ /^-[A-Za-z]*i/) RECHEN = 1
      if (t0 ~ /^(unset|read|printf|mapfile|readarray)$/) for (k = p + 1; k <= C_nw[c]; k++) if (CW[c, k] ~ /[A-Za-z_]\[/) RECHEN = 1
      if (t0 == "shift") for (k = p + 1; k <= C_nw[c]; k++) if (CW[c, k] !~ /^[0-9]*$/) RECHEN = 1
      if (t0 == "[[") for (k = p + 1; k <= C_nw[c]; k++) if (CW[c, k] ~ /^-(eq|ne|lt|le|gt|ge|v)$/ || CW[c, k] ~ /[A-Za-z_]\[[^@*]/) RECHEN = 1
      # [ / test rechnen nicht, aber -v mit Subskript wertet bash 5 aus (vorsorglich)
      if (t0 ~ /^(\[|test)$/) for (k = p + 1; k <= C_nw[c]; k++) if (CW[c, k] == "-v") RECHEN = 1
      if (t0 ~ /^(declare|typeset|local|export|readonly)$/) for (k = p + 1; k <= C_nw[c]; k++) if (CW[c, k] ~ /^[A-Za-z_][A-Za-z0-9_]*\[[^@*]/) RECHEN = 1
      if (t0 == "print") for (k = p + 1; k <= C_nw[c]; k++) if (CW[c, k] ~ /^-[A-Za-z]*P/) NEULESEN = 1
      if (t0 ~ /^(eval|source|\.|trap)$/) NEULESEN = 1
    }
    for (k = w0; k <= C_nw[c]; k++) if (wortname(CW[c, k]) ~ /^(eval|source|trap|bash|sh|zsh|dash|ksh|mksh|busybox)$/) NEULESEN = 1
    if (isgh(c, w0) && (km = ghmerge(c, w0))) {
      if (km < 0) { MENTION = 1; continue }
      MERGES++
      if (!m) { m = c; kmm = km; M_PRE_REPO = PRE_REPO; M_PRE_REPO_F = PRE_REPO_F; M_NA = na }
      continue
    }
    if (mentions(c)) { MENTION = 1; continue }
    t0 = CW[c, w0]
    # [ und [[ sind Test-Befehle – kein Merge-Verdacht, solange der Befehl kein $(…)
    # oder `…` enthält: bei [[ … -eq … ]] wertet bash (zsh bei vorhandenem Array)
    # Subskripte arithmetisch aus und führt darin auch zitierte Ersetzungen aus.
    if (CF[c, w0] ~ /[$g]/ && t0 != "[" && t0 != "[[") {                                             # $G pr merge …, $X 7
      if (HASMERGE) MENTION = 1
      for (k = w0 + 1; k <= C_nw[c]; k++) if (CW[c, k] ~ /(^|[^A-Za-z0-9_])merge([^A-Za-z0-9_-]|$)/) MENTION = 1
      continue
    }
    # gh hinter einem anderen Wort (do gh $a …, xargs gh, sudo gh …): Merge oder unklarer
    # Unterbefehl ($@, $a) blockt; gh ohne Unterbefehl hinter einem Starter auch. ("{ gh …"
    # landet schon oben: "{" trägt das Platzhalter-Flag g.) Alles hier wirkt nur, wenn
    # "merge" im Text steht (HASMERGE) – zur Laufzeit zusammengesetzt sieht es keiner.
    for (k = w0 + 1; k <= C_nw[c]; k++) {
      if (!isgh(c, k)) continue
      if (ghmerge(c, k)) MENTION = 1
      else if (HASMERGE && t0 ~ /^(xargs|parallel|sudo|doas|env|command|exec|builtin|nohup|time|nice|timeout|watch|eval|[{!]|do|then|else|elif)$/ && ghtail(c, k)) MENTION = 1
    }
    if (t0 == "alias" || t0 == "function" || t0 == "unalias") {
      for (k = w0 + 1; k <= C_nw[c]; k++) {
        split(CW[c, k], toks, /[ \t\n=]+/)
        for (p in toks) if (ghtok(toks[p])) MENTION = 1
      }
    }
  }
  # v2.6.1: Rechenauswertung (vom Leser außerhalb von '…' und <<'E' gesehen oder als
  # Befehlswort let/declare -i/[[ … -eq …) + Befehlsersetzung irgendwo + gh oder
  # Variable: zitierter Code wie 'a[$(gh …)]' kann bei der Auswertung laufen.
  # [ und test rechnen nicht (gemessen bash 3.2, zsh 5.9, ksh) und zählen nicht.
  if (RECHEN_T) RECHEN = 1
  if (NEULESEN_T) NEULESEN = 1
  if (HASMERGE && RECHEN && S ~ /\$\(|`/ && (HASGH || S ~ /\$[A-Za-z_{@*]/)) MENTION = 1
  # Shell liest Text neu (eval, bash -c, bash <<…) und nennt gh: blocken.
  if (HASMERGE && NEULESEN && HASGH) MENTION = 1
  print "UNTERM=" UNTERM; print "MERGES=" MERGES; print "MENTION=" MENTION
  if (m) {
    print "M_DEPTH=" C_depth[m]; print "M_SEP=" C_sep[m]; print "FDR=" C_fdr[m]
    UNSAFE = 0; GLOB = 0; ASSIGN_OTHER = 0; GHREPO = ""; GHREPO_F = ""
    for (k = 1; k <= C_nw[m]; k++) { if (CF[m, k] ~ /\$/) UNSAFE = 1; if (CF[m, k] ~ /g/) GLOB = 1 }
    for (k = 1; k <= M_NA; k++) {
      if (CW[m, k] ~ /^GH_REPO=/) { GHREPO = substr(CW[m, k], 9); GHREPO_F = CF[m, k] }
      else ASSIGN_OTHER = 1
    }
    PR = ""; PR_F = ""; REPO = M_PRE_REPO; REPO_F = M_PRE_REPO_F; MATCH = ""; MATCH_F = ""
    AUTO = 0; ADMIN = 0; DIS = 0; dd = 0; havepr = 0
    for (k = kmm + 1; k <= C_nw[m]; k++) {
      t = CW[m, k]; f = CF[m, k]
      if (!dd && t == "--") { dd = 1; continue }
      if (!dd && t ~ /^--./) {
        name = t; val = ""; hasval = 0; vf = f
        if (index(t, "=")) { name = substr(t, 1, index(t, "=") - 1); val = substr(t, index(t, "=") + 1); hasval = 1 }
        if (name == "--repo" || name == "--match-head-commit" || name == "--body" || name == "--subject" || name == "--body-file" || name == "--author-email") {
          if (!hasval) { val = CW[m, k + 1]; vf = CF[m, k + 1]; k++ }
          if (name == "--repo") { REPO = val; REPO_F = vf }
          if (name == "--match-head-commit") { MATCH = val; MATCH_F = vf }
        }
        else if (name == "--auto") AUTO = !isfalse(val)
        else if (name == "--admin") ADMIN = !isfalse(val)
        else if (name == "--disable-auto") DIS = !isfalse(val)
        continue
      }
      if (!dd && t ~ /^-./) {                                             # Kurzflags, auch gebündelt
        for (p = 2; p <= length(t); p++) {
          ch = substr(t, p, 1)
          if (index("RbtFA", ch)) {
            val = substr(t, p + 1); vf = f; sub(/^=/, "", val)
            if (val == "") { val = CW[m, k + 1]; vf = CF[m, k + 1]; k++ }
            if (ch == "R") { REPO = val; REPO_F = vf }
            break
          }
        }
        continue
      }
      if (!havepr) { PR = t; PR_F = f; havepr = 1 }
    }
    print "UNSAFE=" UNSAFE; print "GLOB=" GLOB; print "ASSIGN_OTHER=" ASSIGN_OTHER
    print "GHREPO=" GHREPO; print "GHREPO_F=" GHREPO_F
    print "PR=" PR; print "PR_F=" PR_F; print "REPO=" REPO; print "REPO_F=" REPO_F
    print "MATCH=" MATCH; print "MATCH_F=" MATCH_F
    print "AUTO=" AUTO; print "ADMIN=" ADMIN; print "DISABLE_AUTO=" DIS
    # Vorspann: alle Teilbefehle vor dem Merge
    ERW = 0; STRENG = (C_depth[m] == 0 && (C_sep[m] == "^" || C_sep[m] == "&&"))
    for (c = 1; c < m; c++) {
      if (C_kind[c] != "K") continue
      na = nassign(c); w0 = na + 1
      for (k = 1; k <= na; k++) if (CW[c, k] ~ /^(GH_REPO|GH_HOST|GH_CONFIG_DIR|GIT_DIR|GIT_WORK_TREE)=/) ERW = 1
      if (w0 <= C_nw[c]) {
        t0 = CW[c, w0]
        if (CF[c, w0] ~ /[$g]/) ERW = 1
        if (t0 ~ /^(cd|pushd|popd|chdir|source|\.|eval|exec|builtin|command|export|typeset|declare|alias|function|unset|unalias|hash|set|setopt|unsetopt|emulate|trap)$/) ERW = 1
        for (k = w0; k <= C_nw[c]; k++) if (CW[c, k] ~ /^(cd|pushd|popd|chdir)$/ || CW[c, k] ~ /(GH_REPO|GIT_DIR|GIT_WORK_TREE)=/) ERW = 1
      }
      if (C_depth[c] != 0 || !(C_sep[c] == "^" || C_sep[c] == "&&") || na != 0 || C_nw[c] != 2 || CW[c, 1] != "cd" || CF[c, 1] ~ /[$g]/) STRENG = 0
      else print "CD=" CF[c, 2] "\t" CW[c, 2]
    }
    print "ERW=" ERW; print "STRENG=" STRENG
  }
  print "OK=1"
}
