#!/usr/bin/env python3
"""verbrauch.py – Verbrauch je Rolle aus den lokalen Transkripten (MIGRATE-027, v4 P0).

Misst ohne Modell und sendet nichts: liest ~/.claude/projects/**.jsonl (message.usage, je Anfrage einmal)
und die Session-Metadaten der Desktop-App (Titel, gestartet von), rechnet das API-Preis-Äquivalent
und schreibt Text oder JSON auf stdout.

  verbrauch.py bericht [--von JJJJ-MM-TT] [--bis JJJJ-MM-TT] [--json]   Baseline je Rolle
  verbrauch.py p90 --ab ISO-ZEIT [--json]                              Kontext-P90 neuer Sessions ab ISO-ZEIT
  verbrauch.py plan [--json]                                           get_usage-Ablesungen aus den Transkripten
  verbrauch.py proportion [--json]                                     API-Äquivalent je Prozentpunkt Wochenlimit

Rollen: HQ (Desktop-Titel beginnt mit „HQ“ oder Ordner hq-…), Unter-Session (von einer anderen Session
gestartet), Subagent (…/subagents/), Sonstiges (alles andere: eigene Sessions, Terminal, claude -p).
Preise in $ pro 1 Mio. Tokens wie in der v4-Spezifikation (Annahme, nicht amtlich):
input, output, cache_write_5m, cache_write_1h, cache_read.
Datumsgrenzen in UTC (Zeitstempel der Transkripte).
"""
import argparse, glob, json, os, re, sys
from collections import Counter, defaultdict
from datetime import datetime
from typing import Any, Dict, Iterator

HOME = os.environ.get("VERBRAUCH_HOME", os.path.expanduser("~/.claude"))
APP = os.environ.get("VERBRAUCH_APP", os.path.expanduser("~/Library/Application Support/Claude/claude-code-sessions"))
PREIS = {"opus": (4, 20, 5, 8, .20), "sonnet": (2, 10, 2.5, 4, .10), "haiku": (.10, .50, .125, .20, .01),
         "haiku_gross": (.50, 2.50, .625, 1.0, .05), "fable": (8, 40, 10, 16, .20)}
ROLLEN = ("HQ", "Unter-Session", "Subagent", "Sonstiges")


def familie(m):
    m = m or ""
    for k in ("opus", "sonnet", "haiku", "fable"):
        if k in m:
            return k
    return None


def kosten(fam, u):
    if fam == "haiku" and kontext(u) > 100_000:
        fam = "haiku_gross"
    p = PREIS[fam]
    return (u["in"] * p[0] + u["out"] * p[1] + u["cw5"] * p[2] + u["cw1"] * p[3] + u["cr"] * p[4]) / 1e6


def kontext(u):
    return u["in"] + u["cw5"] + u["cw1"] + u["cr"]


def desktop_karte():
    """CLI-Session-ID → (Rolle, Titel) aus den Metadaten der Desktop-App."""
    karte = {}
    for f in glob.glob(os.path.join(APP, "*", "*", "local_*.json")):
        try:
            d = json.load(open(f))
        except (OSError, ValueError):
            continue
        titel = d.get("title") or ""
        if re.match(r"(?i)hq\b", titel) or "/hq-" in (d.get("cwd") or ""):
            rolle = "HQ"
        elif (d.get("spawnedFrom") or {}).get("sessionId"):
            rolle = "Unter-Session"
        else:
            rolle = "Sonstiges"
        for k in ("cliSessionId", "lastAssistantCliSessionId"):
            if d.get(k):
                karte[d[k]] = (rolle, titel)
    return karte


