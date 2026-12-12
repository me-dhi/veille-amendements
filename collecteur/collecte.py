#!/usr/bin/env python3
"""
Veille amendements — collecte automatique des amendements de l'Assemblée nationale.

Source : la recherche d'amendements du site de l'Assemblée (mise à jour au fil de l'eau).
  - /dyn/api/amendements/facets/<leg>?examen=...  -> compteurs par état et par sort (1 requête)
  - /dyn/<leg>/amendements?examen=...&order=...    -> tableau de 20 amendements par page

Modes :
  python collecte.py                 collecte incrémentale (toutes les 15 minutes)
  python collecte.py --complet       relecture complète de tous les examens (chaque nuit)

Aucune dépendance externe : uniquement la bibliothèque standard de Python 3.9+.
"""

import argparse
import datetime as dt
import html
import json
import math
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

BASE = "https://www.assemblee-nationale.fr"
RACINE = Path(__file__).resolve().parent.parent
DONNEES = RACINE / "data"
CONFIG = RACINE / "config.json"
UA = "VeilleAmendements/1.0 (outil personnel de veille parlementaire)"
DELAI = 0.3            # pause entre deux requêtes, par politesse envers le site
PAR_PAGE = 20          # le site renvoie 20 lignes par page
MAX_EVENEMENTS = 1500  # historique conservé dans data/changements.json

MOIS = {
    "janvier": 1, "février": 2, "fevrier": 2, "mars": 3, "avril": 4, "mai": 5, "juin": 6,
    "juillet": 7, "août": 8, "aout": 8, "septembre": 9, "octobre": 10, "novembre": 11,
    "décembre": 12, "decembre": 12,
}


class FormatInattendu(Exception):
    """Le site a changé de structure : la collecte ne sait plus lire les pages."""


def maintenant():
    return dt.datetime.now(dt.timezone.utc).replace(microsecond=0).isoformat()


def journal(*args):
    print(*args, flush=True)


# --------------------------------------------------------------------------- réseau

class Client:
    def __init__(self, legislature):
        self.leg = legislature
        self.requetes = 0

    def get(self, chemin, params=None, xhr=True):
        url = BASE + chemin
        if params:
            url += "?" + urllib.parse.urlencode(params)
        entetes = {"User-Agent": UA, "Accept-Language": "fr-FR,fr;q=0.9"}
        if xhr:
            entetes["X-Requested-With"] = "XMLHttpRequest"
        derniere = None
        for essai in range(4):
            try:
                time.sleep(DELAI)
                self.requetes += 1
                req = urllib.request.Request(url, headers=entetes)
                with urllib.request.urlopen(req, timeout=60) as r:
                    return r.read().decode("utf-8", errors="replace")
            except (urllib.error.URLError, TimeoutError, ConnectionError) as e:
                derniere = e
                code = getattr(e, "code", None)
                if code == 404:
                    raise
                time.sleep(3 * (essai + 1) ** 2)
        raise derniere

    def facets(self, **params):
        texte = self.get(f"/dyn/api/amendements/facets/{self.leg}", params, xhr=False)
        try:
            return json.loads(texte)["data"]
        except (ValueError, KeyError) as e:
            raise FormatInattendu(f"Compteurs illisibles ({e})")

    def lister(self, examen, page=1, order=None, **filtres):
        params = {"examen": examen, "page": page}
        if order:
            params["order"] = order
        params.update(filtres)
        h = self.get(f"/dyn/{self.leg}/amendements", params)
        m = re.search(r'data-amendement-count="(\d+)"', h)
        total = int(m.group(1)) if m else 0
        lignes = []
        for href, corps in re.findall(r'<tr data-href="([^"]+)"(.*?)</tr>', h, re.S):
            cellules = [nettoyer(c) for c in re.findall(r"<td[^>]*>(.*?)</td>", corps, re.S)]
            lignes.append((href, cellules))
        if total and not lignes and page == 1:
            raise FormatInattendu("La liste des amendements ne contient plus de lignes lisibles")
        return total, lignes

    def dossiers_disponibles(self):
        h = self.get(f"/dyn/{self.leg}/amendements", xhr=False)
        bloc = re.search(r'name="dossier_legislatif"(.*?)</select>', h, re.S)
        source = bloc.group(1) if bloc else h
        res = []
        for uid, libelle in re.findall(r'<option value="(DL[A-Z0-9]+)"[^>]*>([^<]+)', source):
            res.append({"uid": uid, "libelle": html.unescape(libelle).strip()})
        return res


