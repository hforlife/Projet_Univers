# Guide de Projet Univers

Projet Univers est un atelier pour construire un univers de fiction :
personnages, lieux, factions, événements, leurs liens, leur histoire et
le manuscrit qui les raconte. Tout reste sur ton appareil. Pas de
compte, pas de serveur.

## 1. Premiers pas

À l'accueil :

- **Découvrir l'univers d'exemple** ouvre une copie des *Terres de
  Kalaba* : une quarantaine de fiches liées, deux toiles, un calendrier
  inventé. C'est le plus rapide pour voir ce que fait l'appli. Tu peux
  modifier cette copie librement.
- **Créer un coffre** : un nom, une description, un modèle de départ.
- **Ouvrir un coffre** : un dossier existant, y compris un coffre
  Obsidian (l'appli y ajoute seulement un dossier `.univers/`).
- **Importer un coffre (.zip)** ou **Importer un coffre Obsidian** : une
  copie est faite, l'original n'est jamais modifié.

Un **coffre** est un simple dossier de fichiers Markdown (`.md`). Tu
peux l'ouvrir dans Obsidian, le synchroniser, le sauvegarder comme
n'importe quel dossier.

## 2. L'espace de travail

La barre de gauche (en bas sur téléphone) mène aux grandes sections.

### Fiches

- Trois vues : **Cartes**, **Tableau** (colonnes triables), **Par type**.
- La **barre de couleurs** montre la répartition par type ; un clic
  filtre sur un type, un second clic retire le filtre.
- **Santé de l'univers** (à droite sur grand écran) : fiches orphelines
  (sans lien), sans objectif, à compléter. Un clic les affiche.
- Bouton **+** : nouvelle fiche, d'un type au choix.

### Une fiche

- En-tête : type, titre, alias, statut.
- Les **champs** remplis s'affichent en cartes ; **+ Compléter** montre
  ceux qui restent.
- Onglet **Histoire** : texte libre en Markdown. Le bouton « Aperçu »
  bascule entre écriture et lecture.
- **Liens** : tape `[[` pour lier une autre fiche (ou une toile).
  Les liens entrants (« rétroliens ») et les relations apparaissent à
  droite, avec un petit graphe local.
- **Questions guides** : une question à la fois pour t'aider à creuser
  le personnage ou le lieu. Elles se masquent depuis la fiche.
- Menu de la fiche : renommer, déplacer, exporter en PDF, supprimer.

### Graphe

Toutes les fiches et leurs liens.

- **Filtres** (à gauche) : types montrés, relations (« allié de »,
  « ennemi de » en pointillés…), options d'affichage.
- **Dispositions** : forces, radial, hiérarchie, par faction (halos).
- Clic sur une fiche : son panneau à droite, avec **Chemin le plus court
  vers…** une autre fiche.
- **Curseur d'époque** : ne garder que ce qui existe à une date donnée.

### Toiles

Un tableau blanc infini, au format JSON Canvas (lisible par Obsidian).

- Double-clic sur le fond : carte de texte. Boutons « Ajouter une
  fiche » (panneau des fiches) et « Ajouter une image ».
- Relier deux cartes : tirer une flèche depuis les poignées rondes
  d'une carte sélectionnée.
- Clic droit (appui long sur téléphone) : copier, dupliquer, grouper,
  couleur, supprimer.
- **Dispositions automatiques** : arbre, radial, généalogie, alliances.
- **Exporter** : PNG, SVG ou PDF, la vue visible ou toute la toile.

### Chronologie

- La frise montre les fiches datées (événements, naissances, morts…) sur
  le calendrier de ton choix.
- Molette ou pincer : zoomer du jour au millénaire. Glisser le fond :
  se déplacer.
- **Couloirs** : par type, par faction ou par personnage.
- Glisser un événement change sa date, directement dans son fichier.
- Double-clic : créer un événement à cette date.
- Bascule **Frise / Liste**, et **Exporter** comme les toiles.

### Calendriers

Paramètres > Calendriers : crée le calendrier de ton monde (mois et
leur durée, jours de la semaine, ères, années bissextiles). Une ère peut
compter à rebours, comme « avant J.-C. ». Le champ date d'une fiche
choisit son calendrier, son ère et sa précision (jour, mois, année,
siècle, approximative).

### Manuscrit

Tes chapitres, dans l'ordre, avec le compte des mots. Ils peuvent citer
tes fiches par des liens `[[…]]`.

## 3. Rechercher et naviguer

- **Ctrl+K** (Cmd+K sur Mac) : la palette. Tape un nom pour ouvrir une
  fiche ou une toile, « créer X » pour en créer une, ou une action.
- **Recherche** : plein texte dans tout le coffre.
- **Tags** : `#tag` dans le texte ou dans le champ tags ; l'écran Tags
  les range en arbre (`#royaume/nord`).

## 4. Sauvegarder et partager

- **Sauvegardes** (icône horloge) : automatiques toutes les 10 minutes
  si le coffre a changé, les 10 dernières sont gardées. Restaurer est
  sans risque : l'état actuel est d'abord sauvegardé.
- **Exporter le coffre** en ZIP : pour l'envoyer ou le passer sur un
  autre appareil (sur Android, c'est le moyen d'échanger un coffre).
- **PDF d'une fiche**, **PNG/SVG/PDF** d'une toile ou de la frise.

## 5. Paramètres

- Langue, thème clair ou sombre, **taille du texte** (90 à 130 %).
- Calendriers du coffre.
- Coffre : informations et fermeture.

## 6. Raccourcis clavier

| Raccourci | Action |
|---|---|
| Ctrl+K | Palette de commandes |
| Ctrl+W | Fermer l'onglet de fiche |
| Échap | Quitter le mode concentration |
| `[[` | Lier une fiche ou une toile |
| Tab / Maj+Tab | Passer d'un élément à l'autre |
| Toiles : Suppr, Ctrl+Z / Ctrl+Y, Ctrl+C / V / D / A | Supprimer, annuler / rétablir, copier / coller / dupliquer / tout sélectionner |
| Toiles : Ctrl+0, Ctrl+= , Ctrl+- | Tout voir, zoomer, dézoomer |

## 7. Questions fréquentes

**Où sont mes fichiers ?** Dans le dossier du coffre (par défaut
`Documents/Projet Univers/` sur ordinateur). Sur Android, dans le
dossier de l'appli : passe par l'export ZIP.

**Puis-je modifier mes fiches dans Obsidian en même temps ?** Oui.
Les modifications faites ailleurs sont détectées et la fiche ouverte se
recharge.

**L'index est-il important ?** Non : `.univers/index.sqlite` se
reconstruit à partir des fichiers (palette : « Reconstruire l'index »).
Seuls les `.md` et les `.canvas` comptent.
