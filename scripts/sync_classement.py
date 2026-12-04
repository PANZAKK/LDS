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