# --------------------------------------------------------------------------- analyse

def nettoyer(fragment):
    texte = re.sub(r"<[^>]+>", " ", fragment)
    texte = html.unescape(texte).replace("\xa0", " ")
    return re.sub(r"\s+", " ", texte).strip()


def date_iso(texte):
    m = re.match(r"(\d{1,2})(?:er)? (\w+) (\d{4})", texte or "")
    if not m or m.group(2).lower() not in MOIS:
        return ""
    return f"{int(m.group(3)):04d}-{MOIS[m.group(2).lower()]:02d}-{int(m.group(1)):02d}"


def separer_auteur(texte):
    """'Gauche Démocrate et Républicaine M. Nicolas Sansu' -> (groupe, 'M. Nicolas Sansu')."""
    m = re.match(r"^(.*?)\s*\b(MM\.|Mmes|Mme|M\.)\s+(.+)$", texte)
    if not m:
        return "", texte  # 'Gouvernement', commission…
    return m.group(1).strip(" -,"), f"{m.group(2)} {m.group(3)}".strip()


def uid_amendement(examen, href):
    """L'identifiant open data suit celui de l'examen : EXA…P0D1 -> AMA…P0D1N000123."""
    m = re.search(r"(\d+)$", href.rstrip("/"))
    if not m or not examen.startswith("EXA"):
        return None
    return "AMA" + examen[3:] + "N%06d" % int(m.group(1))


def ligne_vers_amendement(examen, href, c):
    # colonnes : [cachée, numéro, emplacement, auteur, état, sort, date d'examen, date de dépôt]
    if len(c) != 8:
        raise FormatInattendu(f"Tableau inattendu ({len(c)} colonnes au lieu de 8)")
    groupe, auteur = separer_auteur(c[3])
    return {
        "uid": uid_amendement(examen, href) or href,
        "num": c[1],
        "art": c[2],
        "aut": auteur,
        "grp": groupe,
        "etat": c[4],
        "sort": c[5],
        "dex": date_iso(c[6]),
        "ddep": date_iso(c[7]),
        "url": BASE + href,
    }


def libelle_examen(libelle):
    """'Nouvelle Lecture - 3609  - Séance publique [1863]' -> infos lisibles."""
    total = 0
    m = re.search(r"\[(\d+)\]\s*$", libelle)
    if m:
        total = int(m.group(1))
        libelle = libelle[: m.start()].strip()
    morceaux = [p.strip() for p in re.split(r"\s+-\s+", libelle) if p.strip()]
    lecture = morceaux[0] if morceaux else ""
    texte = morceaux[1] if len(morceaux) > 2 else ""
    organe = morceaux[-1] if len(morceaux) > 1 else libelle
    return {"lecture": lecture, "texte": texte, "organe": organe, "total": total}


def compteurs(facets_examen, examen):
    lib = facets_examen.get("examen", {}).get(examen, "")
    info = libelle_examen(lib) if lib else {"total": 0}

    def parse(d):
        out = {}
        for k, v in (d or {}).items():
            m = re.search(r"\[(\d+)\]\s*$", v)
            if k != "_" and m:
                out[k] = int(m.group(1))
        return out

    return {"total": info.get("total", 0), "sort": parse(facets_examen.get("sort")),
            "etat": parse(facets_examen.get("etat"))}


def compter_connus(amdts):
    sort, etat = {}, {}
    for a in amdts.values():
        # Le site affiche « Irrecevable » à la fois comme état et comme sort, mais ne le compte
        # que comme état : on ignore le sort quand il répète l'état.
        if a["sort"] and a["sort"] != a["etat"]:
            sort[a["sort"]] = sort.get(a["sort"], 0) + 1
        if a["etat"]:
            etat[a["etat"]] = etat.get(a["etat"], 0) + 1
    return {"total": len(amdts), "sort": sort, "etat": etat}


