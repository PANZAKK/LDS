#!/usr/bin/env python3
"""
Met à jour data/classement.json (le classement du site) à partir du fichier
de sauvegarde de l'addon, LienDuSang.lua (dossier WTF/Account/<compte>/SavedVariables).

Utilisation : python3 scripts/sync_classement.py <LienDuSang.lua> [--mtime-ms <date du fichier dans le jeu, en ms>] [--out data/classement.json]
Réutilise la lecture du pont (pont/lds_bridge.py) et fusionne en plus les doublons
de nom propres à WoW Forever (« Esrash » / « Esrash Aktar »).
"""
import json
import math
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
# Défi automatique de la semaine (même rotation et même calcul que l'addon : LDS.CHALLENGES, LDS:AutoTarget).
# Cible : le total de la guilde la semaine d'avant + 10 %, arrondi, jamais sous le minimum.
CHALLENGES = [{"key": "pts", "target": 2000}, {"key": "hk", "target": 250}, {"key": "lvl", "target": 25}, {"key": "sec", "target": 100 * 3600}]
GOAL_STEP = {"pts": 50, "hk": 10, "lvl": 1, "sec": 5 * 3600}
GOAL_LABELS = {"pts": "Général", "lvl": "Leveling", "hk": "PvP", "sec": "Temps de jeu"}
TITLES = [(0, "Recrue de sang"), (500, "Lame"), (1500, "Croc"), (4000, "Écorcheur"), (10000, "Champion du Sang")]


