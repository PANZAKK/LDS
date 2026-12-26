#!/usr/bin/env python3
"""
LDS Bridge — fait le lien entre l'addon WoW « Lien du Sang » et Discord.

L'addon enregistre les alertes PvP, les sorties et le roster dans ses
SavedVariables (fichier LienDuSang.lua) à chaque /reload ou déconnexion.
Ce programme surveille ce fichier et :
  - poste sur Discord les messages du jeu, les exploits, le podium de la
    semaine (et, si activé, les alertes PvP et les sorties) ;
  - écrit classement.json (classements, membres, sorties) et l'envoie
    sur GitHub pour que le site GitHub Pages se mette à jour tout seul.

Aucune dépendance : Python 3.8+ suffit.
Utilisation : python lds_bridge.py            (surveille en continu)
              python lds_bridge.py --une-fois (une seule passe)
              python lds_bridge.py --test     (envoie un message de test)
"""
import base64
import glob
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime

HERE = os.path.dirname(os.path.abspath(__file__))
# Réglages (jeton GitHub, adresses des webhooks) rangés HORS du dossier du dépôt, pour ne jamais les publier par erreur :
# %APPDATA%\LDS-pont sous Windows, ~/.config/lds-pont ailleurs.
CONFIG_DIR = os.environ.get("LDS_PONT_DIR") or (os.path.join(os.environ["APPDATA"], "LDS-pont") if os.environ.get("APPDATA")
                                                else os.path.join(os.path.expanduser("~"), ".config", "lds-pont"))
CONFIG_PATH = os.path.join(CONFIG_DIR, "config.json")
STATE_PATH = os.path.join(CONFIG_DIR, "etat.json")
OLD_CONFIG_PATH = os.path.join(HERE, "config.json")
RED = 0xC8102E

DEFAULT_CONFIG = {
    "webhook_url": "COLLE_ICI_L_URL_DU_WEBHOOK_DISCORD",
    "webhooks_par_type": {"messages": "", "exploits": "", "classement": "", "alertes": "", "sorties": ""},
    "dossier_wow": r"D:\Jeux\Battle.net\World of Warcraft",
    "fichier_savedvariables": "",
    "sortie_json": "classement.json",
    "intervalle_secondes": 20,
    "poster_messages": True,
    # Exploits et podium sont déjà postés par GitHub à chaque mise à jour du site : désactivés ici pour éviter les doublons.
    "poster_exploits": False,
    "poster_podium_hebdo": False,
    "podium_jour": 6,
    "podium_heure": 21,
    "poster_alertes": False,
    "poster_sorties": False,
    "poster_inscriptions": False,
    "mention_alerte": "",
    "github": {"token": "", "depot": "PANZAKK/LDS", "branche": "main", "chemin": "data/classement.json"},
}

WEEK, MONDAY = 604800, 345600
BOARDS = [("pts", "Général", "pts"), ("lvl", "Leveling", "niv."), ("hk", "PvP", "VH"),
          ("sec", "Temps de jeu", "h"), ("deaths", "Morts", "morts")]
TITLES = [(0, "Recrue de sang"), (500, "Lame"), (1500, "Croc"), (4000, "Écorcheur"), (10000, "Champion du Sang")]


