# Journal des versions

Toutes les versions notables de Projet Univers. Dates au format
AAAA-MM-JJ.

## [Non publié]

### Nouveautés

- **Mode Simple / Mode Avancé** (Paramètres › Interface). Le Mode Simple,
  par défaut, n'affiche que l'essentiel : l'aperçu à côté du texte de la
  fiche est masqué (il reste à un clic).

### Améliorations

- Graphe local d'une fiche : profondeur 1 ou 2 au choix, en-tête qui
  passe à la ligne au lieu d'être coupé.
- Une fiche sans lien montre « Relier à une autre fiche » dans son
  graphe local, au lieu d'un simple message.
- Cartes de fiche des toiles : la hauteur suit le contenu (titre, champs,
  image), sans vide en bas ni texte coupé.
- Consignes de saisie (tags, listes de fiches, choix possibles) affichées
  en indice gris dans le champ, plus sous le champ.
- Paramètres : la section du dossier ouvert s'appelle « Univers ».

## [2.0.0] — 2026-12-01

La version « atelier » : toiles, calendriers, chronologie et un nouveau
design.

### Nouveautés

- **Toiles (tableau blanc)** au format JSON Canvas, compatible Obsidian :
  cartes de texte, de fiche, d'image et de lien, groupes, flèches avec
  libellé, lasso, copier-coller entre toiles, annuler/rétablir,
  enregistrement automatique.
- **Cartes mentales et dispositions automatiques** : arbre, radial,
  généalogie, alliances ; une toile se construit depuis les relations.
- **Calendriers inventés** : mois, ères (dont ères à rebours), années
  bissextiles ; champ « date » dans les fiches, avec précision (jour,
  mois, année, siècle, approximative).
- **Chronologie** : frise zoomable du jour au millénaire, couloirs par
  type, par faction ou par personnage ; glisser un événement change sa
  date dans le fichier ; double-clic pour créer un événement.
- **Export PNG, SVG et PDF** des toiles et de la chronologie (vue
  visible ou tout le contenu).
- **Les toiles partout** : liens `[[Ma toile]]` depuis les fiches,
  recherche et palette Ctrl+K, option « toiles dans le graphe ».
- **Nouvelle liste des fiches** : cartes, tableau triable, vue par type ;
  barre de répartition cliquable ; panneau « Santé de l'univers »
  (fiches orphelines, sans objectif, à compléter).
- **Graphe repensé** : filtres par type et par relation, halos de
  faction, taille selon les liens, quatre dispositions (forces, radial,
  hiérarchie, par faction), chemin le plus court entre deux fiches,
  curseur d'époque.
- **Coffre d'exemple livré** : « Les Terres de Kalaba », univers original
  d'inspiration ouest-africaine (41 fiches, deux toiles, un calendrier
  des griots), à ouvrir depuis l'accueil.
- **Taille du texte réglable** (90 à 130 %) dans les Paramètres.

### Améliorations

- Design « atelier » : police Manrope, accent orange, coque à trois
  colonnes, fiche en cartes (seuls les champs remplis, « + Compléter »).
- Grands coffres : la liste des fiches ne construit que les cartes
  visibles (pic mémoire divisé par trois sur 2 000 fiches) ; lecture des
  fichiers dans un isolat (réouverture 4 fois plus rapide).
- Contrastes vérifiés (WCAG AA) dans les deux thèmes ; l'accent du thème
  clair est plus foncé.
- Installateurs : `.exe` (Windows), `.dmg` (macOS), `.deb` et AppImage
  (Linux), APK par architecture (Android, moins de 30 Mo).

### Corrections

- La fermeture d'un coffre ne reste plus bloquée quand un écran masqué
  écoutait encore l'index.
- Mémoire de Gradle limitée : le build Android ne tombe plus faute de
  mémoire sur une machine de 8 Go.

## [0.1.0] — 2026-11-29

Première préversion : coffres, fiches guidées, éditeur et liens,
recherche, graphe, import Obsidian, export, sauvegardes ; paquet `.deb`
et APK.
