# Veille amendements

Suivi automatique des amendements déposés à l'Assemblée nationale (PLF, PLFSS…), avec :

- **une collecte toutes les 15 minutes** sur GitHub Actions, gratuite, qui tourne même quand le Mac est éteint ;
- **des alertes Telegram** pour les nouveaux amendements et les changements de sort ou d'état ;
- **une app Mac** façon Mail, avec une icône dans la barre de menus, une liste lu / non lu, des drapeaux, des notifications et le texte complet de chaque amendement.

Tout est gratuit tant que le dépôt GitHub est **public**. Les données collectées sont déjà publiques, et vos codes d'accès restent dans les secrets chiffrés de GitHub.

---

## Installation (environ 15 minutes)

### 1. Créer le dépôt GitHub

1. Sur github.com : **New repository** → nom `veille-amendements` → **Public** → **Create repository**.
2. Sur la page du dépôt vide, cliquez sur **uploading an existing file**.
3. Sur le Mac, ouvrez le dossier `veille-amendements` dans le Finder. Appuyez sur **⌘ ⇧ .** (Commande, Majuscule, point) pour afficher les fichiers cachés : le dossier **`.github`** doit apparaître, il est indispensable.
4. Sélectionnez **tout le contenu** du dossier (`.github`, `app`, `collecteur`, `data`, `config.json`, `README.md`…) et glissez-le dans la page GitHub, puis **Commit changes**.

### 2. Donner à GitHub les codes du bot Telegram

Dans le dépôt : **Settings → Secrets and variables → Actions → New repository secret**, deux fois :

| Nom | Valeur |
|---|---|
| `TELEGRAM_TOKEN` | le code d'accès donné par @BotFather (`7412345678:AAH…`) |
| `TELEGRAM_CHAT_ID` | votre identifiant de conversation (le nombre trouvé avec `getUpdates`) |

Puis **Settings → Actions → General → Workflow permissions** : cochez **Read and write permissions** et enregistrez.

### 3. Lancer la première collecte

**Actions → Collecte des amendements → Run workflow**.
La première lecture du PLF et du PLFSS (environ 23 000 amendements) prend **25 à 30 minutes**. Elle n'envoie pas d'alertes pour l'existant. Dès que la collecte trouve le bot configuré, Telegram vous envoie « ✅ suivi activé » : c'est la preuve que tout fonctionne. (Il se peut qu'une collecte automatique ait déjà démarré avant que vous ayez ajouté les secrets : ce n'est pas grave, le message arrivera au passage suivant.)

Ensuite, la collecte tourne seule toutes les 15 minutes, et une relecture complète a lieu chaque nuit.

### 4. Installer l'app Mac

