#!/usr/bin/env python3
"""
Envoie l'addon LienDuSang sur CurseForge (utilisé par GitHub Actions).

Variables d'environnement :
  CF_API_KEY        jeton API CurseForge (secret du dépôt)
  CF_PROJECT_ID     identifiant du projet CurseForge (variable du dépôt)
  CF_GAME_VERSIONS  version(s) du jeu telles qu'affichées par CurseForge,
                    séparées par des virgules, ex. « 1.60.1 » (variable du dépôt)
  VERSION           version publiée, ex. 1.2.0
  ZIP               chemin du zip à envoyer
  CHANGELOG         chemin du changelog (Markdown)
  DISPLAY_NAME      nom affiché du fichier (par défaut « Lien du Sang »)
"""
import json
import os
import subprocess
import sys
import urllib.request

API = "https://wow.curseforge.com/api"


def fail(msg):
    print(f"::error::{msg}")
    sys.exit(1)


def main():
    key = os.environ.get("CF_API_KEY", "")
    project = os.environ.get("CF_PROJECT_ID", "")
    wanted = [v.strip() for v in os.environ.get("CF_GAME_VERSIONS", "").split(",") if v.strip()]
    version, zip_path = os.environ["VERSION"], os.environ["ZIP"]
    if not key:
        fail("Secret CF_API_KEY manquant : Settings > Secrets and variables > Actions > New repository secret.")
    if not project:
        fail("Variable CF_PROJECT_ID manquante : Settings > Secrets and variables > Actions > Variables.")

    req = urllib.request.Request(f"{API}/game/versions", headers={"X-Api-Token": key, "User-Agent": "LDS-release"})
    with urllib.request.urlopen(req, timeout=30) as r:
        versions = json.loads(r.read().decode())

    ids = [v["id"] for v in versions if v.get("name") in wanted]
    if not ids:
        recent = sorted(versions, key=lambda v: v["id"], reverse=True)[:40]
        print("Versions proposées par CurseForge (les plus récentes) :")
        for v in recent:
            print(f"  {v['name']}")
        fail(f"Aucune version de jeu ne correspond à CF_GAME_VERSIONS={wanted!r}. Copie un nom de la liste ci-dessus.")

    changelog = ""
    try:
        with open(os.environ.get("CHANGELOG", ""), encoding="utf-8") as f:
            changelog = f.read()
    except OSError:
        changelog = f"Version {version}"

    metadata = {
        "changelog": changelog,
        "changelogType": "markdown",
        "displayName": f"{os.environ.get('DISPLAY_NAME') or 'Lien du Sang'} {version}",
        "gameVersions": ids,
        "releaseType": "beta" if "-" in version else "release",
    }
    with open("cf-metadata.json", "w", encoding="utf-8") as f:
        json.dump(metadata, f, ensure_ascii=False)

    out = subprocess.run([
        "curl", "-sS", "-w", "\n%{http_code}", "-H", f"X-Api-Token: {key}",
        "-F", "metadata=<cf-metadata.json;type=application/json",
        "-F", f"file=@{zip_path}",
        f"{API}/projects/{project}/upload-file",
    ], capture_output=True, text=True)
    body, _, code = out.stdout.rpartition("\n")
    print(body)
    if code.strip() != "200":
        fail(f"CurseForge a refusé l'envoi (HTTP {code.strip()}).")
    print(f"{os.environ.get('DISPLAY_NAME') or 'Lien du Sang'} {version} envoyé sur CurseForge.")


if __name__ == "__main__":
    main()
