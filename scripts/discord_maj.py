#!/usr/bin/env python3
"""
Tout ce qui part sur Discord à chaque mise à jour du site (data/classement.json), en comparant
l'ancienne et la nouvelle version :

  - avec notification : messages écrits en jeu pour Discord, nouvelles sorties (mention du rôle
    choisi si ROLE_SORTIES est défini), objectif atteint, podium de la semaine qui vient de se terminer ;
  - sans notification (message silencieux) : exploits et résumé depuis la dernière mise à jour ;
  - le « tableau de la guilde » : un seul message, modifié en place à chaque mise à jour
    (son identifiant est gardé dans data/discord.json).

Variables d'environnement : WEBHOOK (obligatoire pour poster), ROLE_SORTIES (identifiant d'un rôle, facultatif).
Utilisation : python3 scripts/discord_maj.py ancien.json nouveau.json [--apercu] [--etat data/discord.json]
"""
import json
import os
import sys
import urllib.error
import urllib.request
from datetime import datetime, timedelta

SITE = "https://panzakk.github.io/LDS/"
RED, GOLD, GREY = 0xC8102E, 0xD4A017, 0x5A4A4C
SILENT = 1 << 12          # SUPPRESS_NOTIFICATIONS : le message arrive sans faire sonner les téléphones
MEDALS = ["🥇", "🥈", "🥉"]
BOARDS = [("pts", "Général"), ("lvl", "Leveling"), ("hk", "PvP"), ("sec", "Temps de jeu"), ("deaths", "Morts")]
JOURS = ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"]
MOIS = ["janv.", "févr.", "mars", "avril", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."]
USER = "LDS · Lien du Sang"


def load(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError, TypeError):
        return None


def group(n):
    return f"{int(n):,}".replace(",", " ")


def fmt(key, v):
    v = float(v or 0)
    if key == "sec":
        return f"{v / 3600:.1f} h".replace(".", ",")
    return f"{group(v)} " + {"pts": "pts", "lvl": "niv.", "hk": "VH", "deaths": "morts"}[key]


def ts(iso):
    try:
        return int(datetime.fromisoformat(iso).timestamp())
    except (TypeError, ValueError):
        return None


def day_fr(iso):
    d = datetime.fromisoformat(iso)
    return f"{JOURS[d.weekday()]} {d.day} {MOIS[d.month - 1]} à {d.hour} h {d.minute:02d}"


def ddmm(iso_date):
    try:
        return datetime.strptime(iso_date, "%Y-%m-%d").strftime("%d/%m")
    except (TypeError, ValueError):
        return "?"


# ----------------------------------------------------------------------
def new_messages(old, new):
    seen = {m.get("id") for m in old.get("messages_discord") or []} | {(m.get("joueur"), m.get("texte")) for m in old.get("messages_discord") or []}
    out = []
    for m in new.get("messages_discord") or []:
        if m.get("id") in seen or (m.get("joueur"), m.get("texte")) in seen:
            continue
        out.append({"author": {"name": f"{m.get('joueur', '?')} (en jeu)"}, "description": m.get("texte", ""), "color": GREY})
    return out[:5]


def new_exploits(old, new, ref):
    def same(a, b):
        ta, tb = ts(a.get("date")), ts(b.get("date"))
        return a.get("joueur") == b.get("joueur") and a.get("texte") == b.get("texte") and (ta is None or tb is None or abs(ta - tb) <= 120)
    olds = old.get("exploits") or []
    fresh = []
    for e in new.get("exploits") or []:
        t = ts(e.get("date"))
        if t is None or t < ref - 7 * 86400 or any(same(e, o) for o in olds) or any(same(e, f) for f in fresh):
            continue
        fresh.append(e)
    fresh.sort(key=lambda e: e.get("date") or "")
    if not fresh:
        return None
    lines = [f"🩸 **{e.get('joueur', '?')}** {e.get('texte', '')}" for e in fresh[:8]]
    if len(fresh) > 8:
        lines.append(f"… et {len(fresh) - 8} autres exploits.")
    return {"title": "EXPLOITS DE LA GUILDE", "description": "\n".join(lines), "color": RED, "url": SITE}


def inscrits(n, places=None):
    """« 1 inscrit », « 4 inscrits », « 3 inscrits sur 5 places »."""
    n = int(n or 0)
    txt = f"{n} inscrit" + ("s" if n > 1 else "")
    return txt + (f" sur {places} places" if places else "")


def new_sorties(old, new, ref):
    known = {s.get("id") for s in old.get("sorties") or [] if s.get("id")} | {(s.get("date"), s.get("titre")) for s in old.get("sorties") or []}
    out = []
    for s in sorted(new.get("sorties") or [], key=lambda s: s.get("date") or ""):
        t = ts(s.get("date"))
        if t is None or t < ref or (s.get("id") and s["id"] in known) or (s.get("date"), s.get("titre")) in known:
            continue
        typ = "Campement de guilde" if s.get("type") == "Camp" else (s.get("type") or "PvP")
        desc = (f"📅 **<t:{t}:F>** (<t:{t}:R>)\n📍 {s.get('lieu') or 'lieu à préciser'} · {typ}\n"
                f"Proposée par {s.get('organisateur') or '?'} · {inscrits(s.get('inscrits'), s.get('places'))} pour l'instant.\n"
                f"Pour t'inscrire : /lds en jeu, onglet Sorties. [Ajouter à ton agenda]({SITE}#sorties)")
        out.append({"title": f"NOUVELLE SORTIE : {s.get('titre') or '?'}", "description": desc, "color": RED, "url": SITE + "#sorties"})
    return out


def goal_reached(old, new):
    g, og = new.get("objectif") or {}, old.get("objectif") or {}
    if not g.get("atteint"):
        return None
    week = g.get("semaine") or (new.get("semaine") or {}).get("debut")
    oweek = og.get("semaine") or (old.get("semaine") or {}).get("debut")
    if og.get("atteint") and oweek == week and og.get("categorie") == g.get("categorie"):
        return None
    # L'objectif doit être celui de la semaine en cours du fichier : pas d'annonce en retard d'une semaine.
    if week != (new.get("semaine") or {}).get("debut"):
        return None
    k = g.get("categorie", "pts")
    top = ", ".join(f"{c['nom']} ({c['part']} %)" for c in (g.get("contributions") or [])[:3])
    desc = f"{fmt(k, g.get('cible'))} en **{g.get('libelle', '')}** pour la semaine du {ddmm(week)}. Bravo à tous !"
    if top:
        desc += f"\nPlus grosses parts : {top}."
    return {"title": "🎯 DÉFI DE LA SEMAINE RÉUSSI" if g.get("defi") else "🎯 OBJECTIF DE LA GUILDE ATTEINT",
            "description": desc, "color": GOLD, "url": SITE + "#classement"}


def podium_of_finished_week(old, new):
    """Podium de la semaine qui vient de se terminer, posté à la première mise à jour de la semaine suivante."""
    old_start = (old.get("semaine") or {}).get("debut")
    new_start = (new.get("semaine") or {}).get("debut")
    if not old_start or not new_start or new_start <= old_start:
        return None
    honor = new.get("honneur") or []
    week = next((w for w in honor if w.get("debut") == old_start), None)
    if not week:
        return None
    earlier = set()
    for w in honor:
        if w.get("debut", "") < old_start:
            for rows in (w.get("podiums") or {}).values():
                earlier |= {r.get("nom") for r in rows}
    firsts = set()
    fields = []
    for key, label in BOARDS:
        rows = [r for r in (week.get("podiums") or {}).get(key) or [] if r.get("valeur")][:3]
        if key != "deaths":
            firsts |= {r.get("nom") for r in rows if r.get("nom") not in earlier}
        fields.append({"name": label, "value": "\n".join(f"{MEDALS[i]} **{r.get('nom', '?')}** · {fmt(key, r['valeur'])}" for i, r in enumerate(rows))
                       or "Personne", "inline": key != "pts"})
    if week.get("progression"):
        fields.append({"name": "Meilleure progression", "inline": True,
                       "value": "\n".join(f"{MEDALS[i]} **{r['nom']}** · +{group(r['valeur'])} pts sur sa moyenne" for i, r in enumerate(week["progression"]))})
    if week.get("recrues"):
        fields.append({"name": "Recrues", "inline": True,
                       "value": "\n".join(f"{MEDALS[i]} **{r['nom']}** · {fmt('pts', r['valeur'])}" for i, r in enumerate(week["recrues"]))})
    art = next((a for a in (new.get("atelier") or {}).get("artisan_semaine") or [] if a.get("debut") == old_start), None)
    if art:
        fields.append({"name": "Artisan de la semaine", "inline": True,
                       "value": f"🔨 **{art['nom']}** · {art['livraisons']} livraison{'s' if art['livraisons'] > 1 else ''}"})
    desc = f"Semaine du {ddmm(week.get('debut'))} au {ddmm(week.get('fin'))}."
    if week.get("peu_de_joueurs"):
        desc += " Peu de joueurs suivis cette semaine-là."
    if firsts and earlier:
        desc += "\n✨ Premier podium pour " + ", ".join(f"**{n}**" for n in sorted(firsts)) + " !"
    return {"title": "🩸 PODIUM DE LA SEMAINE", "description": desc, "color": RED, "fields": fields,
            "footer": {"text": "Classement complet sur le site · /lds classement en jeu"}, "url": SITE + "#honneur"}


def summary(old, new):
    """Ce que chacun a fait depuis la mise à jour précédente (une fois par jour en général)."""
    if old.get("mis_a_jour") == new.get("mis_a_jour"):
        return None
    since = (old.get("semaine") or {}).get("debut") or ""
    def weeks(d, nom):
        return {w.get("debut"): w for w in ((d.get("joueurs") or {}).get(nom) or {}).get("semaines") or [] if (w.get("debut") or "") >= since}
    rows = []
    for nom in (new.get("joueurs") or {}):
        nw, ow = weeks(new, nom), weeks(old, nom)
        delta = {k: sum(max(0, (w.get(k) or 0) - ((ow.get(d) or {}).get(k) or 0)) for d, w in nw.items()) for k in ("pts", "lvl", "hk", "sec")}
        if delta["sec"] >= 600 or delta["hk"] or delta["lvl"]:
            rows.append((nom, delta))
    if not rows:
        return None
    rows.sort(key=lambda r: (-r[1]["pts"], -r[1]["sec"], r[0]))
    lines = []
    for nom, d in rows[:15]:
        bits = [fmt("sec", d["sec"])]
        if d["lvl"]:
            bits.append(f"+{d['lvl']} niv.")
        if d["hk"]:
            bits.append(fmt("hk", d["hk"]))
        bits.append(f"+{group(d['pts'])} pts")
        lines.append(f"**{nom}** · " + " · ".join(bits))
    if len(rows) > 15:
        lines.append(f"… et {len(rows) - 15} autres.")
    tot_h = sum(d["sec"] for _, d in rows)
    tot_hk = sum(d["hk"] for _, d in rows)
    try:
        depuis = day_fr(old["mis_a_jour"])
    except (KeyError, ValueError, TypeError):
        depuis = "la dernière mise à jour"
    return {"title": "📊 DEPUIS LA DERNIÈRE MISE À JOUR",
            "description": f"Depuis {depuis} : **{len(rows)} joueurs**, {fmt('sec', tot_h)} de jeu, {group(tot_hk)} victoires PvP.\n\n" + "\n".join(lines),
            "color": GREY, "url": SITE}


def atelier_news(old, new):
    """Atelier : nouvelles demandes et livraisons depuis la dernière mise à jour (message silencieux)."""
    oa, na = old.get("atelier") or {}, new.get("atelier") or {}
    known = {d.get("id") for d in oa.get("demandes") or []} | {d.get("id") for d in oa.get("livraisons") or []}
    lines = []
    for d in reversed(na.get("demandes") or []):
        if d.get("id") in known:
            continue
        if d.get("type") in ("Recette à apprendre", "Patron recherché"):
            mot = (d.get("mot") or "Patron").lower()
            art = {"plans": "les plans", "formule": "la formule", "recette": "la recette"}.get(mot, "le " + mot)
            what = f"{art} « {d.get('objet')} »"
        else:
            what = f"{d.get('quantite', 1)}× {d.get('objet')}"
        extra = [x for x in (d.get("metier"), f"pour {d['pour']}" if d.get("pour") else "") if x]
        lines.append(f"🔨 **{d.get('de', '?')}** cherche {what}" + (f" ({', '.join(extra)})" if extra else ""))
    old_done = {d.get("id") for d in oa.get("livraisons") or []}
    for d in reversed(na.get("livraisons") or []):
        if d.get("id") in old_done or not d.get("par"):
            continue
        lines.append(f"✅ **{d['par']}** a livré {d.get('quantite', 1)}× {d.get('objet')} à {d.get('pour', '?')}")
    if not lines:
        return None
    if len(lines) > 12:
        lines = lines[:12] + [f"… et {len(lines) - 12} autres."]
    return {"title": "MÉTIERS DE LA GUILDE", "description": "\n".join(lines) + "\n\nPour demander ou répondre : /lds metiers en jeu.",
            "color": GOLD, "url": SITE + "#atelier"}


def board(new):
    """Le tableau de la guilde : un seul message, modifié à chaque mise à jour."""
    week = (new.get("classements") or {}).get("pts", {}).get("semaine") or []
    top = [r for r in week if r.get("valeur")][:5]
    lines = [f"{MEDALS[i] if i < 3 else f'`{i + 1}.`'} **{r['nom']}** · {fmt('pts', r['valeur'])}" for i, r in enumerate(top)] or ["Personne n'a encore de points cette semaine."]
    g = new.get("objectif") or {}
    fields = [{"name": "Classement de la semaine (Général)", "value": "\n".join(lines), "inline": False}]
    if g:
        k, cible, prog = g.get("categorie", "pts"), g.get("cible") or 1, g.get("progression") or 0
        pct = min(100, round(100 * prog / cible))
        bar = "█" * (pct // 10) + "░" * (10 - pct // 10)
        fields.append({"name": ("Défi de la semaine · " if g.get("defi") else "Objectif de la guilde · ") + g.get("libelle", ""),
                       "value": f"`{bar}` {fmt(k, prog)} / {fmt(k, cible)} ({pct} %)" + (" ✅" if g.get("atteint") else ""), "inline": False})
    nxt = next((s for s in sorted(new.get("sorties") or [], key=lambda s: s.get("date") or "")), None)
    if nxt and ts(nxt.get("date")):
        t = ts(nxt["date"])
        fields.append({"name": "Prochaine sortie", "inline": False,
                       "value": f"**{nxt.get('titre', '?')}** · <t:{t}:F> (<t:{t}:R>) · {inscrits(nxt.get('inscrits'), nxt.get('places'))}"})
    at = new.get("atelier") or {}
    if at.get("demandes"):
        n = len(at["demandes"])
        fields.append({"name": "Métiers", "inline": False,
                       "value": f"{n} demande{'s' if n > 1 else ''} en cours · /lds metiers en jeu"})
    rec = new.get("recrutement") or {}
    manq = rec.get("metiers") or (at.get("manquants") or {}).get("aucun") or []
    lignes = []
    if rec.get("recherchees"):
        lignes.append("Classes : " + ", ".join(rec["recherchees"]) + ".")
    if manq:
        lignes.append("Métiers : personne en " + ", ".join(manq) + ".")
    if lignes:
        fields.append({"name": "On recrute", "inline": False, "value": "\n".join(lignes) + "\nAnnonce prête en jeu : /lds recrute"})
    t = ts(new.get("mis_a_jour"))
    return {"title": "🩸 TABLEAU DE LA GUILDE", "color": RED, "url": SITE, "fields": fields,
            "description": f"Mis à jour avec la sauvegarde du jeu du <t:{t}:f>." if t else "",
            "footer": {"text": f"{new.get('actifs_semaine', 0)} actifs cette semaine · {new.get('membres', 0)} membres · site : panzakk.github.io/LDS"}}


# ----------------------------------------------------------------------
def call(url, payload=None, method="POST"):
    data = json.dumps(payload).encode("utf-8") if payload is not None else None
    req = urllib.request.Request(url, data=data, method=method,
                                 headers={"Content-Type": "application/json", "User-Agent": "LDS (github.com/PANZAKK/LDS)"})
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            body = r.read()
            return r.status, (json.loads(body) if body else None)
    except urllib.error.HTTPError as e:
        return e.code, None


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    state_path = sys.argv[sys.argv.index("--etat") + 1] if "--etat" in sys.argv else None
    if state_path in args:
        args.remove(state_path)
    if len(args) != 2:
        sys.exit("Utilisation : discord_maj.py ancien.json nouveau.json [--apercu] [--etat data/discord.json]")
    old, new = load(args[0]) or {}, load(args[1])
    if new is None:
        sys.exit("Nouveau classement illisible.")
    ref = ts(new.get("mis_a_jour")) or int(datetime.now().timestamp())
    loud, quiet = [], []
    loud += new_messages(old, new)
    sorties = new_sorties(old, new, ref) if old else []
    loud += sorties
    for e in (goal_reached(old, new) if old else None, podium_of_finished_week(old, new) if old else None):
        if e:
            loud.append(e)
    for e in (new_exploits(old, new, ref) if old else None, atelier_news(old, new) if old else None, summary(old, new) if old else None):
        if e:
            quiet.append(e)
    role = os.environ.get("ROLE_SORTIES", "").strip()
    posts = []
    if loud:
        p = {"username": USER, "embeds": loud[:10], "allowed_mentions": {"parse": []}}
        if sorties and role.isdigit():
            p["content"] = f"<@&{role}> nouvelle sortie !"
            p["allowed_mentions"] = {"roles": [role]}
        posts.append(p)
    if quiet:
        posts.append({"username": USER, "embeds": quiet[:10], "flags": SILENT, "allowed_mentions": {"parse": []}})
    tableau = {"username": USER, "embeds": [board(new)], "allowed_mentions": {"parse": []}}
    if "--apercu" in sys.argv:
        print(json.dumps({"messages": posts, "tableau": tableau}, ensure_ascii=False, indent=2))
        return 0
    url = os.environ.get("WEBHOOK", "").strip()
    if not url:
        print("Pas de webhook Discord configuré : rien n'est posté.")
        return 0
    for p in posts:
        code, _ = call(url, p)
        print(f"Message posté ({len(p['embeds'])} encadré(s)) : réponse {code}")
    # Tableau vivant : on modifie le message existant, sinon on en crée un et on garde son identifiant.
    state = (load(state_path) if state_path else None) or {}
    mid = state.get("tableau")
    code = None
    if mid:
        code, _ = call(f"{url}/messages/{mid}", {"embeds": tableau["embeds"], "allowed_mentions": {"parse": []}}, "PATCH")
    if code != 200:
        tableau["flags"] = SILENT
        code, body = call(url + "?wait=true", tableau)
        if body and body.get("id") and state_path:
            state["tableau"] = body["id"]
            with open(state_path, "w", encoding="utf-8") as f:
                json.dump(state, f, indent=2)
                f.write("\n")
            print("Tableau de la guilde créé : épingle-le dans le salon.")
    else:
        print("Tableau de la guilde mis à jour.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
