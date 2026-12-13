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


def html_vers_texte(fragment):
    """HTML d'un dispositif ou d'un exposé -> texte avec paragraphes."""
    t = re.sub(r"(?i)<br\s*/?>", "\n", fragment or "")
    t = re.sub(r"(?i)</(p|li|div|h[1-6]|tr)>", "\n", t)
    t = re.sub(r"<[^>]+>", "", t)
    t = html.unescape(t).replace("\xa0", " ").replace("\u202f", " ")
    lignes = [re.sub(r"[ \t]+", " ", l).strip() for l in t.split("\n")]
    return "\n\n".join(l for l in lignes if l)


def texte_amendement(uid, d):
    corps = (d.get("corps") or {}).get("contenuAuteur") or {}
    sign = d.get("signataires") or {}
    cosig = (sign.get("cosignataires") or {}).get("acteurRef")
    nb = len(cosig) if isinstance(cosig, list) else (1 if cosig else 0)
    cycle = d.get("cycleDeVie") or {}
    division = ((d.get("pointeurFragmentTexte") or {}).get("division") or {})
    return {
        "uid": uid,
        "disp": html_vers_texte(corps.get("dispositif")),
        "exp": html_vers_texte(corps.get("exposeSommaire")),
        "sig": html_vers_texte(sign.get("libelle")),
        "nbCosig": nb,
        "div": division.get("titre") or "",
        "urlTexte": division.get("urlDivisionTexteVise") or "",
        "dateSort": cycle.get("dateSort") or "",
    }


# --------------------------------------------------------------------------- rapprochements

RANGS_LECTURE = [("1ère lecture", 1), ("1re lecture", 1), ("première lecture", 1), ("commission mixte", 2),
                 ("cmp", 2), ("nouvelle lecture", 3), ("lecture définitive", 4)]
GAGE = re.compile(r"(perte de recettes|charge pour (l['’]état|les organismes)|compensée à due concurrence)", re.I)


def rang_lecture(lecture):
    l = (lecture or "").lower()
    for cle, rang in RANGS_LECTURE:
        if cle in l:
            return rang
    return 9


def partie_examen(texte):
    m = re.search(r"Partie\s+([IVX]+)", texte or "")
    return m.group(1) if m else ""


def etape_examen(ex):
    """(rang de lecture, 0 commission / 1 séance) : sert à savoir quel examen précède l'autre."""
    return rang_lecture(ex["lecture"]), 1 if "séance" in ex["organe"].lower() else 0


def empreinte(texte):
    """Ensemble de suites de 4 mots, sans les paragraphes de gage ni les numéros d'alinéa
    (qui changent d'un texte à l'autre)."""
    t = (texte or "").replace("’", "'").replace("\u2011", "-")
    t = " ".join(p for p in t.split("\n\n") if not GAGE.search(p)).lower()
    t = re.sub(r"alinéas?\s+\d+(\s*(à|et)\s*\d+)?", "alinéa", t)
    mots = re.findall(r"[a-zà-ÿœæ0-9]+(?:[.,-][0-9a-z]+)*", t)
    if len(mots) < 4:
        return {" ".join(mots)} if mots else set()
    return {" ".join(mots[i:i + 4]) for i in range(len(mots) - 3)}


def jaccard(a, b):
    if not a or not b:
        return 0.0
    commun = len(a & b)
    return commun / (len(a) + len(b) - commun)


def article_de(art):
    return re.sub(r",.*", "", art or "").strip().lower()


