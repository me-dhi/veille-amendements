# Veille amendements

Suivi automatique des amendements déposés à l'Assemblée nationale (PLF, PLFSS…), avec :

- **une collecte toutes les 15 minutes** sur GitHub Actions, gratuite, qui tourne même quand le Mac est éteint ;
- **des alertes Telegram** pour les nouveaux amendements et les changements de sort ou d'état ;
- **une app web** façon Mail, publiée gratuitement sur GitHub Pages, que Safari peut transformer en app du Dock :
  - liste ou tableau triable ;
  - onglets ;
  - texte complet des amendements ;
  - export PDF officiel, à l'unité ou en liasse ;
  - Légifrance intégré.

Tout est gratuit tant que le dépôt GitHub est **public**. Les données collectées sont déjà publiques. Les codes d'accès Telegram restent dans les secrets chiffrés de GitHub ; le jeton GitHub et les identifiants Légifrance restent dans ton navigateur.

---

## Installation

### 1. Bot Telegram

1. Dans Telegram, écris à @BotFather (vérifie la coche bleue) et envoie `/newbot`. Choisis un nom, puis un identifiant qui se termine par « bot ». Garde le code d'accès qu'il te donne.
2. Ouvre ton bot et appuie sur **Démarrer**, ou envoie-lui un message.
3. Ouvre `https://api.telegram.org/bot<TON_CODE>/getUpdates` et note le nombre qui suit `"chat":{"id":`.

### 2. Dépôt GitHub

