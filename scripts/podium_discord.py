#!/usr/bin/env python3
"""
Poste le podium de la semaine de la guilde Lien du Sang sur Discord.

Lit data/classement.json (mis à jour automatiquement depuis la sauvegarde de l'addon)
et l'envoie au salon Discord dont le webhook est dans la variable d'environnement
WEBHOOK (secret GitHub DISCORD_WEBHOOK_CLASSEMENT). Sans webhook, ne fait rien.

Utilisation : python3 scripts/podium_discord.py            (poste)
              python3 scripts/podium_discord.py --apercu   (affiche sans poster)
"""
import json
import os
import sys
import urllib.request
from datetime import datetime, date
from zoneinfo import ZoneInfo

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "data", "classement.json")
SITE = "https://panzakk.github.io/LDS/"
RED = 0xC8102E
BOARDS = [("pts", "Général"), ("lvl", "Leveling"), ("hk", "PvP"), ("sec", "Temps de jeu"), ("deaths", "Morts")]
MEDALS = ["🥇", "🥈", "🥉"]


def group(n):
    return f"{int(n):,}".replace(",", " ")


def fmt(key, v):
    v = float(v or 0)
    if key == "sec":
        return f"{v / 3600:.1f} h".replace(".", ",")
    unit = {"pts": "pts", "lvl": "niv.", "hk": "VH", "deaths": "morts"}[key]
    return f"{group(v)} {unit}"


def build(data):
    fields = []
    for key, label in BOARDS:
        rows = [r for r in (data.get("classements", {}).get(key, {}).get("semaine") or []) if r.get("valeur")][:3]
        txt = "\n".join(f"{MEDALS[i]} **{r.get('nom', '?')}** · {fmt(key, r['valeur'])}" for i, r in enumerate(rows)) or "Personne cette semaine"
        fields.append({"name": label, "value": txt, "inline": key != "pts"})
    sem = data.get("semaine") or {}
    d1 = datetime.strptime(sem["debut"], "%Y-%m-%d").strftime("%d/%m") if sem.get("debut") else ""
    d2 = datetime.strptime(sem["fin"], "%Y-%m-%d").strftime("%d/%m") if sem.get("fin") else ""
    return {
        "username": "LDS · Lien du Sang",
        "embeds": [{
            "title": "🩸 PODIUM DE LA SEMAINE",
            "description": f"Semaine du {d1} au {d2}. Les frères qui ont fait couler le plus de sang.",
            "color": RED,
            "fields": fields,
            "footer": {"text": "Classement complet sur le site · /lds classement en jeu"},
            "url": SITE,
        }],
        "allowed_mentions": {"parse": []},
    }


def main():
    with open(DATA, encoding="utf-8") as f:
        data = json.load(f)
    sem = data.get("semaine") or {}
    today = datetime.now(ZoneInfo("Europe/Paris")).date()
    try:
        current = date.fromisoformat(sem["debut"]) <= today <= date.fromisoformat(sem["fin"])
    except (KeyError, ValueError):
        current = False
    payload = build(data)
    if "--apercu" in sys.argv:
        print(json.dumps(payload, ensure_ascii=False, indent=2))
        print("Semaine en cours :", current)
        return 0
    url = os.environ.get("WEBHOOK", "").strip()
    if not url:
        print("Pas de webhook Discord configuré (secret DISCORD_WEBHOOK_CLASSEMENT) : rien n'est posté.")
        return 0
    if not current and "--forcer" not in sys.argv:
        print(f"Classement du site pas encore mis à jour pour cette semaine ({sem}) : rien n'est posté.")
        return 0
    req = urllib.request.Request(url, data=json.dumps(payload).encode("utf-8"), method="POST",
                                 headers={"Content-Type": "application/json", "User-Agent": "LDS-podium (github.com/PANZAKK/LDS)"})
    with urllib.request.urlopen(req, timeout=20) as r:
        print("Podium posté sur Discord, réponse", r.status)
    return 0


if __name__ == "__main__":
    sys.exit(main())
