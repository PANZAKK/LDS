#!/usr/bin/env python3
"""Mise à jour quotidienne du site LDS, en une commande.

    python3 scripts/maj_quotidienne.py <copie de LienDuSang.lua> <date du fichier en ms>

Construit data/classement.json à partir de la sauvegarde du jeu, puis l'envoie sur main
seulement s'il a changé. Affiche une seule ligne de résultat.
"""
import os
import subprocess
import sys
from datetime import datetime
from zoneinfo import ZoneInfo

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def git(*args, check=True):
    return subprocess.run(["git", "-C", ROOT, "-c", "user.name=Claude", "-c", "user.email=noreply@anthropic.com", *args],
                          check=check, capture_output=True, text=True)


def main():
    if len(sys.argv) < 3:
        sys.exit("Usage : maj_quotidienne.py <LienDuSang.lua> <date en ms>")
    src, mtime_ms = sys.argv[1], sys.argv[2]
    git("pull", "-q", "--rebase", "origin", "main", check=False)
    sync = subprocess.run([sys.executable, os.path.join(ROOT, "scripts", "sync_classement.py"), src, "--mtime-ms", str(mtime_ms)],
                          capture_output=True, text=True)
    if sync.returncode != 0:
        print("Échec de la lecture de la sauvegarde : " + (sync.stderr or sync.stdout).strip().splitlines()[-1])
        return 1
    if not git("status", "--porcelain", "data/classement.json", "data/sorties.ics").stdout.strip():
        when = datetime.fromtimestamp(float(mtime_ms) / 1000, ZoneInfo("Europe/Paris")).strftime("%d/%m/%Y %H:%M")
        print(f"Rien de nouveau : la sauvegarde du jeu date du {when}.")
        return 0
    when = datetime.fromtimestamp(float(mtime_ms) / 1000, ZoneInfo("Europe/Paris")).strftime("%d/%m/%Y %H:%M")
    git("add", "data/classement.json", "data/sorties.ics")
    git("commit", "-q", "-m", f"Classement du site mis à jour (sauvegarde du jeu du {when})")
    for _ in range(3):
        if git("push", "-q", "origin", "HEAD:main", check=False).returncode == 0:
            print(f"Site mis à jour avec la sauvegarde du jeu du {when}. " + sync.stdout.strip().splitlines()[-1])
            return 0
        git("pull", "-q", "--rebase", "origin", "main", check=False)
    print("Échec de l'envoi sur GitHub.")
    return 1


if __name__ == "__main__":
    sys.exit(main())
