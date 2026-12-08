#!/usr/bin/env python3
"""
Met à jour data/classement.json (le classement du site) à partir du fichier
de sauvegarde de l'addon, LienDuSang.lua (dossier WTF/Account/<compte>/SavedVariables).

Utilisation : python3 scripts/sync_classement.py <LienDuSang.lua> [--mtime-ms <date du fichier dans le jeu, en ms>] [--out data/classement.json]
Réutilise la lecture du pont (pont/lds_bridge.py) et fusionne en plus les doublons
de nom propres à WoW Forever (« Esrash » / « Esrash Aktar »).
"""
import json
import os
import sys
import time

# Les dates du site sont à l'heure de Paris, quel que soit l'ordinateur qui lance le script.
os.environ["TZ"] = "Europe/Paris"
if hasattr(time, "tzset"):
    time.tzset()
from datetime import datetime
from zoneinfo import ZoneInfo

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "pont"))
import lds_bridge as B  # noqa: E402

PARIS = ZoneInfo("Europe/Paris")


def key(full):
    full = str(full or "")
    name, _, realm = full.partition("-")
    return (name + "-" + realm.replace(" ", "").replace("'", "")).lower() if realm else name.lower()


def merge_aliases(db):
    """Regroupe sous un seul joueur les formes d'un même nom (écho de ses propres messages)."""
    board = db.get("board") or {}
    aliases = db.get("aliases") or {}
    self_names = db.get("selfName") or {}
    canon = {}
    for mine, set_ in aliases.items():
        for alias in (set_ or {}):
            canon[alias] = mine
    # Sans alias appris (ancienne version), « Prénom » et « Prénom Nom » d'un même personnage :
    chars = {k for k in (db.get("chars") or {})}
    for k in list(board):
        base = k.split("-")[0]
        for c in chars:
            cbase = c.split("-")[0]
            if base != cbase and base.startswith(cbase + " "):
                canon.setdefault(k, c)
    merged = {}
    for k, s in board.items():
        if not isinstance(s, dict):
            continue
        target = canon.get(k, canon.get(key(s.get("full")), k))
        if target in self_names:
            s = dict(s, name=B.short(self_names[target]))
        cur = merged.get(target)
        if not cur or (s.get("t") or 0) > (cur.get("t") or 0):
            if target in self_names:
                s["name"] = B.short(self_names[target])
            elif cur and cur.get("name") and len(cur["name"]) > len(s.get("name") or ""):
                s["name"] = cur["name"]
            merged[target] = s
    db["board"] = merged
    return db


def clean_exploits(data, db):
    """Un exploit envoyé par soi-même revient en écho sous l'autre forme du nom : on n'en garde qu'un."""
    self_names = [B.short(n) for n in (db.get("selfName") or {}).values()]
    seen, out = [], []
    for e in data.get("exploits", []):
        name = e.get("joueur") or ""
        for full in self_names:
            if full != name and full.startswith(name + " "):
                name = full
        e["joueur"] = name
        t = datetime.fromisoformat(e["date"]).timestamp() if e.get("date") else 0
        if any(n == name and x == e.get("texte") and abs(t - tt) < 120 for n, x, tt in seen):
            continue
        seen.append((name, e.get("texte"), t))
        out.append(e)
    data["exploits"] = out


WEEK, MONDAY = 604800, 345600
BOARD_KEYS = ["pts", "lvl", "hk", "sec", "deaths"]
GOAL_DEFAULT = {"key": "pts", "target": 2000}
# Défi automatique de la semaine (même rotation que l'addon : LDS.CHALLENGES).
CHALLENGES = [{"key": "pts", "target": 2000}, {"key": "hk", "target": 250}, {"key": "lvl", "target": 25}, {"key": "sec", "target": 100 * 3600}]
GOAL_LABELS = {"pts": "Général", "lvl": "Leveling", "hk": "PvP", "sec": "Temps de jeu"}


def week_dates(wk):
    start = datetime.fromtimestamp(MONDAY + wk * WEEK, PARIS)
    return start.date().isoformat(), datetime.fromtimestamp(MONDAY + wk * WEEK + 6 * 86400, PARIS).date().isoformat()