# ----------------------------------------------------------------------
# Lecture du format SavedVariables (sous-ensemble de Lua)
# ----------------------------------------------------------------------
class LuaParser:
    def __init__(self, text):
        self.s, self.i, self.n = text, 0, len(text)

    def ws(self):
        while self.i < self.n:
            c = self.s[self.i]
            if c in " \t\r\n,;":
                self.i += 1
            elif self.s.startswith("--", self.i):
                j = self.s.find("\n", self.i)
                self.i = self.n if j < 0 else j + 1
            else:
                break

    def value(self):
        self.ws()
        c = self.s[self.i]
        if c == "{":
            return self.table()
        if c in "\"'":
            return self.string()
        if self.s.startswith("true", self.i):
            self.i += 4
            return True
        if self.s.startswith("false", self.i):
            self.i += 5
            return False
        if self.s.startswith("nil", self.i):
            self.i += 3
            return None
        return self.number()

    def number(self):
        j = self.i
        while j < self.n and self.s[j] in "+-0123456789.eExXabcdefABCDEF":
            j += 1
        tok = self.s[self.i:j]
        self.i = j
        try:
            return int(tok, 0)
        except ValueError:
            return float(tok)

    def string(self):
        q = self.s[self.i]
        self.i += 1
        out = []
        esc = {"n": "\n", "t": "\t", "r": "\r", "\\": "\\", '"': '"', "'": "'", "\n": "\n"}
        while self.s[self.i] != q:
            c = self.s[self.i]
            if c == "\\":
                self.i += 1
                d = self.s[self.i]
                if d.isdigit():
                    j = self.i
                    while j < self.i + 3 and self.s[j].isdigit():
                        j += 1
                    out.append(chr(int(self.s[self.i:j])))
                    self.i = j
                    continue
                out.append(esc.get(d, d))
            else:
                out.append(c)
            self.i += 1
        self.i += 1
        raw = "".join(out)
        # WoW écrit en UTF-8 octet par octet : on reconstruit les accents.
        try:
            return raw.encode("latin-1").decode("utf-8")
        except (UnicodeEncodeError, UnicodeDecodeError):
            return raw

    def table(self):
        self.i += 1
        d, arr = {}, []
        while True:
            self.ws()
            if self.s[self.i] == "}":
                self.i += 1
                break
            if self.s[self.i] == "[":
                self.i += 1
                key = self.value()
                self.ws()
                self.i += 1  # ]
                self.ws()
                self.i += 1  # =
                d[key] = self.value()
            else:
                j = self.i
                while j < self.n and (self.s[j].isalnum() or self.s[j] == "_"):
                    j += 1
                k = self.i
                self.i = j
                self.ws()
                if j > k and self.i < self.n and self.s[self.i] == "=":
                    self.i += 1
                    d[self.s[k:j]] = self.value()
                else:
                    self.i = k
                    arr.append(self.value())
        if arr and not d:
            return arr
        # Clés 1, 2, 3… : une liste. Autres clés numériques (ex. numéros de semaine) : on les garde.
        if d and all(isinstance(k, int) for k in d) and not arr and sorted(d) == list(range(1, len(d) + 1)):
            return [d[k] for k in sorted(d)]
        for idx, v in enumerate(arr, 1):
            d[idx] = v
        return d


def parse_savedvariables(path):
    with open(path, "r", encoding="latin-1") as f:
        text = f.read()
    p = LuaParser(text)
    out = {}
    while True:
        p.ws()
        if p.i >= p.n:
            break
        j = p.i
        while j < p.n and (p.s[j].isalnum() or p.s[j] == "_"):
            j += 1
        name = p.s[p.i:j]
        p.i = j
        p.ws()
        p.i += 1  # =
        out[name] = p.value()
    return out


# ----------------------------------------------------------------------
# Discord
# ----------------------------------------------------------------------
def post_discord(url, payload, tries=3):
    data = json.dumps(payload).encode("utf-8")
    for _ in range(tries):
        req = urllib.request.Request(url, data=data, headers={"Content-Type": "application/json", "User-Agent": "LDS-Bridge/1.1"})
        try:
            with urllib.request.urlopen(req, timeout=15):
                return True
        except urllib.error.HTTPError as e:
            if e.code == 429:
                try:
                    wait = float(json.loads(e.read().decode()).get("retry_after", 2))
                except Exception:
                    wait = 2
                time.sleep(wait + 0.2)
                continue
            print(f"[Discord] Erreur HTTP {e.code} : {e.read()[:200]!r}")
            return False
        except urllib.error.URLError as e:
            print(f"[Discord] Connexion impossible : {e.reason}")
            time.sleep(3)
    return False


def display_name(name):
    """« Prénom-Nom » (forme interne du jeu) → « Prénom Nom », comme la guilde le voit."""
    name = name or "?"
    parts = name.split("-")
    if len(parts) == 2 and parts[1][:1].isupper() and " " not in name:
        return parts[0] + " " + parts[1]
    return short(name)