Après l'envoi des fichiers, GitHub fabrique l'app tout seul, en 5 à 10 minutes environ (onglet **Actions → Fabrication de l'app Mac**).

1. Dans le dépôt, colonne de droite : **Releases** → dernière version → téléchargez **`VeilleAmendements.dmg`**.
2. Ouvrez le .dmg et glissez **Veille amendements** dans **Applications**.
3. **Premier lancement** : l'app n'est pas signée par Apple, ce qui demanderait un compte payant. macOS la bloque donc une première fois.
   - macOS 15 ou plus récent : ouvrez **Réglages Système → Confidentialité et sécurité**, descendez jusqu'au message sur « Veille amendements » et cliquez sur **Ouvrir quand même**.
   - macOS 14 : faites un clic droit sur l'app → **Ouvrir** → **Ouvrir**.
   - Ou, dans le Terminal : `xattr -dr com.apple.quarantine "/Applications/Veille amendements.app"`
4. Dans l'app, ouvrez **Réglages (⌘ ,)** → **Dépôt** et indiquez `votre-compte/veille-amendements`.

### 5. (Facultatif) Jeton GitHub pour piloter depuis l'app

Le jeton sert à lancer une collecte à la demande (**⌘ ⇧ R**) et à modifier les textes suivis ou les filtres d'alerte depuis les Réglages de l'app.

1. github.com → photo de profil → **Settings → Developer settings → Personal access tokens → Fine-grained tokens → Generate new token**.
2. **Repository access** : *Only select repositories* → `veille-amendements`.
3. **Permissions** : *Contents* → **Read and write**, *Actions* → **Read and write**.
4. Copiez le jeton (`github_pat_…`) dans l'app : **Réglages → Dépôt → Jeton**. Il est rangé dans le trousseau macOS.

---

## Dans l'app

- **Liste ou tableau** : le sélecteur en haut à gauche de la barre d'outils bascule entre la liste façon Mail et un **tableau**. Le tableau est trié par défaut par texte (dossier, organe, lecture), puis dans l'ordre de passage de la liasse. Un clic sur un en-tête trie par numéro, article, auteur, groupe, sort ou date de dépôt. ⌘ ou ⇧ + clic pour sélectionner plusieurs lignes. Avec une seule ligne sélectionnée, l'amendement s'ouvre dans un panneau à droite.
- **Export PDF**, avec la mise en page officielle de l'Assemblée : l'app télécharge le PDF de chaque amendement sur le site de l'Assemblée et les assemble en un seul fichier.
  - un amendement : bouton **Exporter en PDF** dans sa barre d'outils ;
  - une sélection : clic droit sur les lignes du tableau, ou menu **Exporter en PDF › Sélection** ;
  - une liasse entière : clic droit sur un examen dans la barre latérale (« Exporter la liasse en PDF… »), ou menu **Exporter en PDF › Toute la liste, en liasse**.

  Une liasse est classée dans l'ordre de passage, celui de la liasse officielle. Cet ordre est actualisé chaque nuit : un amendement déposé dans la journée se place en fin de liasse jusqu'à la relecture suivante.

- **Onglets** : **⌘ T** ouvre un nouvel onglet, comme dans Safari ou Mail. Chaque onglet a sa propre sélection : un texte dans l'un, les non-lus dans l'autre, Légifrance dans un troisième. Les onglets se déplacent, se détachent en fenêtres et se regroupent (menu Fenêtre › Fusionner toutes les fenêtres).

### Légifrance dans l'app

- **Accès rapide** : bouton **Légifrance** dans la barre d'outils, raccourci **⌘ L**, ou champ « Rechercher dans Légifrance » dans le panneau de la barre de menus. Chacun ouvre un onglet Légifrance.
- **Onglet Légifrance**, sur le modèle de Mail :
  - à gauche, la recherche, les favoris, les articles consultés et la liste des codes ;
  - au centre, les résultats, ou le plan du code choisi ;
  - à droite, l'article : texte en vigueur, état, dates, chemin dans le code, versions successives, favori, copie, lien vers legifrance.gouv.fr.
- **Articles cités dans les amendements** : les références au droit en vigueur (« l'article L. 162‑1‑7 du code de la sécurité sociale », « du même code », « loi n° 2024‑1234 ») sont repérées automatiquement dans le dispositif et l'exposé.
  - Dans le texte, elles deviennent des liens : un clic ouvre l'article dans un onglet Légifrance.
  - La rubrique **Droit cité** les liste toutes ; un clic affiche le texte de l'article dans une bulle.

**Activer l'API Légifrance (gratuit, 10 minutes)**

1. Créez un compte sur [piste.gouv.fr](https://piste.gouv.fr).
2. Menu **API › Consentement CGU API** : acceptez les CGU de l'API Légifrance.
3. Menu **Applications** : ouvrez votre application (ou créez-en une de production), cochez l'API **Légifrance** et enregistrez.
4. Copiez les identifiants OAuth de l'application (**Client ID** et **Client Secret**) dans l'app : **Réglages › Légifrance**, puis **Tester la connexion**.

Sans ces identifiants, les références restent cliquables : elles ouvrent la recherche correspondante sur legifrance.gouv.fr.

Limites du repérage : les rédactions elliptiques (« l'article précité », « au 3° du II du même article ») sont reconnues en partie seulement. Un lien pointe vers l'article entier, pas vers l'alinéa.

---

## Réglages : `config.json`

```json
{
  "legislature": 17,
  "dossiers": [
    {"uid": "DLR5L17N54629", "nom": "PLF 2027"},
    {"uid": "DLR5L17N54951", "nom": "PLFSS 2027"}
  ],
  "alertes": {
    "types": ["nouveau", "sort", "etat"],
    "groupes_ou_auteurs": [],
    "organes": [],
    "articles": [],
    "resume_au_dela_de": 12
  }
}
```

- **dossiers** : les textes suivis, identifiés par leur dossier législatif. Le plus simple est de les ajouter depuis l'app (Réglages → Textes et alertes → rechercher « finances pour 2028 »). Toutes les lectures sont suivies automatiquement : commissions, séance, nouvelle lecture…
- **alertes** : ce qui part sur Telegram. Une liste vide veut dire « tout ». Exemples : `"groupes_ou_auteurs": ["Gouvernement", "rapporteur"]`, `"organes": ["Finances", "Séance"]`, `"articles": ["Article 12"]`.
- **resume_au_dela_de** : au-delà de ce nombre de changements dans un même passage, Telegram reçoit un seul message de résumé au lieu d'un message par amendement.

Une modification de `config.json`, depuis l'app ou sur github.com, est prise en compte à la collecte suivante (15 minutes au plus). Pour aller plus vite : **⌘ ⇧ R** dans l'app.

---

## Comment ça marche

```
GitHub Actions (toutes les 15 min)            App Mac (toutes les 5 min)
 ├─ lit la recherche d'amendements             ├─ lit data/ dans le dépôt public
 │  du site de l'Assemblée                     ├─ notifications macOS
 ├─ détecte nouveautés et changements          └─ texte complet chargé à la demande
 ├─ publie data/ dans le dépôt                    sur le site de l'Assemblée
 └─ envoie les alertes Telegram
```

- **Source** : la recherche d'amendements du site de l'Assemblée, mise à jour au fil de l'eau. À chaque passage, la collecte lit pour chaque examen des compteurs (par sort et par état) : **une seule requête si rien n'a bougé**. Si un compteur change, elle va chercher précisément les amendements concernés.
- **Relecture complète chaque nuit**, vers 3 h, heure de Paris : elle rattrape tout ce qui aurait échappé aux passages rapides.
- **Fichiers publiés** :
  - `data/index.json` : état de la collecte et liste des examens ;
  - `data/examens/*.json` : un fichier par examen, un amendement par ligne ;
  - `data/changements.json` : les 1 500 derniers changements.

## Limites à connaître

- **15 minutes, en pratique** : GitHub ne garantit pas l'heure exacte des tâches planifiées. Un passage peut être retardé de quelques minutes, plus rarement d'un quart d'heure, aux heures chargées.
- **Pas une API officielle** : la collecte lit les pages publiques du site de l'Assemblée. Si leur structure change, la collecte s'arrête proprement et vous prévient **une fois** sur Telegram. Il faudra alors adapter `collecteur/collecte.py`.
- **Amendements non publiés** : un amendement n'apparaît qu'une fois publié par les services de l'Assemblée. Ceux qui sont encore en préparation dans eLoi ne sont visibles de personne.
- **60 jours** : GitHub suspend les tâches planifiées d'un dépôt public resté inactif 60 jours. Les publications de données comptent normalement comme de l'activité. Si la collecte s'arrête un jour, il suffit de la réactiver dans l'onglet **Actions**.

## Tester la collecte sur le Mac (facultatif)

```bash
cd veille-amendements
python3 collecteur/collecte.py --sans-alerte          # passage rapide
python3 collecteur/collecte.py --complet --sans-alerte # relecture complète
```

Aucune installation n'est nécessaire : le script n'utilise que Python 3, déjà présent sur macOS avec les outils de développement.