def zeilen(von=None, bis=None) -> Iterator[Dict[str, Any]]:
    """Je API-Anfrage eine Zeile: Datei, Rolle, Familie, Zeit, Usage. Doppelte (Resume) einmal."""
    karte = desktop_karte()
    gesehen = set()
    for f in glob.glob(os.path.join(HOME, "projects", "**", "*.jsonl"), recursive=True):
        rel = os.path.relpath(f, os.path.join(HOME, "projects"))
        teile = rel.split(os.sep)
        sub = "subagents" in teile
        sid = teile[1] if sub else os.path.splitext(teile[-1])[0]
        if sub:
            rolle = "Subagent"
        elif sid in karte:
            rolle = karte[sid][0]
        else:
            rolle = "HQ" if "-hq-" in teile[0] else "Sonstiges"
        try:
            fh = open(f, errors="ignore")
        except OSError:
            continue
        with fh:
            for line in fh:
                if '"usage"' not in line or '"assistant"' not in line:
                    continue
                try:
                    o = json.loads(line)
                except ValueError:
                    continue
                if o.get("type") != "assistant":
                    continue
                ts = o.get("timestamp") or ""
                if (von and ts[:10] < von) or (bis and ts[:10] > bis):
                    continue
                m = o.get("message") or {}
                u = m.get("usage") or {}
                fam = familie(m.get("model"))
                key = o.get("requestId") or m.get("id")
                if not fam or not key or key in gesehen:
                    continue
                gesehen.add(key)
                cc = u.get("cache_creation") or {}
                cw1, cw5 = cc.get("ephemeral_1h_input_tokens"), cc.get("ephemeral_5m_input_tokens")
                if cw1 is None and cw5 is None:
                    cw5, cw1 = u.get("cache_creation_input_tokens", 0), 0
                zeile: Dict[str, Any] = dict(datei=f, sid=sid, sub=sub, rolle=rolle, fam=fam, ts=ts,
                           u={"in": u.get("input_tokens", 0) or 0, "out": u.get("output_tokens", 0) or 0,
                              "cw5": cw5 or 0, "cw1": cw1 or 0, "cr": u.get("cache_read_input_tokens", 0) or 0})
                yield zeile


def erste_ts():
    """Zeitpunkt der ersten Anfrage je Datei über alle Tage. Wer vor dem Fenster begann, ist keine neue Session
    (Startlast und P90 zählen sonst mehrtägige Sessions als neu, MIGRATE-028)."""
    out = {}
    for f in glob.glob(os.path.join(HOME, "projects", "**", "*.jsonl"), recursive=True):
        try:
            fh = open(f, errors="ignore")
        except OSError:
            continue
        with fh:
            for line in fh:
                if '"usage"' not in line or '"assistant"' not in line:
                    continue
                try:
                    o = json.loads(line)
                except ValueError:
                    continue
                if o.get("type") == "assistant" and o.get("timestamp"):
                    out[f] = o["timestamp"]
                    break
    return out


def quantil(xs, q):
    xs = sorted(xs)
    return xs[min(len(xs) - 1, int(len(xs) * q))] if xs else 0


def bericht(von, bis):
    rs = list(zeilen(von, bis))
    for r in rs:
        r["k"] = kosten(r["fam"], r["u"])
    summe = sum(r["k"] for r in rs)
    gesamt = summe or 1
    je_rolle, je_fam, teile, ttl = Counter(), Counter(), Counter(), defaultdict(Counter)
    kontexte, erste, start = defaultdict(list), {}, defaultdict(list)
    for r in rs:
        u = r["u"]
        je_rolle[r["rolle"]] += r["k"]
        je_fam[r["fam"]] += r["k"]
        p = PREIS["haiku_gross" if r["fam"] == "haiku" and kontext(u) > 100_000 else r["fam"]]
        teile["cache_lesen"] += u["cr"] * p[4] / 1e6
        teile["cache_schreiben"] += (u["cw5"] * p[2] + u["cw1"] * p[3]) / 1e6
        teile["output"] += u["out"] * p[1] / 1e6
        teile["input"] += u["in"] * p[0] / 1e6
        ttl[r["rolle"]]["1h"] += u["cw1"]
        ttl[r["rolle"]]["5m"] += u["cw5"]
        if not r["sub"]:
            kontexte[r["rolle"]].append(kontext(u))
        if r["datei"] not in erste or r["ts"] < erste[r["datei"]][0]:
            erste[r["datei"]] = (r["ts"], kontext(u), r["rolle"])
    anfang = erste_ts()
    for datei, (ts, k, rolle) in erste.items():
        g = anfang.get(datei, ts)[:10]
        if (von and g < von) or (bis and g > bis):
            continue   # Session begann außerhalb des Fensters: ihre erste Anfrage hier ist keine Startlast
        start[rolle].append(k)
    haupt = [k for rolle in kontexte for k in kontexte[rolle]]
    haupt_start = [k for rolle in start if rolle != "Subagent" for k in start[rolle]]
    gross = sum(r["k"] for r in rs if not r["sub"] and kontext(r["u"]) >= 400_000)
    return {
        "zeitraum": {"von": von, "bis": bis, "anfragen": len(rs), "sessions": len({r["sid"] for r in rs if not r["sub"]})},
        "kosten_usd": round(summe, 2),
        "anteil_rolle_pct": {k: round(je_rolle[k] / gesamt * 100, 1) for k in ROLLEN},
        "anteil_modell_pct": {k: round(v / gesamt * 100, 1) for k, v in je_fam.most_common()},
        "anteil_bestandteil_pct": {k: round(v / gesamt * 100, 1) for k, v in teile.most_common()},
        "anteil_ueber_400k_pct": round(gross / gesamt * 100, 1),
        "kontext_haupt_k": {"median": round(quantil(haupt, .5) / 1e3), "p90": round(quantil(haupt, .9) / 1e3),
                            "max": round(max(haupt or [0]) / 1e3)},
        "kontext_je_rolle_median_k": {k: round(quantil(kontexte[k], .5) / 1e3) for k in ROLLEN if kontexte[k]},
        "startlast_k": {"haupt_median": round(quantil(haupt_start, .5) / 1e3),
                        **{k: round(quantil(start[k], .5) / 1e3) for k in ROLLEN if start[k]}},
        "cache_schreiben_1h_pct": {k: round(ttl[k]["1h"] / ((ttl[k]["1h"] + ttl[k]["5m"]) or 1) * 100, 1)
                                   for k in ROLLEN if ttl[k]["1h"] + ttl[k]["5m"]},
    }


