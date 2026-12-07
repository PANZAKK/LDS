#!/usr/bin/env python3
"""
Annonce une nouvelle version de l'addon LDS sur Discord.

Lit les nouveautés de la version dans addon/CHANGELOG.md (partie « FR ») et les poste
avec le webhook donné dans la variable d'environnement WEBHOOK. Sans webhook, ne fait rien.

Utilisation : VERSION=1.5.0 python3 scripts/annonce_maj.py [--apercu]
"""
import json
import os
import re
import sys
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CHANGELOG = os.path.join(ROOT, "addon", "CHANGELOG.md")
SITE = "https://panzakk.github.io/LDS/"
RED = 0xC8102E


def nouveautes(version):
    text = open(CHANGELOG, encoding="utf-8").read()
    m = re.search(r"^## " + re.escape(version) + r"\s*$(.*?)(?=^## |\Z)", text, re.M | re.S)
    if not m:
        return []
    part = m.group(1)
    fr = part.split("**FR**", 1)[1] if "**FR**" in part else part
    return [l[2:].strip() for l in fr.splitlines() if l.startswith("- ")]


def build(version):
    items = nouveautes(version)
    desc = "\n".join("• " + i for i in items)
    if len(desc) > 3500:
        desc = desc[:3500].rsplit("\n", 1)[0] + "\n• …"
    return {
        "username": "LDS · Lien du Sang",
        "embeds": [{
            "title": f"🩸 Mise à jour de l'addon LDS : version {version}",
            "description": desc or "Nouvelle version disponible.",
            "color": RED,
            "url": SITE + "telecharger/",
            "fields": [{"name": "Mettre à jour",
                        "value": "• **Appli CurseForge** : automatique\n"
                                 f"• **Installateur** : [page de téléchargement]({SITE}telecharger/)\n"
                                 "• Puis `/reload` en jeu", "inline": False}],
            "footer": {"text": "Les nouveautés en détail : page Aide du site"},
        }],
        "allowed_mentions": {"parse": []},
    }


def main():
    version = os.environ.get("VERSION", "").strip()
    if not version:
        toc = open(os.path.join(ROOT, "addon", "LienDuSang", "LienDuSang.toc"), encoding="utf-8").read()
        version = re.search(r"^## Version:\s*(\S+)", toc, re.M).group(1)
    payload = build(version)
    if "--apercu" in sys.argv:
        print(json.dumps(payload, ensure_ascii=False, indent=2))
        return 0
    url = os.environ.get("WEBHOOK", "").strip()
    if not url:
        print("Pas de webhook Discord configuré : pas d'annonce.")
        return 0
    req = urllib.request.Request(url, data=json.dumps(payload).encode("utf-8"), method="POST",
                                 headers={"Content-Type": "application/json", "User-Agent": "LDS-annonce (github.com/PANZAKK/LDS)"})
    with urllib.request.urlopen(req, timeout=20) as r:
        print(f"Mise à jour {version} annoncée sur Discord, réponse", r.status)
    return 0


if __name__ == "__main__":
    sys.exit(main())