def short(name):
    return (name or "?").split("-")[0]


def fmt_when(ts):
    try:
        return datetime.fromtimestamp(int(ts)).strftime("%d/%m à %Hh%M")
    except Exception:
        return "?"


def embed_for(entry, cfg):
    kind = entry.get("kind")
    if kind == "alert":
        where = entry.get("zone", "?")
        if entry.get("sub"):
            where += f" · {entry['sub']}"
        if entry.get("x"):
            where += f" ({entry['x']}, {entry['y']})"
        desc = f"**{short(entry.get('from'))}** appelle la guilde à l'aide !\n📍 {where}"
        if entry.get("note"):
            desc += f"\n« {entry['note']} »"
        return cfg.get("mention_alerte", ""), {
            "title": "⚔️ UN FRÈRE TOMBE !", "description": desc, "color": RED,
            "footer": {"text": "Lien du Sang · Alerte PvP · /lds aide en jeu"},
        }
    if kind == "event":
        typ = "Campement" if entry.get("type") == "Camp" else entry.get("type", "PvP")
        return "", {
            "title": f"🩸 Nouvelle sortie {typ} : {entry.get('title', '')}",
            "description": f"📅 {fmt_when(entry.get('when'))}\n📍 {entry.get('place') or 'Lieu à préciser'}\n👑 Organisée par **{short(entry.get('author'))}**\n\nInscris-toi en jeu : `/lds` → onglet Sorties.",
            "color": RED, "footer": {"text": "Lien du Sang · Pour la Horde. Pour le Sang."},
        }
    if kind == "msg":
        return "", {"author": {"name": f"{short(entry.get('from'))} · en jeu"}, "description": entry.get("text", ""), "color": RED,
                    "footer": {"text": "Message envoyé depuis WoW · /lds msg"}}
    if kind == "exploit":
        icon = {"level": "⬆️", "title": "🩸", "duel": "⚔️"}.get(entry.get("ex"), "🏆")
        return "", {"description": f"{icon} **{short(entry.get('from'))}** {entry.get('text', '')}", "color": RED}
    if kind == "signup":
        return "", {"description": f"✅ **{short(entry.get('who'))}** vient à **{entry.get('event')}**", "color": RED}
    return "", None