def p90(ab):
    """Kontext je Anfrage in Haupt-Sessions, deren erste Anfrage ab `ab` liegt (neue Sessions mit Deckel)."""
    rs = [r for r in zeilen(ab[:10], None) if not r["sub"]]
    anfang = erste_ts()   # über alle Tage: eine Session von vor `ab` ist nicht neu, auch wenn sie nach `ab` weiterläuft
    ist_neu = {r["datei"] for r in rs if anfang.get(r["datei"], r["ts"]) >= ab}
    neu = [kontext(r["u"]) for r in rs if r["datei"] in ist_neu]
    return {"ab": ab, "sessions": len(ist_neu), "anfragen": len(neu),
            "median_k": round(quantil(neu, .5) / 1e3), "p90_k": round(quantil(neu, .9) / 1e3),
            "max_k": round(max(neu or [0]) / 1e3), "ziel_p90_k": 320}


PLAN_RE = re.compile(r'Weekly (?:·|\\u00b7) all models.{0,60}?percentUsed\W{1,8}(\d+).{0,60}?resetsAt\W{1,8}([0-9T:.\-]+Z)')


def plan():
    """Ablesungen des Wochenlimits (get_usage) aus allen Transkripten: Zeit, Prozent, Reset."""
    out = {}
    for f in glob.glob(os.path.join(HOME, "projects", "**", "*.jsonl"), recursive=True):
        try:
            fh = open(f, errors="ignore")
        except OSError:
            continue
        with fh:
            for line in fh:
                if "percentUsed" not in line or '"tool_result"' not in line:
                    continue
                m = PLAN_RE.search(line)
                ts = re.search(r'"timestamp":"([^"]+)"', line)
                if m and ts:
                    out[ts.group(1)] = {"ts": ts.group(1), "prozent": int(m.group(1)), "reset": m.group(2)}
    return [out[k] for k in sorted(out)]


def proportion():
    """Frage 13: API-Äquivalent je Prozentpunkt Wochenlimit zwischen aufeinanderfolgenden Ablesungen derselben Woche."""
    ab = plan()
    if len(ab) < 2:
        return []
    rs = list(zeilen(ab[0]["ts"][:10], None))
    out = []
    for a, b in zip(ab, ab[1:]):
        if abs((datetime.strptime(a["reset"][:19], "%Y-%m-%dT%H:%M:%S")
                - datetime.strptime(b["reset"][:19], "%Y-%m-%dT%H:%M:%S")).total_seconds()) > 3600:
            continue   # Wochenwechsel dazwischen (anderer Reset-Zeitpunkt; früher verglich das nur die Stunde)
        d = b["prozent"] - a["prozent"]
        k = sum(kosten(r["fam"], r["u"]) for r in rs if a["ts"] <= r["ts"] < b["ts"])
        out.append({"von": a["ts"][:16], "bis": b["ts"][:16], "prozentpunkte": d, "usd": round(k, 2),
                    "usd_je_punkt": round(k / d, 2) if d > 0 else None})
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("modus", choices=("bericht", "p90", "plan", "proportion"))
    ap.add_argument("--von"); ap.add_argument("--bis"); ap.add_argument("--ab")
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()
    if a.modus == "bericht":
        res = bericht(a.von, a.bis)
    elif a.modus == "p90":
        if not a.ab:
            ap.error("p90 braucht --ab")
        res = p90(a.ab)
    elif a.modus == "plan":
        res = plan()
    else:
        res = proportion()
    json.dump(res, sys.stdout, ensure_ascii=False, indent=None if a.json else 2)
    print()


if __name__ == "__main__":
    main()