def honor_and_goal(data, db, when):
    """Tableau d'honneur (podiums des 12 dernières semaines) et objectif de guilde de la semaine."""
    cur = int((when - MONDAY) // WEEK)
    honor = db.get("honor") or {}
    self_names = {k: B.short(v) for k, v in (db.get("selfName") or {}).items()}
    weeks = []
    for wk_raw, w in honor.items():
        try:
            wk = int(wk_raw)
        except (TypeError, ValueError):
            continue
        if wk > cur or wk < cur - 12 or not isinstance(w, dict):
            continue
        players = [p for p in (w.get("players") or {}).values() if isinstance(p, dict)]
        podiums = {}
        for k in BOARD_KEYS:
            ranked = sorted((p for p in players if (p.get(k) or 0) > 0), key=lambda p: (-(p.get(k) or 0), p.get("n") or ""))[:3]
            podiums[k] = [{"nom": self_names.get(key(p.get("full") or ""), p.get("n") or B.short(p.get("full") or "?")),
                           "classe": p.get("c") or "", "valeur": p.get(k) or 0} for p in ranked]
        if any(podiums.values()):
            debut, fin = week_dates(wk)
            weeks.append({"semaine": wk, "debut": debut, "fin": fin, "en_cours": wk == cur, "podiums": podiums})
    weeks.sort(key=lambda x: -x["semaine"])
    data["honneur"] = weeks
    # Activité de la guilde semaine après semaine (membres qui ont joué, heures, victoires)
    act = []
    for wk_raw, w in honor.items():
        try:
            wk = int(wk_raw)
        except (TypeError, ValueError):
            continue
        if wk > cur or wk < cur - 12 or not isinstance(w, dict):
            continue
        players = [p for p in (w.get("players") or {}).values() if isinstance(p, dict)]
        actifs = sum(1 for p in players if (p.get("sec") or 0) > 0)
        if actifs:
            debut, _ = week_dates(wk)
            act.append({"debut": debut, "en_cours": wk == cur, "actifs": actifs,
                        "heures": round(sum(p.get("sec") or 0 for p in players) / 3600, 1),
                        "victoires": sum(p.get("hk") or 0 for p in players)})
    data["activite"] = sorted(act, key=lambda x: x["debut"])
    # Records de la guilde (meilleure semaine dans chaque catégorie)
    records = {}
    for k, r in (db.get("records") or {}).items():
        if k in BOARD_KEYS and isinstance(r, dict) and (r.get("v") or 0) > 0:
            debut, _ = week_dates(int(r.get("wk") or 0))
            records[k] = {"nom": self_names.get(key(r.get("full") or ""), r.get("n") or B.short(r.get("full") or "?")),
                          "classe": r.get("c") or "", "valeur": r.get("v"), "debut": debut}
    # Complète avec le tableau d'honneur (sauvegardes d'avant les records, en 1.5.x)
    for wk_raw, w in honor.items():
        try:
            wk = int(wk_raw)
        except (TypeError, ValueError):
            continue
        for p in ((w or {}).get("players") or {}).values():
            if not isinstance(p, dict):
                continue
            for k in BOARD_KEYS:
                v = p.get(k) or 0
                if v > 0 and v > (records.get(k) or {}).get("valeur", 0):
                    records[k] = {"nom": self_names.get(key(p.get("full") or ""), p.get("n") or B.short(p.get("full") or "?")),
                                  "classe": p.get("c") or "", "valeur": v, "debut": week_dates(wk)[0]}
    data["records"] = records
    g = db.get("goal") or {}
    auto = not (isinstance(g, dict) and g.get("wk") == cur and g.get("key") in GOAL_LABELS)
    if auto:
        g = CHALLENGES[cur % len(CHALLENGES)]
    total = 0
    w = honor.get(cur) or honor.get(str(cur)) or {}
    for p in (w.get("players") or {}).values():
        if isinstance(p, dict):
            total += p.get(g["key"]) or 0
    target = g.get("target") or 1
    data["objectif"] = {"categorie": g["key"], "libelle": GOAL_LABELS[g["key"]], "cible": target,
                        "progression": total, "atteint": total >= target, "defi": auto}


BADGES = [("centurion", "Centurion", "100 victoires PvP en une semaine"), ("marathon", "Marathon", "20 h de jeu en une semaine"),
          ("fusee", "Fusée", "5 niveaux gagnés en une semaine"), ("increvable", "Increvable", "Une semaine entière sans mourir"),
          ("champion", "Champion", "1er du classement Général d'une semaine"), ("pilier", "Pilier", "Sur un podium 4 semaines de suite")]


def player_pages(data, db, when):
    """Page de chaque joueur sur le site : ses 12 dernières semaines, podiums, records et badges."""
    cur = int((when - MONDAY) // WEEK)
    honor = db.get("honor") or {}
    self_names = {k: B.short(v) for k, v in (db.get("selfName") or {}).items()}
    def nom_of(full, n):
        return self_names.get(key(full or ""), n or B.short(full or "?"))
    hist = {}
    for wk_raw, w in honor.items():
        try:
            wk = int(wk_raw)
        except (TypeError, ValueError):
            continue
        if wk > cur or wk < cur - 12 or not isinstance(w, dict):
            continue
        for p in (w.get("players") or {}).values():
            if isinstance(p, dict):
                hist.setdefault(nom_of(p.get("full"), p.get("n")), {})[wk] = {k: p.get(k) or 0 for k in BOARD_KEYS}
    badges = {}
    def give(nom, bid, wk):
        badges.setdefault(nom, {}).setdefault(bid, wk)
    for nom, weeks in hist.items():
        for wk, v in weeks.items():
            if v["hk"] >= 100: give(nom, "centurion", wk)
            if v["sec"] >= 20 * 3600: give(nom, "marathon", wk)
            if v["lvl"] >= 5: give(nom, "fusee", wk)
            if wk < cur and v["sec"] >= 5 * 3600 and v["deaths"] == 0: give(nom, "increvable", wk)
    podiums, streak = {}, {}
    for w in sorted(data.get("honneur") or [], key=lambda x: x["semaine"]):
        if w.get("en_cours"):
            continue
        on = set()
        for k in ("pts", "lvl", "hk", "sec", "deaths"):
            for rank, e in enumerate(w["podiums"].get(k) or [], 1):
                podiums.setdefault(e["nom"], []).append({"debut": w["debut"], "categorie": k, "rang": rank, "valeur": e["valeur"]})
                if k != "deaths":
                    on.add(e["nom"])
                if k == "pts" and rank == 1:
                    give(e["nom"], "champion", w["semaine"])
        for nom in on:
            s = streak.get(nom)
            streak[nom] = (s[0] + 1 if s and s[1] == w["semaine"] - 1 else 1, w["semaine"])
            if streak[nom][0] >= 4:
                give(nom, "pilier", w["semaine"])
    for k, rec in (db.get("badges") or {}).items():
        if isinstance(rec, dict):
            nom = nom_of(rec.get("full") or k, rec.get("n"))
            for bid, wk in (rec.get("got") or {}).items():
                give(nom, bid, wk)
    info = {r["nom"]: r for r in ((data.get("classements") or {}).get("pts") or {}).get("total") or []}
    totals = {k: {r["nom"]: r["valeur"] for r in ((data.get("classements") or {}).get(k) or {}).get("total") or []} for k in BOARD_KEYS}
    out = {}
    for nom in set(info) | set(hist):
        r = info.get(nom) or {}
        weeks = hist.get(nom) or {}
        out[nom] = {
            "classe": r.get("classe", ""), "niveau": r.get("niveau"), "titre": r.get("titre", ""),
            "total": {k: totals[k].get(nom) for k in BOARD_KEYS},
            "semaines": [dict(debut=week_dates(wk)[0], **weeks[wk]) for wk in sorted(weeks)],
            "podiums": sorted(podiums.get(nom, []), key=lambda x: (x["rang"], x["debut"])),
            "records": [dict(categorie=k, **v) for k, v in (data.get("records") or {}).items() if v.get("nom") == nom],
            "badges": [{"id": b, "nom": n, "desc": d} for b, n, d in BADGES if b in badges.get(nom, {})],
        }
    data["joueurs"] = out


def main():
    args = sys.argv[1:]
    src = args[0]
    out = os.path.join(ROOT, "data", "classement.json")
    mtime = os.path.getmtime(src)
    if "--out" in args:
        out = args[args.index("--out") + 1]
    if "--mtime-ms" in args:
        mtime = float(args[args.index("--mtime-ms") + 1]) / 1000
    parsed = B.parse_savedvariables(src)
    db = parsed.get("LDS_DB") if isinstance(parsed, dict) and "LDS_DB" in parsed else parsed
    if not isinstance(db, dict) or not db:
        sys.exit("Fichier LienDuSang.lua illisible ou vide.")
    db = merge_aliases(db)
    data = B.build_site_data(db)
    clean_exploits(data, db)
    honor_and_goal(data, db, mtime)
    player_pages(data, db, mtime)
    data["guilde"] = "Lien du Sang"
    data["mis_a_jour"] = datetime.fromtimestamp(mtime, PARIS).isoformat(timespec="seconds")
    old = None
    if os.path.exists(out):
        with open(out, encoding="utf-8") as f:
            old = json.load(f)
    strip = lambda d: {k: v for k, v in (d or {}).items() if k != "mis_a_jour"}
    if old is not None and strip(old) == strip(data) and old.get("mis_a_jour") == data["mis_a_jour"]:
        print("Rien de nouveau.")
        return 0
    with open(out, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(f"{data['joueurs_classes']} joueurs classés, {len(data['sorties'])} sorties, {len(data['exploits'])} exploits. "
          f"Fichier du jeu daté du {data['mis_a_jour']}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