def rapprocher_dossier(dossier, chemin_sortie):
    """Pour chaque amendement, retrouve s'il a déjà été déposé à une étape antérieure
    (commission avant séance, lecture précédente) par le même auteur ou son groupe."""
    examens = []
    for ex in dossier["examens"]:
        fichier = lire_json(RACINE / ex["fichier"], {})
        amdts = []
        for a in fichier.get("amendements", []):
            t = lire_json(DONNEES / "textes" / ex["uid"] / f"{a['uid']}.json", None)
            if not t or t.get("absent"):
                continue
            amdts.append({"uid": a["uid"], "aut": a["aut"], "grp": a["grp"] or a["aut"], "art": article_de(a["art"]),
                          "d": empreinte(t.get("disp")), "e": empreinte(t.get("exp"))})
        examens.append({"ex": ex, "etape": etape_examen(ex), "partie": partie_examen(ex.get("texte")), "amdts": amdts})

    precedents = {}
    for cible in examens:
        anterieurs = [e for e in examens if e["etape"] < cible["etape"]
                      and (not e["partie"] or not cible["partie"] or e["partie"] == cible["partie"])]
        if not anterieurs or not cible["amdts"]:
            continue
        par_groupe = {}
        for e in anterieurs:
            for c in e["amdts"]:
                par_groupe.setdefault(c["grp"], []).append(c)
        for a in cible["amdts"]:
            trouves = []
            for c in par_groupe.get(a["grp"], []):
                jd, je = jaccard(a["d"], c["d"]), jaccard(a["e"], c["e"])
                meme_auteur = a["aut"] == c["aut"]
                court = min(len(a["d"]), len(c["d"])) < 8   # « Supprimer cet article. »…
                if meme_auteur:
                    ok = (je >= 0.6 or (jd >= 0.9 and a["art"] == c["art"] and je >= 0.3)) if court \
                        else (jd >= 0.6 or (je >= 0.8 and jd >= 0.35))
                else:  # repris par un autre député du même groupe : on exige un texte quasi identique
                    ok = not court and jd >= 0.85 and je >= 0.6
                if ok:
                    trouves.append((round(je if court else max(jd, je), 2), c["uid"]))
            if trouves:
                trouves.sort(reverse=True)
                precedents[a["uid"]] = [[u, sc] for sc, u in trouves[:3]]

    contenu = {"dossier": dossier["uid"], "precedents": precedents}
    if lire_json(chemin_sortie, {}).get("precedents") != precedents:
        contenu["maj"] = maintenant()
        ecrire_json(chemin_sortie, contenu)
    journal(f"Rapprochements {dossier.get('nom', '')} : {len(precedents)} amendements déjà déposés à une étape antérieure")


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
        self.textes_nouveaux = 0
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

    def recuperer_textes(self, index, limite):
        """Télécharge la fiche open data des amendements dont le texte n'est pas encore stocké.
        Le navigateur ne peut pas lire ces fiches lui-même (le site de l'Assemblée l'interdit) :
        l'app web lit donc ces copies dans data/textes/."""
        if limite <= 0:
            return
        a_faire = []
        maintenant_ts = time.time()
        for dossier in index["dossiers"]:
            for ex in dossier["examens"]:
                fichier = lire_json(RACINE / ex["fichier"], {})
                dossier_textes = DONNEES / "textes" / ex["uid"]
                for a in fichier.get("amendements", []):
                    if not str(a["uid"]).startswith("AMA"):
                        continue
                    chemin = dossier_textes / f"{a['uid']}.json"
                    if chemin.exists():
                        existant = lire_json(chemin, {})
                        # fiche absente lors d'un essai précédent : on réessaie après 24 h
                        if not existant.get("absent") or maintenant_ts - existant.get("essai", 0) < 86400:
                            continue
                    a_faire.append((a.get("ddep", ""), a["uid"], chemin))
        if not a_faire:
            return
        a_faire.sort(reverse=True)  # dépôts les plus récents d'abord
        journal(f"Textes : {len(a_faire)} à récupérer, {min(limite, len(a_faire))} pendant ce passage")
        for _, uid, chemin in a_faire[:limite]:
            try:
                brut = json.loads(self.client.get(f"/dyn/opendata/{uid}.json", xhr=False))
            except urllib.error.HTTPError as e:
                if e.code == 404:
                    ecrire_json(chemin, {"uid": uid, "absent": True, "essai": maintenant_ts})
                    continue
                raise
            except ValueError:
                ecrire_json(chemin, {"uid": uid, "absent": True, "essai": maintenant_ts})
                continue
            ecrire_json(chemin, texte_amendement(uid, brut))
            self.textes_nouveaux += 1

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

        # textes complets (dispositif, exposé) : remplissage progressif, les plus récents d'abord
        try:
            self.recuperer_textes(index, int(self.config.get("textes_par_passage", 500)))
        except Exception as e:  # non bloquant : on réessaiera au passage suivant
            journal(f"Textes non récupérés : {type(e).__name__} : {e}")

        # rapprochements : amendement de séance déjà déposé en commission, ou d'une lecture à l'autre
        try:
            for dossier in index["dossiers"]:
                chemin = DONNEES / "liens" / f"{dossier['uid']}.json"
                if self.complet or self.textes_nouveaux or not chemin.exists():
                    rapprocher_dossier(dossier, chemin)
        except Exception as e:  # non bloquant
            journal(f"Rapprochements non calculés : {type(e).__name__} : {e}")

        # tous les textes de l'Assemblée qui reçoivent des amendements (menu « Textes en cours »)
        try:
            recenser_textes(self.client, self.config, self.horodatage)
        except Exception as e:  # non bloquant
            journal(f"Textes en cours non recensés : {type(e).__name__} : {e}")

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