# ----------------------------------------------------------------------
# Programme
# ----------------------------------------------------------------------
def load_json(path, default):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def save_json(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
    os.replace(tmp, path)


def find_savedvariables(cfg):
    if cfg.get("fichier_savedvariables") and os.path.isfile(cfg["fichier_savedvariables"]):
        return [cfg["fichier_savedvariables"]]
    base = cfg.get("dossier_wow", "")
    found = glob.glob(os.path.join(base, "*", "WTF", "Account", "*", "SavedVariables", "LienDuSang.lua"))
    found += glob.glob(os.path.join(base, "WTF", "Account", "*", "SavedVariables", "LienDuSang.lua"))
    return sorted(set(found), key=os.path.getmtime, reverse=True)


def week_id(t=None):
    return int(((t or time.time()) - MONDAY) // WEEK)


def title_for(points):
    t = TITLES[0][1]
    for p, name in TITLES:
        if points >= p:
            t = name
    return t


def as_list(x):
    if isinstance(x, dict):
        return list(x.values())
    return x or []


def players_from(db, wk=None):
    wk = week_id() if wk is None else wk
    # Une seule entrée par joueur (les anciennes versions pouvaient créer un doublon « Nom » / « Nom-Royaume »).
    latest = {}
    for full, s in (db.get("board") or {}).items():
        if not isinstance(s, dict):
            continue
        name = (s.get("name") or short(s.get("full") or full)).lower()
        if name not in latest or (s.get("t") or 0) > (latest[name][1].get("t") or 0):
            latest[name] = (full, s)
    out = []
    for full, s in latest.values():
        if not isinstance(s, dict):
            continue
        cur = s.get("week") == wk
        g = lambda k: (s.get(k) or 0)
        out.append({
            "nom": s.get("name") or short(full), "classe": s.get("class", ""), "niveau": g("level"),
            "titre": title_for(g("ptsT")),
            "semaine": {"pts": g("ptsW") if cur else 0, "lvl": g("lvlW") if cur else 0, "hk": g("hkW") if cur else 0,
                        "sec": g("secW") if cur else 0, "deaths": g("deathsW") if cur else 0},
            "total": {"pts": g("ptsT"), "lvl": g("level"), "hk": g("hkT"), "sec": g("secT"), "deaths": g("deathsT")},
            "version": s.get("v") or "", "vu": int(s.get("t") or 0),
        })
    return out


def rankings(players, top=None):
    res = {}
    for key, _, _ in BOARDS:
        res[key] = {}
        for period in ("semaine", "total"):
            lst = sorted(players, key=lambda p: (-p[period][key], p["nom"]))
            res[key][period] = [{"nom": p["nom"], "classe": p["classe"], "niveau": p["niveau"], "titre": p["titre"], "valeur": p[period][key]}
                                for p in lst[:top]]
    return res


def fmt_val(key, v):
    return f"{(v or 0) / 3600:.1f} h" if key == "sec" else str(v)


def iso(ts):
    """Date à l'heure locale du script, avec son décalage horaire (« 2026-12-10T21:00:00+01:00 »)."""
    return datetime.fromtimestamp(int(ts or 0)).astimezone().isoformat(timespec="seconds")


def build_site_data(db, now=None, top=None):
    roster = db.get("roster") or {}
    events = db.get("events") or {}
    if isinstance(events, list):
        events = {i: e for i, e in enumerate(events)}
    now = time.time() if now is None else now
    upcoming = sorted((e for e in events.values() if isinstance(e, dict) and float(e.get("time", 0) or 0) > now - 3 * 3600),
                      key=lambda e: float(e.get("time", 0) or 0))
    wk = week_id(now)
    players = players_from(db, wk)
    log = as_list(db.get("log"))
    exploits = [{"joueur": short(e.get("from")), "texte": e.get("text"), "date": iso(e.get("t", 0))}
                for e in log if isinstance(e, dict) and e.get("kind") == "exploit"][-12:][::-1]
    start = MONDAY + wk * WEEK
    return {
        "guilde": roster.get("guild") or "Lien du Sang",
        "mis_a_jour": iso(now),
        "semaine": {"debut": datetime.fromtimestamp(start).date().isoformat(),
                    "fin": datetime.fromtimestamp(start + WEEK - 86400).date().isoformat()},
        "membres": roster.get("total", 0), "en_ligne": roster.get("online", 0),
        "joueurs_classes": len(players),
        "actifs_semaine": sum(1 for p in players if p["semaine"]["pts"] > 0),
        "classements": rankings(players, top),
        "exploits": exploits,
        "sorties": [{"id": str(e.get("id") or ""), "titre": e.get("title"), "type": e.get("type"), "lieu": e.get("place"),
                     "date": iso(e.get("time", 0)), "organisateur": display_name(e.get("author")),
                     "inscrits": len(e.get("signups") or {}), "places": e.get("places"),
                     "roles": {r: sum(1 for v in (e.get("signups") or {}).values() if v == r) for r in ("tank", "heal", "dps")}}
                    for e in upcoming[:10]],
    }


def github_upload(cfg, state, content_bytes):
    gh = cfg.get("github") or {}
    token, repo = gh.get("token", ""), gh.get("depot", "")
    if not token or not repo or "TON-PSEUDO" in repo:
        return
    digest = hashlib.sha256(content_bytes).hexdigest()
    if state.get("gh_hash") == digest or time.time() - state.get("gh_last", 0) < 120:
        return
    path, branch = gh.get("chemin", "data/classement.json"), gh.get("branche", "main")
    api = f"https://api.github.com/repos/{repo}/contents/{path}"
    headers = {"Authorization": f"Bearer {token}", "Accept": "application/vnd.github+json", "User-Agent": "LDS-Bridge/1.1"}
    sha = None
    try:
        with urllib.request.urlopen(urllib.request.Request(f"{api}?ref={branch}", headers=headers), timeout=15) as r:
            sha = json.loads(r.read().decode()).get("sha")
    except urllib.error.HTTPError as e:
        if e.code != 404:
            print(f"[GitHub] Lecture impossible ({e.code}). Vérifie le token et le dépôt.")
            return
    except urllib.error.URLError as e:
        print(f"[GitHub] Connexion impossible : {e.reason}")
        return
    body = {"message": "Classement LDS mis à jour", "content": base64.b64encode(content_bytes).decode(), "branch": branch}
    if sha:
        body["sha"] = sha
    req = urllib.request.Request(api, data=json.dumps(body).encode(), headers={**headers, "Content-Type": "application/json"}, method="PUT")
    try:
        with urllib.request.urlopen(req, timeout=20):
            state["gh_hash"], state["gh_last"] = digest, time.time()
            print("[GitHub] classement.json envoyé, le site se met à jour d'ici une minute.")
    except urllib.error.HTTPError as e:
        print(f"[GitHub] Envoi refusé ({e.code}) : {e.read()[:200]!r}")
    except urllib.error.URLError as e:
        print(f"[GitHub] Connexion impossible : {e.reason}")


def webhook_for(cfg, kind):
    per = cfg.get("webhooks_par_type") or {}
    key = {"msg": "messages", "exploit": "exploits", "alert": "alertes", "event": "sorties", "signup": "sorties", "podium": "classement"}.get(kind, "")
    url = per.get(key) or cfg.get("webhook_url", "")
    return url if url.startswith("https://") and "discord" in url else ""


def maybe_post_podium(cfg, state, db):
    if not cfg.get("poster_podium_hebdo"):
        return
    now = datetime.now()
    wk = week_id()
    if now.weekday() != int(cfg.get("podium_jour", 6)) or now.hour < int(cfg.get("podium_heure", 21)) or state.get("podium_semaine") == wk:
        return
    url = webhook_for(cfg, "podium")
    if not url:
        return
    ranks = rankings(players_from(db), top=3)
    medals = ["🥇", "🥈", "🥉"]
    fields = []
    for key, label, unit in BOARDS:
        rows = [r for r in ranks[key]["semaine"] if r["valeur"]]
        txt = "\n".join(f"{medals[i]} **{r['nom']}** · {fmt_val(key, r['valeur'])}{'' if key == 'sec' else ' ' + unit}" for i, r in enumerate(rows)) or "Personne cette semaine"
        fields.append({"name": label, "value": txt, "inline": key != "pts"})
    payload = {"username": "LDS · Lien du Sang", "embeds": [{
        "title": "🩸 PODIUM DE LA SEMAINE", "description": "Les frères qui ont fait couler le plus de sang cette semaine.",
        "color": RED, "fields": fields, "footer": {"text": "Classement complet sur le site · /lds classement en jeu"}}]}
    if post_discord(url, payload):
        state["podium_semaine"] = wk
        print("[Discord] Podium de la semaine posté.")


def write_site_data(db, cfg):
    data = build_site_data(db)
    out = cfg.get("sortie_json") or "classement.json"
    if not os.path.isabs(out):
        out = os.path.join(HERE, out)
    save_json(out, data)
    payload = dict(data)
    payload.pop("mis_a_jour", None)   # évite un envoi GitHub si rien n'a changé
    return json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True).encode("utf-8"), data


def run_once(cfg, state, first_run):
    files = find_savedvariables(cfg)
    if not files:
        print("[LDS] Fichier LienDuSang.lua introuvable. Vérifie « dossier_wow » dans config.json,"
              " et fais /reload en jeu une fois l'addon installé.")
        return
    path = files[0]
    mtime = os.path.getmtime(path)
    if state.get("mtime") == mtime and state.get("fichier") == path:
        if state.get("_db") is not None:
            maybe_post_podium(cfg, state, state["_db"])
        return
    try:
        db = parse_savedvariables(path).get("LDS_DB") or {}
    except Exception as e:
        print(f"[LDS] Lecture impossible ({e}). Nouvel essai au prochain passage.")
        return
    state["mtime"], state["fichier"] = mtime, path
    state["_db"] = db

    posted = set(state.get("postes", []))
    log = db.get("log") or []
    if isinstance(log, dict):
        log = [log[k] for k in sorted(log)]
    new = [e for e in log if isinstance(e, dict) and str(e.get("id")) not in posted]

    if first_run and not state.get("postes"):
        print(f"[LDS] Premier lancement : {len(new)} entrée(s) existante(s) ignorée(s) pour ne pas inonder Discord.")
        posted.update(str(e.get("id")) for e in new)
        new = []

    for entry in new:
        kind = entry.get("kind")
        allowed = {"alert": cfg.get("poster_alertes"), "event": cfg.get("poster_sorties"), "signup": cfg.get("poster_inscriptions"),
                   "msg": cfg.get("poster_messages"), "exploit": cfg.get("poster_exploits")}.get(kind)
        url = webhook_for(cfg, kind)
        if allowed and url:
            content, embed = embed_for(entry, cfg)
            if embed and post_discord(url, {"username": "LDS · Lien du Sang", "content": content, "embeds": [embed]}):
                print(f"[Discord] Posté : {kind} {entry.get('title') or entry.get('zone') or ''}")
            time.sleep(1)
        posted.add(str(entry.get("id")))

    state["postes"] = sorted(posted)[-1000:]
    content, data = write_site_data(db, cfg)
    github_upload(cfg, state, content)
    maybe_post_podium(cfg, state, db)
    print(f"[LDS] {datetime.now():%H:%M:%S} · {data['membres']} membres, {data['joueurs_classes']} classés · classement.json mis à jour")


def main():
    if not os.path.exists(CONFIG_PATH) and os.path.exists(OLD_CONFIG_PATH):
        # Ancien emplacement, dans le dossier du dépôt : on déplace les réglages hors du dépôt.
        save_json(CONFIG_PATH, load_json(OLD_CONFIG_PATH, DEFAULT_CONFIG))
        os.remove(OLD_CONFIG_PATH)
        print(f"[LDS] Réglages déplacés hors du dépôt, dans {CONFIG_DIR}.")
    if not os.path.exists(CONFIG_PATH):
        save_json(CONFIG_PATH, DEFAULT_CONFIG)
        print(f"[LDS] config.json créé dans {CONFIG_DIR}. Colle l'URL de ton webhook Discord dedans, puis relance.")
        return
    cfg = {**DEFAULT_CONFIG, **load_json(CONFIG_PATH, {})}

    if "--test" in sys.argv:
        ok = post_discord(cfg["webhook_url"], {"username": "LDS · Lien du Sang", "embeds": [{
            "title": "🩸 Le pont LDS est connecté", "description": "Les alertes PvP et les sorties de l'addon arriveront ici.", "color": RED}]})
        print("[Discord] Message de test envoyé." if ok else "[Discord] Échec : vérifie webhook_url.")
        return

    state = load_json(STATE_PATH, {})
    cfg["github"] = {**DEFAULT_CONFIG["github"], **(cfg.get("github") or {})}
    cfg["webhooks_par_type"] = {**DEFAULT_CONFIG["webhooks_par_type"], **(cfg.get("webhooks_par_type") or {})}
    first = True
    print("[LDS] Pont Lien du Sang démarré. Ctrl+C pour arrêter.")
    print("[LDS] Rappel : WoW n'écrit les données qu'au /reload ou à la déconnexion.")
    while True:
        run_once(cfg, state, first)
        save_json(STATE_PATH, {k: v for k, v in state.items() if not k.startswith("_")})
        first = False
        if "--une-fois" in sys.argv:
            break
        time.sleep(max(5, int(cfg.get("intervalle_secondes", 20))))


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("\n[LDS] Arrêt.")
