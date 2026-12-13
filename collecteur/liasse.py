#!/usr/bin/env python3
"""
Assemble une liasse PDF à partir des PDF officiels de l'Assemblée nationale.

Lancé par le workflow « Liasse PDF » (bouton Exporter de l'app web) :
  python collecteur/liasse.py --examen EXANR5L17... --fichier liasse.pdf
  python collecteur/liasse.py --uids AMANR5L17...,AMANR5L17... --fichier selection.pdf

Le PDF de chaque amendement est celui du bouton « Version PDF » du site de l'Assemblée ;
l'ordre est celui de la liasse (ordre de passage), sinon l'ordre demandé.
"""

import argparse
import json
import re
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from pypdf import PdfReader, PdfWriter

RACINE = Path(__file__).resolve().parent.parent
UA = "VeilleAmendements/1.0 (outil personnel de veille parlementaire)"


def telecharger(uid):
    url = f"https://www.assemblee-nationale.fr/dyn/opendata/{uid}.pdf"
    for essai in range(3):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=60) as r:
                data = r.read()
            if data.startswith(b"%PDF"):
                return uid, data
            return uid, None
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return uid, None
        except (urllib.error.URLError, TimeoutError, ConnectionError):
            pass
        time.sleep(2 * (essai + 1))
    return uid, None


def ordre_examen(examen):
    chemin = RACINE / "data" / "examens" / f"{examen}.json"
    if not chemin.exists():
        sys.exit(f"Examen inconnu : {examen}")
    amdts = json.loads(chemin.read_text(encoding="utf-8"))["amendements"]

    def cle(a):
        m = re.search(r"(\d+)", a["num"])
        return (a.get("ord", 10**9), int(m.group(1)) if m else 0)

    return [a["uid"] for a in sorted(amdts, key=cle) if str(a["uid"]).startswith("AMA")]


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--examen", default="")
    p.add_argument("--uids", default="")
    p.add_argument("--fichier", required=True)
    args = p.parse_args()

    if args.examen:  # un ou plusieurs examens, séparés par des virgules, dans l'ordre donné
        uids = [u for ex in args.examen.split(",") if ex.strip() for u in ordre_examen(ex.strip())]
    else:
        uids = [u.strip() for u in args.uids.split(",") if u.strip().startswith("AMA")]
    if not uids:
        sys.exit("Aucun amendement à exporter")
    nom = re.sub(r"[^A-Za-z0-9._-]+", "-", args.fichier).strip("-") or "liasse.pdf"
    if not nom.lower().endswith(".pdf"):
        nom += ".pdf"

    print(f"{len(uids)} amendements à assembler dans {nom}", flush=True)
    with ThreadPoolExecutor(max_workers=6) as pool:
        resultats = dict(pool.map(telecharger, uids))

    sortie = PdfWriter()
    manquants = []
    for uid in uids:
        data = resultats.get(uid)
        if not data:
            manquants.append(uid)
            continue
        from io import BytesIO
        for page in PdfReader(BytesIO(data)).pages:
            sortie.add_page(page)

    if not sortie.pages:
        sys.exit("Aucun PDF n'a pu être récupéré sur le site de l'Assemblée")
    dossier = RACINE / "sortie"
    dossier.mkdir(exist_ok=True)
    with open(dossier / nom, "wb") as f:
        sortie.write(f)
    print(f"OK : {len(uids) - len(manquants)} amendements, {len(sortie.pages)} pages", flush=True)
    if manquants:
        print(f"Pas encore publiés en PDF : {len(manquants)} ({', '.join(manquants[:10])}…)", flush=True)


if __name__ == "__main__":
    main()
