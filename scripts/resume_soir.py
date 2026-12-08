#!/usr/bin/env python3
"""
Résumé du soir sur Discord : qui a joué aujourd'hui, les victoires PvP, les niveaux gagnés,
les exploits du jour et où en est l'objectif (ou le défi) de la semaine.

Compare le classement du site (data/classement.json) avec sa version d'environ 24 h plus tôt.
Webhook dans la variable d'environnement WEBHOOK. Ne poste rien si personne n'a joué.

Utilisation : python3 scripts/resume_soir.py ancien.json nouveau.json [--apercu]
"""
import json
import os
import sys
import urllib.request
from datetime import datetime

SITE = "https://panzakk.github.io/LDS/"
NIGHT = 0x2B0A10
JOURS = ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"]
MOIS = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]


def load(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def totals(data, key):
    return {r.get("nom"): (r.get("valeur") or 0) for r in ((data.get("classements") or {}).get(key) or {}).get("total") or []}


def duree(sec):
    sec = int(sec)
    h, m = sec // 3600, (sec % 3600) // 60
    return f"{h} h {m:02d}" if h else f"{m} min"


def build(old, new):
    try:
        ref = datetime.fromisoformat(new["mis_a_jour"]).replace(tzinfo=None)
    except (KeyError, ValueError):
        return None
    if (datetime.now() - ref).total_seconds() > 30 * 3600:
        return None   # classement pas mis à jour depuis plus d'un jour : rien de fiable à dire
    diff = {}
    for key in ("sec", "hk", "lvl", "deaths"):
        a, b = totals(old, key), totals(new, key)
        diff[key] = {n: b[n] - a[n] for n in b if n in a and b[n] > a[n]}
    # Plus de 18 h en un jour : c'est le passage d'un joueur à la 1.5 (total recompté depuis la
    # création du personnage), pas du temps joué : on l'ignore.
    played = sorted(((n, s) for n, s in diff["sec"].items() if 600 <= s <= 18 * 3600), key=lambda x: -x[1])
    today = ref.date()
    exploits = []
    for e in new.get("exploits") or []:
        try:
            if datetime.fromisoformat(e["date"]).date() == today:
                exploits.append(e)
        except (KeyError, ValueError):
            pass
    if not played and not exploits:
        return None
    fields = []
    if played:
        fields.append({"name": f"Ont joué ({len(played)})", "inline": False,
                       "value": " · ".join(f"**{n}** {duree(s)}" for n, s in played[:12])})
    if diff["hk"]:
        tops = sorted(diff["hk"].items(), key=lambda x: -x[1])
        fields.append({"name": f"Victoires PvP : {sum(diff['hk'].values())}", "inline": False,
                       "value": " · ".join(f"{n} {v}" for n, v in tops[:8])})
    if diff["lvl"]:
        lv = totals(new, "lvl")
        fields.append({"name": "Niveaux gagnés", "inline": False,
                       "value": " · ".join(f"{n} +{v} (niv. {lv.get(n)})" for n, v in sorted(diff["lvl"].items(), key=lambda x: -x[1])[:8])})
    if exploits:
        fields.append({"name": "Exploits du jour", "inline": False,
                       "value": "\n".join(f"🩸 **{e.get('joueur')}** {e.get('texte')}" for e in exploits[:8])})
    g = new.get("objectif") or {}
    if g:
        def txt(v):
            if g.get("categorie") == "sec":
                return f"{int((v or 0) // 3600)} h"
            unit = {"pts": "pts", "lvl": "niveaux", "hk": "victoires"}.get(g.get("categorie"), "")
            return f"{int(v or 0):,}".replace(",", " ") + f" {unit}"
        etat = " ✅" if g.get("atteint") else ""
        fields.append({"name": ("Défi de la semaine · " if g.get("defi") else "Objectif de la guilde · ") + (g.get("libelle") or ""),
                       "value": f"{txt(g.get('progression'))} / {txt(g.get('cible'))}{etat}", "inline": False})
    return {
        "username": "LDS · Lien du Sang",
        "embeds": [{
            "title": f"🌙 RÉSUMÉ DU SOIR · {JOURS[today.weekday()]} {today.day} {MOIS[today.month - 1]}",
            "color": NIGHT, "fields": fields, "url": SITE,
            "footer": {"text": f"D'après le classement du site, mis à jour à {ref.hour} h {ref.minute:02d}"},
        }],
        "allowed_mentions": {"parse": []},
    }


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) != 2:
        sys.exit("Utilisation : resume_soir.py ancien.json nouveau.json [--apercu]")
    old, new = load(args[0]), load(args[1])
    if old is None or new is None:
        print("Pas de version de la veille : pas de résumé.")
        return 0
    payload = build(old, new)
    if not payload:
        print("Personne n'a joué (ou classement pas à jour) : pas de résumé ce soir.")
        return 0
    if "--apercu" in sys.argv:
        print(json.dumps(payload, ensure_ascii=False, indent=2))
        return 0
    url = os.environ.get("WEBHOOK", "").strip()
    if not url:
        print("Pas de webhook Discord configuré : rien n'est posté.")
        return 0
    req = urllib.request.Request(url, data=json.dumps(payload).encode("utf-8"), method="POST",
                                 headers={"Content-Type": "application/json", "User-Agent": "LDS-resume (github.com/PANZAKK/LDS)"})
    with urllib.request.urlopen(req, timeout=20) as r:
        print("Résumé du soir posté sur Discord, réponse", r.status)
    return 0


if __name__ == "__main__":
    sys.exit(main())