# --------------------------------------------------------------------------- stockage

def lire_json(chemin, defaut):
    try:
        return json.loads(Path(chemin).read_text(encoding="utf-8"))
    except (FileNotFoundError, ValueError):
        return defaut


def ecrire_json(chemin, contenu):
    chemin = Path(chemin)
    chemin.parent.mkdir(parents=True, exist_ok=True)
    tmp = chemin.with_suffix(".tmp")
    tmp.write_text(json.dumps(contenu, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    tmp.replace(chemin)


def ecrire_examen(chemin, meta, amdts):
    """Un amendement par ligne : fichiers compacts et historique git lisible."""
    def cle(a):
        m = re.search(r"(\d+)", a["num"])
        return (int(m.group(1)) if m else 0, a["num"])

    lignes = [json.dumps(a, ensure_ascii=False, separators=(",", ":"))
              for a in sorted(amdts.values(), key=cle)]
    entete = json.dumps(meta, ensure_ascii=False, separators=(",", ":"))[:-1]
    corps = entete + ',"amendements":[\n' + ",\n".join(lignes) + "\n]}\n"
    chemin = Path(chemin)
    chemin.parent.mkdir(parents=True, exist_ok=True)
    tmp = chemin.with_suffix(".tmp")
    tmp.write_text(corps, encoding="utf-8")
    tmp.replace(chemin)


# --------------------------------------------------------------------------- collecte

class Collecte:
    def __init__(self, config, complet=False):
        self.config = config
        self.complet = complet
        self.client = Client(config.get("legislature", 17))
        self.evenements = []
        self.horodatage = maintenant()

    def evenement(self, type_, a, contexte, avant=""):
        apres = (a["sort"] or a["etat"]) if type_ != "nouveau" else ""
        self.evenements.append({
            "id": f"{self.horodatage}|{a['uid']}|{type_}",
            "ts": self.horodatage,
            "type": type_,
            "uid": a["uid"],
            "num": a["num"],
            "art": a["art"],
            "aut": a["aut"],
            "grp": a["grp"],
            "url": a["url"],
            "avant": avant,
            "apres": apres,
            **contexte,
        })

    def comparer(self, ancien, nouveau, contexte, silencieux):
        """Compare deux versions d'un amendement et note le changement éventuel."""
        if silencieux:
            return
        if ancien is None:
            self.evenement("nouveau", nouveau, contexte)
        elif nouveau["sort"] and nouveau["sort"] != ancien["sort"]:
            self.evenement("sort", nouveau, contexte, avant=ancien["sort"] or ancien["etat"])
        elif nouveau["etat"] != ancien["etat"] and not nouveau["sort"]:
            self.evenement("etat", nouveau, contexte, avant=ancien["etat"])

    def integrer(self, amdts, lignes, examen, contexte, silencieux, depart=None):
        """Ajoute/actualise les lignes lues. Renvoie (nb nouveaux, nb modifiés).
        `depart` : rang de la première ligne quand la liste est lue dans l'ordre de passage
        (l'ordre de la liasse), conservé dans le champ « ord »."""
        nouveaux = modifies = 0
        for rang, (href, cellules) in enumerate(lignes):
            a = ligne_vers_amendement(examen, href, cellules)
            ancien = amdts.get(a["uid"])
            if depart is not None:
                a["ord"] = depart + rang
            elif ancien is not None and "ord" in ancien:
                a["ord"] = ancien["ord"]
            if ancien is None:
                nouveaux += 1
            elif ancien == a:
                continue
            else:
                modifies += 1
            self.comparer(ancien, a, contexte, silencieux)
            amdts[a["uid"]] = a
        return nouveaux, modifies

    def balayer(self, amdts, examen, contexte, silencieux, order=None, cible=None,
                max_pages=10_000, numeroter=False, **filtres):
        """Parcourt les pages d'une liste ; s'arrête dès que `cible` changements ont été trouvés
        et qu'une page n'apporte plus rien."""
        trouves = 0
        page = 1
        while page <= max_pages:
            total, lignes = self.client.lister(examen, page=page, order=order, **filtres)
            if not lignes:
                break
            depart = (page - 1) * PAR_PAGE if numeroter else None
            n, m = self.integrer(amdts, lignes, examen, contexte, silencieux, depart)
            trouves += n + m
            if cible is not None and trouves >= cible:
                break
            if page >= math.ceil(total / PAR_PAGE):
                break
            page += 1
        return trouves

    def traiter_examen(self, dossier, examen, libelle, etat_examens):
        chemin = DONNEES / "examens" / f"{examen}.json"
        existant = lire_json(chemin, None)
        info = libelle_examen(libelle)
        contexte = {"dossier": dossier["uid"], "dossier_nom": dossier.get("nom", ""),
                    "examen": examen, "organe": info["organe"], "lecture": info["lecture"]}
        amdts = {a["uid"]: a for a in (existant or {}).get("amendements", [])}
        # Silencieux uniquement lors de la toute première lecture d'un dossier
        silencieux = not etat_examens.get("dossiers_initialises", {}).get(dossier["uid"], False)

        f = self.client.facets(examen=examen)
        cpt = compteurs(f, examen)
        stocke = (existant or {}).get("compteurs")

        if existant is None or self.complet:
            journal(f"  · {info['organe']} ({info['lecture']}) : lecture complète de {cpt['total']} amendements")
            self.balayer(amdts, examen, contexte, silencieux, order="ordre_passage,asc", numeroter=True)
        elif stocke == cpt and compter_connus(amdts)["total"] == cpt["total"]:
            journal(f"  · {info['organe']} ({info['lecture']}) : inchangé")
        else:
            journal(f"  · {info['organe']} ({info['lecture']}) : changements détectés")
            # 1. nouveaux dépôts, les plus récents d'abord
            delta = cpt["total"] - len(amdts)
            if delta > 0:
                self.balayer(amdts, examen, contexte, silencieux, order="date_depot,desc", cible=delta)
            # 2. sorts (adopté, rejeté…) : examens les plus récents d'abord
            connus = compter_connus(amdts)
            for valeur, n in cpt["sort"].items():
                d = n - connus["sort"].get(valeur, 0)
                if d > 0:
                    self.balayer(amdts, examen, contexte, silencieux, order="date_examen,desc",
                                 cible=d, max_pages=150, sort=valeur)
            # 3. états (irrecevable, retiré…)
            connus = compter_connus(amdts)
            for valeur, n in cpt["etat"].items():
                d = n - connus["etat"].get(valeur, 0)
                if d > 0:
                    self.balayer(amdts, examen, contexte, silencieux, order="date_depot,desc",
                                 cible=d, max_pages=60, etat=valeur)
            # 4. si tout ne colle pas et que l'examen est raisonnable, relecture complète
            connus = compter_connus(amdts)
            if (connus != cpt) and cpt["total"] <= 2500:
                journal("    écart persistant : relecture complète de l'examen")
                self.balayer(amdts, examen, contexte, silencieux, order="ordre_passage,asc", numeroter=True)

        meta = {"examen": examen, "dossier": dossier["uid"], "dossier_nom": dossier.get("nom", ""),
                "libelle": libelle, **info, "compteurs": cpt, "maj": self.horodatage}
        meta["total"] = cpt["total"]
        maj_fichier = (existant or {}).get("maj", self.horodatage)
        if existant is None or amdts != {a["uid"]: a for a in existant.get("amendements", [])} \
                or existant.get("compteurs") != cpt:
            ecrire_examen(chemin, meta, amdts)
            maj_fichier = self.horodatage
        return {"uid": examen, "lecture": info["lecture"], "texte": info["texte"],
                "organe": info["organe"], "total": cpt["total"],
                "fichier": f"data/examens/{examen}.json", "maj": maj_fichier}

    def executer(self):
        etat = lire_json(DONNEES / "etat_interne.json", {})
        index = {"maj": self.horodatage, "statut": "ok", "message": "",
                 "legislature": self.config.get("legislature", 17), "dossiers": [],
                 "derniere_collecte_complete": etat.get("derniere_collecte_complete", "")}

        for dossier in self.config.get("dossiers", []):
            journal(f"Dossier {dossier.get('nom', '')} ({dossier['uid']})")
            f = self.client.facets(dossier_legislatif=dossier["uid"])
            examens = f.get("examen", {})
            if not examens:
                journal("  (aucun amendement pour l'instant)")
            infos = []
            for examen, libelle in examens.items():
                infos.append(self.traiter_examen(dossier, examen, libelle, etat))
            index["dossiers"].append({"uid": dossier["uid"], "nom": dossier.get("nom", ""), "examens": infos})
            etat.setdefault("dossiers_initialises", {})[dossier["uid"]] = True

        if self.complet:
            try:
                ecrire_json(DONNEES / "dossiers_disponibles.json", self.client.dossiers_disponibles())
            except Exception as e:  # non bloquant
                journal(f"Liste des dossiers non actualisée : {e}")
            etat["derniere_collecte_complete"] = self.horodatage
            index["derniere_collecte_complete"] = self.horodatage

        # historique des changements (le plus récent en premier)
        hist = lire_json(DONNEES / "changements.json", {"evenements": []})
        hist["evenements"] = (list(reversed(self.evenements)) + hist.get("evenements", []))[:MAX_EVENEMENTS]
        hist["maj"] = self.horodatage
        ecrire_json(DONNEES / "changements.json", hist)

        etat["erreur_signalee"] = False
        ecrire_json(DONNEES / "etat_interne.json", etat)
        index["requetes"] = self.client.requetes
        index["nouveaux_evenements"] = len(self.evenements)
        ecrire_json(DONNEES / "index.json", index)
        journal(f"Terminé : {len(self.evenements)} changement(s), {self.client.requetes} requêtes")
        return self.evenements


# --------------------------------------------------------------------------- Telegram

ICONES = {"Adopté": "✅", "Rejeté": "❌", "Tombé": "⚪️", "Non soutenu": "⚪️", "Retiré": "↩️",
          "Irrecevable": "🚫", "Irrecevable 40": "🚫"}


def filtrer(evenements, regles):
    types = set(regles.get("types") or ["nouveau", "sort", "etat"])

    def correspond(valeur, liste):
        return not liste or any(x.lower() in (valeur or "").lower() for x in liste)

    res = []
    for e in evenements:
        if e["type"] not in types:
            continue
        if not correspond(e["grp"] + " " + e["aut"], regles.get("groupes_ou_auteurs")):
            continue
        if not correspond(e["organe"], regles.get("organes")):
            continue
        if not correspond(e["art"], regles.get("articles")):
            continue
        res.append(e)
    return res


def ligne_telegram(e):
    def esc(texte):
        return html.escape(texte or "", quote=False)

    titre = f"{esc(e['dossier_nom'])} · {esc(e['organe'])}"
    qui = esc(e["aut"] + (f" ({e['grp']})" if e["grp"] else ""))
    if e["type"] == "nouveau":
        tete = f"🆕 <b>n° {esc(e['num'])}</b> — {esc(e['art'])}"
    else:
        tete = f"{ICONES.get(e['apres'], '🔄')} <b>{esc(e['apres'])}</b> · n° {esc(e['num'])} — {esc(e['art'])}"
    return f"{tete}\n{qui}\n<i>{titre}</i> · <a href=\"{e['url']}\">voir</a>"


def envoyer_telegram(texte):
    jeton, chat = os.environ.get("TELEGRAM_TOKEN"), os.environ.get("TELEGRAM_CHAT_ID")
    if not jeton or not chat:
        journal("(Telegram non configuré : message non envoyé)")
        return False
    ok = True
    morceaux, courant = [], ""
    for bloc in texte.split("\n\n"):
        if len(courant) + len(bloc) > 3800:
            morceaux.append(courant)
            courant = ""
        courant += bloc + "\n\n"
    if courant.strip():
        morceaux.append(courant)
    for m in morceaux:
        donnees = urllib.parse.urlencode({"chat_id": chat, "text": m.strip(), "parse_mode": "HTML",
                                          "disable_web_page_preview": "true"}).encode()
        req = urllib.request.Request(f"https://api.telegram.org/bot{jeton}/sendMessage", data=donnees)
        try:
            urllib.request.urlopen(req, timeout=30).read()
        except urllib.error.HTTPError as e:
            journal(f"Erreur Telegram : {e.code} {e.read()[:200]!r}")
            ok = False
        except urllib.error.URLError as e:
            journal(f"Telegram injoignable : {e}")
            ok = False
        time.sleep(1)
    return ok


def confirmer_activation():
    """Premier message Telegram, envoyé une seule fois dès que le bot est configuré."""
    etat = lire_json(DONNEES / "etat_interne.json", {})
    if etat.get("confirmation_envoyee") or not os.environ.get("TELEGRAM_TOKEN"):
        return
    index = lire_json(DONNEES / "index.json", {})
    lignes = "\n".join(f"• {html.escape(d['nom'])} : {sum(e['total'] for e in d['examens'])} amendements"
                       for d in index.get("dossiers", []))
    if envoyer_telegram("✅ <b>Veille amendements</b> : suivi activé.\n" + lignes +
                        "\n\nVous recevrez ici les nouveaux amendements et les changements de sort."):
        etat["confirmation_envoyee"] = True
        ecrire_json(DONNEES / "etat_interne.json", etat)


def alerter(evenements, config):
    regles = config.get("alertes", {})
    retenus = filtrer(evenements, regles)
    if not retenus:
        return
    seuil = int(regles.get("resume_au_dela_de", 12))
    if len(retenus) <= seuil:
        envoyer_telegram("\n\n".join(ligne_telegram(e) for e in retenus))
        return
    # Résumé : comptes par dossier et par type, puis les premiers éléments
    comptes = {}
    for e in retenus:
        cle = (e["dossier_nom"], "Nouveaux" if e["type"] == "nouveau" else (e["apres"] or "Autres"))
        comptes[cle] = comptes.get(cle, 0) + 1
    lignes = [f"📋 <b>{len(retenus)} changements</b>"]
    for (dossier, quoi), n in sorted(comptes.items()):
        lignes.append(f"• {html.escape(dossier)} — {html.escape(quoi)} : {n}")
    texte = "\n".join(lignes) + "\n\n" + "\n\n".join(ligne_telegram(e) for e in retenus[:8])
    if len(retenus) > 8:
        texte += f"\n\n… et {len(retenus) - 8} autres dans l'app."
    envoyer_telegram(texte)


# --------------------------------------------------------------------------- programme

def main():
    p = argparse.ArgumentParser(description="Collecte des amendements de l'Assemblée nationale")
    p.add_argument("--complet", action="store_true", help="relire intégralement tous les examens")
    p.add_argument("--sans-alerte", action="store_true", help="ne rien envoyer sur Telegram")
    args = p.parse_args()
    config = lire_json(CONFIG, None)
    if not config:
        sys.exit("config.json introuvable ou illisible")

    try:
        evenements = Collecte(config, complet=args.complet).executer()
    except Exception as e:  # on enregistre l'erreur et on prévient une seule fois
        journal(f"ERREUR : {type(e).__name__} : {e}")
        index = lire_json(DONNEES / "index.json", {})
        index.update({"statut": "erreur", "message": f"{type(e).__name__} : {e}", "maj_erreur": maintenant()})
        ecrire_json(DONNEES / "index.json", index)
        etat = lire_json(DONNEES / "etat_interne.json", {})
        if not etat.get("erreur_signalee") and not args.sans_alerte:
            envoyer_telegram("⚠️ <b>Veille amendements</b> : la collecte a échoué.\n"
                             f"<code>{html.escape(type(e).__name__ + ' : ' + str(e))[:500]}</code>\n"
                             "Les alertes reprendront automatiquement dès que la source sera de nouveau lisible.")
            etat["erreur_signalee"] = True
            ecrire_json(DONNEES / "etat_interne.json", etat)
        sys.exit(1)

    if not args.sans_alerte:
        confirmer_activation()
        alerter(evenements, config)


if __name__ == "__main__":
    main()