1. Crée un dépôt **public** nommé `veille-amendements`.
2. Envoie-y le contenu du dossier, avec **Add file › Upload files**. Le dossier `.github` est caché dans le Finder (**⌘ ⇧ .** pour l'afficher) et ne passe souvent pas par le glisser-déposer. Le plus sûr est de créer chacun de ses fichiers sur GitHub : **Add file › Create new file**, avec le nom complet (par exemple `.github/workflows/collecte.yml`), puis colle le contenu.
3. Vérifie que le dépôt contient bien ces trois fichiers :
   - `.github/workflows/collecte.yml`
   - `.github/workflows/liasse.yml`
   - `.github/workflows/web.yml`

### 3. Secrets et droits

- **Settings › Secrets and variables › Actions › New repository secret** : ajoute `TELEGRAM_TOKEN` et `TELEGRAM_CHAT_ID`.
- **Settings › Actions › General › Workflow permissions** : choisis **Read and write permissions**.
- **Settings › Pages › Build and deployment › Source** : choisis **GitHub Actions**.

### 4. Première collecte et publication de l'app

1. **Actions › Collecte des amendements › Run workflow**. La première lecture prend 25 à 30 minutes. Le message « ✅ suivi activé » sur Telegram confirme que tout marche.
2. **Actions › Publication de l'app web › Run workflow**. Cette publication se relance aussi à chaque modification du dossier `web/`.
3. L'app est en ligne à l'adresse `https://<ton-compte>.github.io/veille-amendements/`.

Le texte complet des amendements est copié progressivement, 500 par passage, les plus récents d'abord. Pour le PLF et le PLFSS, comptez environ une demi-journée pour l'existant. Ensuite, chaque nouvel amendement est copié dans le quart d'heure.

### 5. En faire une app du Dock (Safari)

Ouvre l'adresse de l'app dans Safari, puis **Fichier › Ajouter au Dock…**. L'app s'ouvre alors dans sa propre fenêtre, avec son icône, comme une app installée, sans certificat ni installation.

### 6. Facultatif

- **Jeton GitHub** : il sert à assembler des liasses PDF, à lancer une collecte à la demande et à modifier les textes suivis depuis l'app.
  1. Sur github.com : **Settings › Developer settings › Fine-grained tokens › Generate new token**.
  2. Limite-le au dépôt `veille-amendements`, avec les permissions **Contents** et **Actions** en *Read and write*.
  3. Colle-le dans l'app : **Réglages › Dépôt GitHub**.
- **Légifrance** :
  1. Crée un compte sur [piste.gouv.fr](https://piste.gouv.fr).
  2. Accepte les CGU de l'API Légifrance (**API › Consentement CGU API**).
  3. Dans **Applications**, ouvre ton application, coche l'API Légifrance, puis copie le *Client ID* et le *Client Secret*.
  4. Colle-les dans l'app : **Réglages › Légifrance**, puis **Tester la connexion**.

---

## Dans l'app

- **Barre latérale** : une seule entrée par texte (PLF, PLFSS), dépliable par lecture, puis par partie pour le PLF, puis par étape : commission au fond, commissions pour avis (regroupées), séance, seconde délibération. Clic sur la flèche pour replier ; la dernière lecture est dépliée par défaut.
- **Amendements redéposés** : la collecte compare le texte de chaque amendement à ceux des étapes précédentes (même auteur, ou même groupe avec un texte quasi identique).
  - Dans le volet de lecture, la rubrique « Historique du dépôt » indique « Déjà déposé » (version antérieure) ou « Redéposé » (version ultérieure), avec le taux de ressemblance. Un clic ouvre l'autre amendement.
  - Le filtre « Déjà déposés avant » liste tous les amendements de séance qui reprennent un amendement de commission.
- **Textes en cours** : l'app s'ouvre sur ce tableau, qui liste tous les textes de l'Assemblée ayant reçu des amendements depuis 30 jours, suivis ou non.
  - Pour chaque texte : nature, numéros, étape la plus récente, amendements déposés aujourd'hui, sur 7 et 30 jours, à discuter, total.
  - Tri en cliquant sur les en-têtes ; filtres par nature, par activité et « Textes suivis ».
  - Clic sur un texte suivi : ses amendements. Clic sur un autre texte (ou sur l'étoile) : le suivre. L'app modifie `config.json` et lance une collecte, ce qui demande le jeton GitHub.
  - La liste est relevée à chaque collecte (5 requêtes de plus, quelques secondes).
- **Tableau des amendements** : chaque texte, lecture ou étape s'affiche en tableau.
  - Filtres : groupe, article, sort ou état, date de dépôt, non lus, suivis, déjà déposés avant. Chaque choix indique le nombre d'amendements concernés.
  - Tri : menu « Trier par » (ordre de la liasse, numéro, article, auteur, groupe, sort, date de dépôt ou d'examen) et bouton d'inversion, ou clic sur les en-têtes.
  - Pour sélectionner plusieurs lignes : **⌘-clic** pour en ajouter une, **⇧-clic** pour une plage.
- **Onglets** : bouton **+** à droite de la barre d'onglets, ou **⌥ T**. **⌥ L** ouvre un onglet Légifrance, **⌥ W** ferme l'onglet actif. Les onglets sont conservés d'une ouverture à l'autre.
- **Export PDF** (mise en page officielle de l'Assemblée) :
  - **un amendement** : bouton PDF du volet de lecture. C'est le PDF officiel, qui s'ouvre directement ;
  - **une sélection** : clic droit sur les lignes, ou bouton PDF de la barre d'outils, puis « Sélection » ;
  - **une liasse entière** : clic droit sur un texte, une lecture, une partie ou une étape dans la barre latérale.

  Pour une sélection ou une liasse, GitHub télécharge les PDF officiels et les assemble, en une à quelques minutes. L'app affiche ensuite le lien de téléchargement. Les PDF assemblés sont rangés dans la release « liasses » du dépôt.
- **Légifrance** :
  - bouton **Légifrance** de la barre d'outils, ou **⌥ L** ;
  - recherche dans les codes, les lois et décrets ou tout Légifrance ;
  - plan des codes, article en vigueur avec ses versions successives, favoris, articles consultés.
- **Droit cité** : les articles de code et les lois cités dans un amendement sont repérés automatiquement.
  - Dans le texte, ils deviennent des liens ; la rubrique « Droit cité » les liste tous.
  - Un clic affiche le texte en vigueur dans une bulle, ou ouvre l'article dans un onglet Légifrance.
- **Notifications** : à activer dans les Réglages. Elles s'affichent quand l'app est ouverte ; les alertes Telegram, elles, arrivent toujours.

## Réglages de la collecte : `config.json`

Les textes suivis et les filtres d'alerte Telegram se modifient depuis l'app (**Réglages**, avec le jeton GitHub) ou directement dans `config.json`. Une liste vide veut dire « tout recevoir ». Le réglage `textes_par_passage` fixe le nombre de textes complets copiés à chaque passage.

## Limites à connaître

- **Horaire** : GitHub ne garantit pas l'heure exacte des tâches planifiées. Un passage peut être retardé de quelques minutes.
- **Source** : la collecte lit les pages publiques du site de l'Assemblée, qui ne sont pas une API officielle. Si leur structure change, Telegram te prévient **une fois** et il faudra adapter `collecteur/collecte.py`.
- **Navigateur** : le site de l'Assemblée interdit à une page web de lire ses fiches directement. C'est pour ça que les textes sont recopiés par la collecte et que les liasses sont assemblées sur GitHub.
- **Repérage du droit cité** : les rédactions elliptiques (« l'article précité », un article cité sans nom de code) ne sont reconnues qu'en partie.
- **Redépôts** : le rapprochement ne porte que sur les amendements dont le texte a déjà été copié. Au premier lancement, la copie de toute l'archive prend plusieurs passages, puisqu'elle est limitée par `textes_par_passage`. Un amendement réécrit en profondeur, ou repris par un autre groupe, peut ne pas être reconnu.
- **60 jours** : GitHub suspend les tâches planifiées d'un dépôt public resté inactif 60 jours. Les publications de données comptent normalement comme de l'activité ; sinon, il suffit de réactiver la tâche dans l'onglet Actions.