# --------------------------------------------------------------------------- textes en cours

FENETRES = {"j1": 1, "j7": 7, "j30": 30}   # dépôts récents comptés sur ces fenêtres (jours)
PREFIXES_DOCUMENT = ("PRJL", "PION", "PNRE")


def numero_examen(examen):
    """'EXANR5L17PO838901BTC3479P0D1' -> '3479' (numéro du texte examiné)."""
    m = re.search(r"B(?:TC)?(\d+)P\d+D\d+$", examen)
    return str(int(m.group(1))) if m else ""


def fenetre(jours):
    """Intervalle de dates au format du site : '14/11/2026 au 13/12/2026' (heure de Paris)."""
    try:
        from zoneinfo import ZoneInfo
        auj = dt.datetime.now(ZoneInfo("Europe/Paris")).date()
    except Exception:  # pragma: no cover
        auj = dt.date.today()
    debut = auj - dt.timedelta(days=jours - 1)
    return f"{debut:%d/%m/%Y} au {auj:%d/%m/%Y}"


def recenser_textes(client, config, maj, forcer_liste=False):
    """Tous les textes de l'Assemblée ayant reçu des amendements dans les 30 derniers jours.

    Écrit data/textes_en_cours.json. Coût : 5 requêtes de compteurs, plus la liste des
    dossiers (une page) quand elle a plus de 6 h, et une fiche par texte jamais vu."""
    chemin = DONNEES / "textes_en_cours.json"
    ancien = lire_json(chemin, {"textes": []})
    connus = {t["uid"]: t for t in ancien.get("textes", [])}

    recents = {k: client.facets(date_depot=fenetre(j)).get("examen", {}) for k, j in FENETRES.items()}
    if not recents["j30"]:
        return
    tous = client.facets().get("examen", {})
    a_discuter = client.facets(etat="A discuter").get("examen", {})

    # numéro de texte -> dossier législatif (liste des dossiers du formulaire de recherche)
    liste = lire_json(DONNEES / "dossiers_disponibles.json", [])
    age = time.time() - (DONNEES / "dossiers_disponibles.json").stat().st_mtime if liste else 1e9
    def table(lst):
        t = {}
        for d in lst:
            m = re.search(r"\(Textes : ([^)]*)\)\s*$", d["libelle"])
            for n in (m.group(1).split(",") if m else []):
                t.setdefault(n.strip(), d)
        return t
    par_numero = table(liste)
    inconnus = any(numero_examen(e) not in par_numero for e in recents["j30"])
    if forcer_liste or age > 6 * 3600 or inconnus:
        try:
            liste = client.dossiers_disponibles()
            if liste:
                ecrire_json(DONNEES / "dossiers_disponibles.json", liste)
                par_numero = table(liste)
        except Exception as e:  # non bloquant
            journal(f"Liste des dossiers non actualisée : {e}")

    suivis = {d["uid"] for d in config.get("dossiers", [])}
    nb = lambda d, e: libelle_examen(d[e])["total"] if e in d else 0
    textes = {}
    for examen, lib in recents["j30"].items():
        d = par_numero.get(numero_examen(examen))
        if not d:
            continue
        info = libelle_examen(lib)
        m = re.search(r"\(Textes : ([^)]*)\)\s*$", d["libelle"])
        t = textes.setdefault(d["uid"], {
            "uid": d["uid"], "titre": d["libelle"][: m.start()].strip() if m else d["libelle"],
            "numeros": [n.strip() for n in m.group(1).split(",")] if m else [],
            "suivi": d["uid"] in suivis, "j1": 0, "j7": 0, "j30": 0, "a_discuter": 0, "total": 0, "examens": []})
        ex = {"uid": examen, "lecture": info["lecture"], "texte": info["texte"], "organe": info["organe"],
              "j1": nb(recents["j1"], examen), "j7": nb(recents["j7"], examen), "j30": info["total"],
              "a_discuter": nb(a_discuter, examen), "total": nb(tous, examen)}
        t["examens"].append(ex)
        for k in ("j1", "j7", "j30", "a_discuter", "total"):
            t[k] += ex[k]

    # textes suivis sans dépôt récent : toujours présents dans le menu
    par_uid = {d["uid"]: d for d in liste}
    for dos in config.get("dossiers", []):
        if dos["uid"] in textes:
            continue
        d = par_uid.get(dos["uid"], {"libelle": dos.get("nom", dos["uid"])})
        m = re.search(r"\(Textes : ([^)]*)\)\s*$", d["libelle"])
        textes[dos["uid"]] = {"uid": dos["uid"], "titre": d["libelle"][: m.start()].strip() if m else d["libelle"],
                              "numeros": [n.strip() for n in m.group(1).split(",")] if m else [], "suivi": True,
                              "j1": 0, "j7": 0, "j30": 0, "a_discuter": 0, "total": 0, "examens": []}

    # total et « à discuter » sur l'ensemble du texte, toutes lectures et étapes confondues
    for t in textes.values():
        t["total"] = t["a_discuter"] = 0
    for examen, lib in tous.items():
        d = par_numero.get(numero_examen(examen))
        if d and d["uid"] in textes:
            textes[d["uid"]]["total"] += libelle_examen(lib)["total"]
            textes[d["uid"]]["a_discuter"] += nb(a_discuter, examen)

    # nature et date de dépôt du texte initial : une fiche par texte, gardée d'un passage à l'autre
    for t in textes.values():
        c = connus.get(t["uid"], {})
        if c.get("nature") is not None:
            t["nature"], t["depot"] = c["nature"], c.get("depot", "")
            continue
        t["nature"], t["depot"] = "", ""
        if re.match(r"projet de loi", t["titre"], re.I):
            t["nature"] = "Projet de loi"
        for prefixe in PREFIXES_DOCUMENT:
            if not t["numeros"]:
                break
            try:
                doc = json.loads(client.get(f"/dyn/opendata/{prefixe}ANR5L{client.leg}B{int(t['numeros'][0]):04d}.json", xhr=False))
                t["nature"] = (((doc.get("classification") or {}).get("type") or {}).get("libelle")) or t["nature"]
                t["depot"] = (((doc.get("cycleDeVie") or {}).get("chrono") or {}).get("dateDepot") or "")[:10]
                break
            except Exception:
                continue

    ecrire_json(chemin, {"maj": maj, "fenetre_jours": 30,
                         "textes": sorted(textes.values(), key=lambda t: (-t["j1"], -t["j7"], -t["j30"]))})
    journal(f"Textes en cours : {len(textes)}")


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