def week_of(when):
    return int((when - MONDAY) // WEEK)


def honor_week(honor, wk):
    w = honor.get(wk) or honor.get(str(wk)) or {}
    return [p for p in ((w.get("players") or {}).values() if isinstance(w, dict) else []) if isinstance(p, dict)]


def auto_target(k, prev_total, minimum):
    step = GOAL_STEP[k]
    return int(math.ceil(max(minimum, (prev_total or 0) * 1.1) / step) * step)


def next_title(points):
    for p, name in TITLES:
        if points < p:
            return {"nom": name, "manque": p - points}
    return None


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
            suivis = sum(1 for p in players if any((p.get(k) or 0) > 0 for k in BOARD_KEYS))
            nom = lambda p: self_names.get(key(p.get("full") or ""), p.get("n") or B.short(p.get("full") or "?"))
            # Meilleure progression : points de la semaine comparés à sa propre moyenne des 4 semaines d'avant (2 semaines au moins).
            prog = []
            for p in players:
                before = [q.get("pts") or 0 for w2 in range(wk - 4, wk) for q in honor_week(honor, w2) if q.get("full") == p.get("full")]
                before = [v for v in before if v > 0]
                if len(before) >= 2 and (p.get("pts") or 0) > 0:
                    gain = (p.get("pts") or 0) - sum(before) / len(before)
                    if gain > 0:
                        prog.append({"nom": nom(p), "classe": p.get("c") or "", "valeur": int(round(gain))})
            prog.sort(key=lambda x: (-x["valeur"], x["nom"]))
            # Recrues : arrivés dans la guilde depuis moins de 4 semaines (date d'arrivée notée par l'addon, 1.8.0 et plus).
            joined = db.get("joined") or {}
            start = MONDAY + wk * WEEK
            rec = [p for p in players if (p.get("pts") or 0) > 0 and start - 21 * 86400 <= (joined.get(nom(p)) or 0) < start + WEEK]
            rec.sort(key=lambda p: (-(p.get("pts") or 0), nom(p)))
            weeks.append({"semaine": wk, "debut": debut, "fin": fin, "en_cours": wk == cur, "podiums": podiums,
                          "joueurs_suivis": suivis, "peu_de_joueurs": suivis < 3,
                          "progression": prog[:3],
                          "recrues": [{"nom": nom(p), "classe": p.get("c") or "", "valeur": p.get("pts") or 0} for p in rec[:3]]})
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
        c = CHALLENGES[cur % len(CHALLENGES)]
        prev = sum(p.get(c["key"]) or 0 for p in honor_week(honor, cur - 1))
        g = {"key": c["key"], "target": auto_target(c["key"], prev, c["target"])}
    k = g["key"]
    players = honor_week(honor, cur)
    total = sum(p.get(k) or 0 for p in players)
    target = g.get("target") or 1
    parts = sorted(({"nom": self_names.get(key(p.get("full") or ""), p.get("n") or B.short(p.get("full") or "?")),
                     "valeur": p.get(k) or 0} for p in players if (p.get(k) or 0) > 0), key=lambda x: (-x["valeur"], x["nom"]))
    for x in parts:
        x["part"] = round(100 * x["valeur"] / total) if total else 0
    debut, _ = week_dates(cur)
    data["objectif"] = {"categorie": k, "libelle": GOAL_LABELS[k], "cible": target, "semaine": debut,
                        "progression": total, "atteint": total >= target, "defi": auto, "contributions": parts[:10]}


BADGES = [("centurion", "Centurion", "100 victoires PvP en une semaine"), ("marathon", "Marathon", "20 h de jeu en une semaine"),
          ("fusee", "Fusée", "5 niveaux gagnés en une semaine"), ("increvable", "Increvable", "Une semaine entière sans mourir"),
          ("champion", "Champion", "1er du classement Général d'une semaine"), ("pilier", "Pilier", "Sur un podium 4 semaines de suite"),
          ("fidele", "Fidèle", "4 semaines avec au moins 1 h de jeu"), ("veteran", "Vétéran", "12 semaines avec au moins 1 h de jeu"),
          ("artisan", "Artisan", "10 demandes de métier livrées"), ("maitreartisan", "Maître artisan", "50 demandes de métier livrées"),
          ("maitrise", "Maîtrise", "300 dans un métier")]


def player_pages(data, db, when, players=None):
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
        actives = sorted(wk for wk, v in weeks.items() if v["sec"] >= 3600)
        if len(actives) >= 4: give(nom, "fidele", actives[3])
        if len(actives) >= 12: give(nom, "veteran", actives[11])
        for wk, v in weeks.items():
            if v["hk"] >= 100: give(nom, "centurion", wk)
            if v["sec"] >= 20 * 3600: give(nom, "marathon", wk)
            if v["lvl"] >= 5: give(nom, "fusee", wk)
            if wk < cur and v["sec"] >= 5 * 3600 and v["deaths"] == 0: give(nom, "increvable", wk)
    # Atelier : 10 et 50 livraisons
    done = sorted((d for d in ((db.get("atelier") or {}).get("done") or {}).values() if isinstance(d, dict) and d.get("by") and d.get("kind") != "p"),
                  key=lambda d: d.get("t") or 0)
    nb = {}
    for d in done:
        nb[d["by"]] = nb.get(d["by"], 0) + 1
        if nb[d["by"]] == 10: give(d["by"], "artisan", week_of(d.get("t") or 0))
        if nb[d["by"]] == 50: give(d["by"], "maitreartisan", week_of(d.get("t") or 0))
    # Maîtrise : 300 dans un métier (annuaire de l'Atelier, et métiers du propriétaire de la sauvegarde)
    at = db.get("atelier") or {}
    def at300(profs):
        return any(isinstance(p, dict) and (p.get("s") or 0) >= 300 for p in (profs or {}).values())
    for e in (at.get("dir") or {}).values():
        if isinstance(e, dict) and e.get("name") and at300(e.get("profs")):
            give(e["name"], "maitrise", cur)
    owner = next(iter((db.get("selfName") or {}).values()), None)
    if owner and at300(at.get("me")):
        give(B.short(owner), "maitrise", cur)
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
    # Fiches complètes pour TOUS les joueurs (pas seulement le top 10 des classements).
    info = {p["nom"]: p for p in (players or [])}
    roster = {m.get("name"): m for m in ((db.get("roster") or {}).get("members") or []) if isinstance(m, dict)}
    joined = db.get("joined") or {}
    out = {}
    for nom in set(info) | set(hist):
        r = info.get(nom) or {}
        weeks = hist.get(nom) or {}
        tot = r.get("total") or {}
        out[nom] = {
            "classe": r.get("classe", ""), "niveau": r.get("niveau"), "titre": r.get("titre", ""),
            "prochain_titre": next_title(tot.get("pts") or 0) if r else None,
            "version": r.get("version", ""), "arrivee": B.iso(joined[nom]) if joined.get(nom) else None,
            "parrain": (db.get("parrains") or {}).get(nom),
            "ancien": bool(roster) and nom not in roster,
            "total": {k: tot.get(k) for k in BOARD_KEYS},
            "semaines": [dict(debut=week_dates(wk)[0], **weeks[wk]) for wk in sorted(weeks)],
            "podiums": sorted(podiums.get(nom, []), key=lambda x: (x["rang"], x["debut"])),
            "records": [dict(categorie=k, **v) for k, v in (data.get("records") or {}).items() if v.get("nom") == nom],
            "badges": [{"id": b, "nom": n, "desc": d} for b, n, d in BADGES if b in badges.get(nom, {})],
        }
    data["joueurs"] = out


CLASS_FR = {"WARRIOR": "Guerrier", "PALADIN": "Paladin", "HUNTER": "Chasseur", "ROGUE": "Voleur", "PRIEST": "Prêtre",
            "SHAMAN": "Chaman", "MAGE": "Mage", "WARLOCK": "Démoniste", "DRUID": "Druide", "DEATHKNIGHT": "Chevalier de la mort",
            "MONK": "Moine", "DEMONHUNTER": "Chasseur de démons", "EVOKER": "Évocateur"}


CLASSES = ["DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR"]  # les 9 classes de WoW Forever
SECONDARY = {"Cuisine", "Secourisme", "Pêche"}


def recrutement(data, db):
    """Classes à recruter (même règle que l'addon) : membres actifs (vus ces 30 jours) par classe ;
    à recruter si personne ne la joue ou si elle compte moins des 3/4 de la moyenne. + métiers sans personne."""
    roster = db.get("roster") or {}
    count, actifs = {c: 0 for c in CLASSES}, 0
    for m in roster.get("members") or []:
        if not isinstance(m, dict):
            continue
        try:
            away = float(m["away"]) if m.get("away") is not None else None
        except (TypeError, ValueError):
            away = None
        if m.get("online") or away is None or away < 30 * 24:
            actifs += 1
            if m.get("classFile") in count:
                count[m["classFile"]] += 1
    if not actifs:
        return
    moyenne = actifs / len(CLASSES)
    ordre = sorted(CLASSES, key=lambda c: (count[c], CLASS_FR[c]))
    voulues = [c for c in ordre if count[c] == 0 or count[c] < moyenne * .75]
    data["recrutement"] = {
        "actifs": actifs, "moyenne": round(moyenne, 1),
        "classes": [{"classe": c, "nom": CLASS_FR[c], "n": count[c], "a_recruter": c in voulues} for c in ordre],
        "recherchees": [CLASS_FR[c] for c in voulues],
        "metiers": ((data.get("atelier") or {}).get("manquants") or {}).get("aucun") or [],
        "date": B.iso(roster.get("t")) if roster.get("t") else None,
    }


def members_list(data, db, players, when):
    """Tous les membres de la guilde (liste du jeu), avec ou sans l'addon, + arrivées, départs et anciens membres."""
    roster = db.get("roster") or {}
    by_name = {p["nom"]: p for p in players}
    joined, left = db.get("joined") or {}, db.get("left") or {}
    out = []
    for m in roster.get("members") or []:
        if not isinstance(m, dict) or not m.get("name"):
            continue
        p = by_name.get(m["name"])
        out.append({"nom": m["name"], "classe": m.get("classFile") or "", "classe_nom": m.get("class") or CLASS_FR.get(m.get("classFile"), ""),
                    "niveau": m.get("level") or 0, "rang": m.get("rank") or "", "rang_n": m.get("rankIndex") or 0,
                    "en_ligne": bool(m.get("online")), "absent_h": m.get("away"),
                    "addon": p is not None, "version": (p or {}).get("version") or "",
                    "arrivee": B.iso(joined[m["name"]]) if joined.get(m["name"]) else None,
                    "parrain": (db.get("parrains") or {}).get(m["name"])})
    out.sort(key=lambda m: (m["rang_n"], -m["niveau"], m["nom"]))
    data["membres_liste"] = out
    data["membres_liste_date"] = B.iso(roster.get("t")) if roster.get("t") else None
    month = when - 30 * 86400
    data["arrivees"] = sorted(({"nom": n, "date": B.iso(t)} for n, t in joined.items() if (t or 0) >= month), key=lambda x: x["date"], reverse=True)
    data["departs"] = sorted(({"nom": n, "date": B.iso(t)} for n, t in left.items() if (t or 0) >= month), key=lambda x: x["date"], reverse=True)
    names = {m["nom"] for m in out}
    data["anciens_membres"] = sorted(p["nom"] for p in players if names and p["nom"] not in names)
    data["versions"] = {}
    for p in players:
        if p["nom"] in names or not names:
            v = p.get("version") or "?"
            data["versions"][v] = data["versions"].get(v, 0) + 1


KINDS = {"c": "Craft", "r": "Récolte", "p": "Recette à apprendre"}
# Le mot du jeu pour une recette à apprendre, selon le métier (même table que l'addon).
RECIPE_WORD = {"Forge": "Plans", "Couture": "Patron", "Travail du cuir": "Patron", "Enchantement": "Formule",
               "Ingénierie": "Schéma", "Secourisme": "Manuel"}
PROFESSIONS = ["Alchimie", "Forge", "Couture", "Enchantement", "Ingénierie", "Travail du cuir",
               "Herboristerie", "Minage", "Dépeçage", "Cuisine", "Secourisme", "Pêche"]
STATES = {"open": "ouverte", "taken": "en cours", "ready": "prête"}


def atelier(data, db, when):
    """Atelier : artisans par métier, demandes en cours, livraisons, artisan de la semaine, recharges."""
    a = db.get("atelier") or {}
    roster = {m.get("name"): m for m in ((db.get("roster") or {}).get("members") or []) if isinstance(m, dict)}
    profs = {}
    recharges = []
    entries = [e for e in (a.get("dir") or {}).values() if isinstance(e, dict)]
    # Le propriétaire de la sauvegarde : ses métiers sont dans « me » (au cas où sa fiche manque à l'annuaire).
    owner = next(iter((db.get("selfName") or {}).values()), None)
    if owner and a.get("me") and not any(e.get("name") == owner for e in entries):
        mine = {}
        for prof, p in (a.get("me") or {}).items():
            if isinstance(p, dict):
                r = (a.get("myRecipes") or {}).get(prof) or {}
                mine[prof] = {"s": p.get("s") or 0, "m": p.get("m") or 0, "n": len(B.as_list(r.get("list")))}
        cds = [{"n": c.get("name"), "r": c.get("ready")} for c in (a.get("myCd") or {}).values() if isinstance(c, dict)]
        cls = next((b.get("class") for b in (db.get("board") or {}).values()
                    if isinstance(b, dict) and owner in (b.get("name"), b.get("full")) and b.get("class")), "")
        entries.append({"name": owner, "class": cls, "t": when, "profs": mine, "cd": cds})
    for e in entries:
        if not isinstance(e, dict) or not e.get("name") or when - (e.get("t") or 0) > 60 * 86400:
            continue
        if roster and e["name"] not in roster:
            continue                       # ancien membre
        for prof, p in (e.get("profs") or {}).items():
            if isinstance(p, dict):
                profs.setdefault(prof, []).append({"nom": e["name"], "classe": e.get("class") or "", "niveau": p.get("s") or 0,
                                                   "max": p.get("m") or 0, "recettes": p.get("n") or 0})
        for c in B.as_list(e.get("cd")):
            if isinstance(c, dict) and c.get("n") and c.get("r"):
                recharges.append({"qui": e["name"], "nom": c["n"], "dispo": B.iso(c["r"])})
    for lst in profs.values():
        lst.sort(key=lambda x: (-x["niveau"], x["nom"]))
    demandes = []
    for r in (a.get("req") or {}).values():
        if not isinstance(r, dict) or r.get("state") in ("done", "cancel") or when - (r.get("t") or 0) > 14 * 86400:
            continue
        demandes.append({"id": r.get("id"), "type": KINDS.get(r.get("kind"), "Craft"), "de": r.get("from") or "?", "pour": r.get("to") or "",
                         "metier": r.get("prof") or "", "objet": r.get("name") or "?", "quantite": r.get("qty") or 1,
                         "mot": RECIPE_WORD.get(r.get("prof") or "", "Recette") if r.get("kind") == "p" else "",
                         "etat": STATES.get(r.get("state"), "ouverte"), "par": r.get("by") or "",
                         "date": B.iso(r.get("t")), "note": r.get("note") or ""})
    demandes.sort(key=lambda d: d["date"], reverse=True)
    livraisons, weeks = [], {}
    for i, d in (a.get("done") or {}).items():
        if not isinstance(d, dict):
            continue
        t = d.get("t") or 0
        if d.get("by") and d.get("kind") != "p":
            wk = week_of(t)
            weeks.setdefault(wk, {})
            weeks[wk][d["by"]] = weeks[wk].get(d["by"], 0) + 1
        if when - t <= 30 * 86400:
            livraisons.append({"id": i, "par": d.get("by") or "", "pour": d.get("to") or "", "objet": d.get("name") or "?",
                               "quantite": d.get("qty") or 1, "type": KINDS.get(d.get("kind"), "Craft"), "date": B.iso(t)})
    livraisons.sort(key=lambda d: d["date"], reverse=True)
    semaines = []
    for wk in sorted(weeks, reverse=True)[:6]:
        best = sorted(weeks[wk].items(), key=lambda x: (-x[1], x[0]))[0]
        debut, _ = week_dates(wk)
        semaines.append({"debut": debut, "nom": best[0], "livraisons": best[1], "en_cours": wk == week_of(when)})
    # Métiers manquants (personne, ou un seul membre) : utile pour le recrutement.
    # Métiers secondaires (Cuisine, Secourisme, Pêche) : tout le monde peut les apprendre, on ne les recrute pas.
    # Et seulement si 5 membres au moins partagent leurs métiers (sinon « personne » ne veut rien dire).
    principaux = [p for p in PROFESSIONS if p not in SECONDARY]
    connus = {a["nom"] for lst in profs.values() for a in lst}
    manquants = {"aucun": [p for p in principaux if not profs.get(p)], "un_seul": [p for p in principaux if len(profs.get(p) or []) == 1]}
    if len(connus) < 5:
        manquants = {"aucun": [], "un_seul": []}
    data["atelier"] = {"artisans": dict(sorted(profs.items())), "demandes": demandes[:30], "livraisons": livraisons[:30],
                       "artisan_semaine": semaines, "recharges": sorted(recharges, key=lambda c: c["dispo"])[:12],
                       "manquants": manquants, "recettes": catalogue(db, entries, when)}


def catalogue(db, entries, when):
    """Catalogue des recettes connues dans la guilde (même règle que l'addon : listes à jour seulement)."""
    a = db.get("atelier") or {}
    names = a.get("names") or {}
    roster = {m.get("name") for m in ((db.get("roster") or {}).get("members") or []) if isinstance(m, dict)}
    idx = {}
    def add(tok, who, prof, s):
        if tok in names and isinstance(names[tok], str):
            idx.setdefault((tok, prof), []).append({"nom": who, "niveau": s or 0})
    owner = next(iter((db.get("selfName") or {}).values()), None)
    if owner:
        for prof, r in (a.get("myRecipes") or {}).items():
            if isinstance(r, dict):
                for tok in B.as_list(r.get("list")):
                    add(str(tok), owner, prof, ((a.get("me") or {}).get(prof) or {}).get("s"))
    dirs = {k: e for k, e in (a.get("dir") or {}).items() if isinstance(e, dict)}
    for k, by_prof in (a.get("recipes") or {}).items():
        e = dirs.get(k)
        if not e or e.get("name") == owner or when - (e.get("t") or 0) > 60 * 86400 or (roster and e.get("name") not in roster):
            continue
        for prof, r in (by_prof or {}).items():
            p = (e.get("profs") or {}).get(prof)
            if isinstance(r, dict) and isinstance(p, dict) and r.get("list") and p.get("h") == r.get("h"):
                for tok in B.as_list(r.get("list")):
                    add(str(tok), e["name"], prof, p.get("s"))
    out = [{"nom": names[tok], "metier": prof, "artisans": sorted(who, key=lambda x: -x["niveau"]), "rare": len(who) == 1}
           for (tok, prof), who in idx.items()]
    out.sort(key=lambda r: (r["metier"], r["nom"].lower()))
    return out


def discord_messages(data, db, when):
    """Messages écrits en jeu pour Discord (/lds msg ou bouton « + Discord ») des 3 derniers jours."""
    out = []
    for e in B.as_list(db.get("log")):
        if isinstance(e, dict) and e.get("kind") == "msg" and (e.get("t") or 0) >= when - 3 * 86400 and e.get("text"):
            out.append({"id": e.get("id") or f"msg-{e.get('from')}-{e.get('t')}", "joueur": B.display_name(e.get("from")),
                        "texte": str(e.get("text"))[:200], "date": B.iso(e.get("t"))})
    seen, uniq = set(), []
    for m in out:
        k = (m["joueur"], m["texte"])
        if k not in seen:
            seen.add(k)
            uniq.append(m)
    data["messages_discord"] = uniq[-20:]


def sorties_ics(data):
    """Agenda des sorties (fichier .ics) auquel chacun peut s'abonner depuis son téléphone."""
    def stamp(iso, plus_h=0):
        t = datetime.fromisoformat(iso).timestamp() + plus_h * 3600
        return datetime.fromtimestamp(t, ZoneInfo("UTC")).strftime("%Y%m%dT%H%M%SZ")
    def clean(v):
        return str(v or "").replace("\\", "\\\\").replace(",", "\\,").replace(";", "\\;").replace("\n", " ")
    lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Lien du Sang//Sorties//FR", "CALSCALE:GREGORIAN",
             "X-WR-CALNAME:Sorties Lien du Sang", "X-WR-TIMEZONE:Europe/Paris", "REFRESH-INTERVAL;VALUE=DURATION:PT12H"]
    now = datetime.now(ZoneInfo("UTC")).strftime("%Y%m%dT%H%M%SZ")
    for s in data.get("sorties") or []:
        try:
            start, end = stamp(s["date"]), stamp(s["date"], 2)
        except (KeyError, ValueError):
            continue
        uid = s.get("id") or (start + "-" + clean(s.get("titre"))[:30])
        lines += ["BEGIN:VEVENT", f"UID:lds-{uid}@panzakk.github.io", f"DTSTAMP:{now}", f"DTSTART:{start}", f"DTEND:{end}",
                  f"SUMMARY:LDS · {clean(s.get('titre'))}", f"LOCATION:{clean(s.get('lieu'))}",
                  f"DESCRIPTION:{'Campement' if s.get('type') == 'Camp' else 'Sortie ' + clean(s.get('type') or 'PvP')} proposée par {clean(s.get('organisateur'))}. Inscription en jeu : /lds\\, onglet Sorties.",
                  "END:VEVENT"]
    lines.append("END:VCALENDAR")
    return "\r\n".join(lines) + "\r\n"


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
    # Une seule horloge pour toute la page : la date de la sauvegarde du jeu (et non l'heure où le script tourne).
    when = mtime
    data = B.build_site_data(db, now=when)
    players = B.players_from(db, week_of(when))
    clean_exploits(data, db)
    honor_and_goal(data, db, when)
    player_pages(data, db, when, players)
    members_list(data, db, players, when)
    atelier(data, db, when)
    recrutement(data, db)
    discord_messages(data, db, when)
    data["guilde"] = "Lien du Sang"
    data["mis_a_jour"] = datetime.fromtimestamp(mtime, PARIS).isoformat(timespec="seconds")
    ics_path = os.path.join(os.path.dirname(out), "sorties.ics")
    ics = sorties_ics(data)
    old_ics = open(ics_path, encoding="utf-8", newline="").read() if os.path.exists(ics_path) else None
    strip_ics = lambda t: "\n".join(l for l in (t or "").splitlines() if not l.startswith("DTSTAMP"))
    if strip_ics(old_ics) != strip_ics(ics):
        with open(ics_path, "w", encoding="utf-8", newline="") as f:
            f.write(ics)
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
    print(f"{len(data['membres_liste'])} membres, {data['joueurs_classes']} avec l'addon, {data['actifs_semaine']} actifs cette semaine, "
          f"{len(data['sorties'])} sorties à venir. Sauvegarde du jeu du {datetime.fromtimestamp(mtime, PARIS):%d/%m/%Y %H:%M}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
