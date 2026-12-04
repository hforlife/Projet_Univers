# Journal des versions

Toutes les versions notables de Projet Univers. Dates au format
AAAA-MM-JJ.

## [3.0.0] — 2026-12-04

La version « facile et rapide » : Mode Simple, cartes du monde (import
et éditeur), manuscrit complet, aide et guide illustré, et une appli
nettement plus fluide sur un grand univers.

### Nouveautés

- **Guide du débutant illustré** (accueil, centre d'aide, Paramètres ›
  Aide) : dix minutes pour tout découvrir, avec des captures de
  l'univers d'exemple ; bouton « Enregistrer le guide en PDF ». Le même
  guide est publié en PDF avec chaque version
  (`docs/Guide_Projet_Univers.pdf`).
- **Univers d'exemple enrichi** : une carte du monde dessinée (*Les
  Terres de Kalaba* : fleuve, montagnes, désert, forêt, repères reliés
  aux fiches, route des caravanes), une sous-carte (*Pays de Djéliba*) et
  un manuscrit de trois chapitres (terminé, relu, brouillon) avec
  objectifs et résumés.
- **Mode Simple / Mode Avancé** (Paramètres › Interface). Le Mode Simple,
  par défaut, n'affiche que l'essentiel : l'aperçu à côté du texte de la
  fiche est masqué (il reste à un clic), pas de champs personnalisés, de
  types de relation sur mesure ni de précision de relation, pas de
  dispositions, halos, curseur d'époque ni réglages dans le graphe. Les
  mots changent aussi : « univers » en Mode Simple, « coffre » en Mode
  Avancé.
- **Créer mon univers en 3 étapes** : nom, genre (fantasy, science-fiction,
  historique…), premier personnage. Les options (description, modèle,
  couverture, emplacement) sont rangées sous « Plus d'options ». Le genre
  est enregistré dans `config.json`.
- **Aide intégrée** : une bulle au premier usage de chaque outil (« Compris »
  la masque pour toujours), F1 ou menu « ⋮ › Aide » pour l'aide de l'écran,
  recherche dans l'aide, « Revoir les bulles d'aide » dans les Paramètres.
- **Annuler / rétablir** (Ctrl+Z, Ctrl+Maj+Z ou Ctrl+Y, et menu « ⋮ ») :
  création, suppression, déplacement et renommage des fiches. La frappe
  dans un champ garde son propre Ctrl+Z.
- **Corbeille de 30 jours** (menu « ⋮ › Corbeille ») : une fiche supprimée
  y va, sans confirmation, avec « Annuler » dans le message ; restaurer,
  effacer ou vider la corbeille. Elle est rangée dans
  `.univers/corbeille/`, hors des sauvegardes et des archives.
- **Aperçu des liens** : survoler un `[[lien]]` de l'aperçu montre une
  mini-fiche (type, titre, début du texte) ; appui long sur mobile.
- Raccourci Ctrl+N : nouvelle fiche.
- **Tableau des fiches modifiable** : cocher des lignes (ou toutes),
  puis changer le statut, ajouter une affiliation, ajouter ou retirer un
  tag sur toutes à la fois. Tout ou rien, et une seule action à annuler.
  Avec un seul type affiché, ses champs deviennent des colonnes triables.
- Santé de l'univers : « liens vers des fiches absentes » ouvre la liste
  des fiches concernées.
- **Cartes** (nouvelle section du rail) : importer une image (PNG, JPG,
  WebP), découpée en tuiles de 512 px sur plusieurs niveaux de zoom pour
  rester fluide même en 8K. Déplacement et zoom à la souris, à la molette
  ou au doigt. Repères reliés aux fiches (icône selon la catégorie du
  lieu), zones colorées, trajets avec flèche et durée ; annuler la
  dernière modification ; enregistrement automatique. Clic sur un repère :
  aperçu de la fiche ; double-clic : la fiche s'ouvre.
- Sous-cartes : un repère ouvre une autre carte, avec un fil d'Ariane
  (Les Terres de Kalaba › Pays de Djéliba). Fonds datés : plusieurs
  images d'une même carte selon l'époque, qui suivent le curseur
  d'époque du graphe.
- Fiche d'un lieu : bloc « Sur les cartes » avec une mini-carte centrée sur
  son repère.
- Format : une carte est un dossier `Cartes/<Nom>.carte/` (`carte.json`,
  `tuiles/`, `apercu.png`) ; une carte supprimée va à la corbeille.
- **Éditeur de cartes** (« Dessiner une carte » dans Cartes) : choisir
  la taille (jusqu'à 8192 × 4608), le style (parchemin, couleur, nuit,
  Sahel et savane) et le départ (vide, île ou continent générés).
  Pinceaux de terrain (eau, terre, sable, herbe, forêt, désert, neige,
  roche) avec taille, dureté et opacité, et gomme ; le terrain généré se
  retouche au pinceau. Tampons posés un à un ou semés au pinceau de
  dispersion (densité, variation), avec rotation, échelle et miroir.
  Textes sur une ligne ou sur une courbe, police de titre ou de carte,
  contour et ombre. Calques à ajouter, masquer, verrouiller, réordonner,
  avec opacité. Effets : contour des côtes, ombre des tampons,
  vieillissement, grille carrée ou hexagonale, rose des vents, échelle.
  Annuler / rétablir (Ctrl+Z, Ctrl+Maj+Z) ; enregistrement automatique.
- Export PNG d'une carte dessinée en 2K, 4K ou 8K, en arrière-plan avec
  une barre de progression.
- En Mode Simple, l'éditeur n'affiche que le pinceau, la gomme, les
  tampons, le texte et quatre terrains (eau, sable, herbe, forêt).
- **Pack de tampons de départ** : 207 dessins originaux (CC0) — montagnes,
  collines, arbres, forêts, villes, châteaux, ruines, navires, rochers,
  puits, phares, ponts, et un style « Sahel et savane » (baobabs, acacias,
  cases, concessions, greniers, mosquées en banco, falaises, fleuve,
  oasis, tentes). Un pack est un dossier `manifest.json` + images ; les
  packs d'un univers se rangent dans `Cartes/Packs/`.
- Format : le terrain d'une carte dessinée est rangé dans
  `terrain/<n>_a.png` et `<n>_b.png` (une tuile par 1024 px de carte) ; le
  reste du dessin (calques, tampons, textes, effets) est dans `carte.json`.
- Polices Noto Serif Display et Noto Serif Italique (licence OFL) pour les
  textes des cartes.
- **Manuscrit avancé** :
  - objectifs de mots par jour, par chapitre et pour tout le manuscrit ;
    bandeau « mots aujourd'hui », série de jours d'écriture et
    avancement, avec les 14 derniers jours en Mode Avancé ;
  - statut de chaque chapitre (idée, brouillon, relu, terminé) ;
  - vue « tableau de liège » : une carte par chapitre (résumé, statut,
    mots), à glisser pour changer l'ordre.
- **Versions des chapitres** : un instantané du texte est pris tout seul
  quand on écrit (au plus un par quart d'heure, 40 gardés), ou à la
  demande, et peut être nommé. La comparaison avec le texte actuel ou une
  autre version montre les mots ajoutés et retirés. On peut restaurer une
  version, et le texte remplacé est gardé avant. Les versions sont
  rangées dans `.univers/versions/`, les objectifs et le journal
  d'écriture dans `.univers/manuscrit.json`.
- **Mode lecture** (bouton « Lire », menu « ⋮ › Lire » d'une fiche) :
  - « livre » : colonne de texte en Noto Serif, chapitre précédent et
    suivant, flèches ← →, taille du texte ;
  - « wiki » : encadré avec l'image, les champs, les relations et les
    tags.
  Les liens mènent aux fiches, elles aussi en lecture.
- **Export du manuscrit en EPUB, PDF (A5) et DOCX** : page de titre
  (titre, sous-titre, auteur réglables), table des matières, un chapitre
  par page, images du coffre. Le fichier est produit en arrière-plan,
  avec une barre de progression. L'EPUB est validé par EPUBCheck dans les
  tests (`tool/epubcheck.sh`).
- **Carte à partager** (menu « ⋮ » d'une fiche) : une image PNG de
  1080 × 1350 pixels avec l'image, le type, le titre, les champs
  principaux, un extrait du texte et les tags.
- Police Noto Serif (licence OFL) pour la lecture et le PDF du manuscrit.

### Améliorations

- Graphe : les halos de faction épousent leurs membres (enveloppe
  convexe arrondie) au lieu d'un cercle ; les dispositions d'un grand
  graphe (400 fiches et plus) sont calculées sans figer l'interface.
- Écrans vides qui expliquent et proposent une action : aucune fiche,
  aucun résultat de recherche (« Créer la fiche « … » »), aucun tag,
  manuscrit vide, graphe vide.
- Graphe local d'une fiche : profondeur 1 ou 2 au choix, en-tête qui
  passe à la ligne au lieu d'être coupé.
- Une fiche sans lien montre « Relier à une autre fiche » dans son
  graphe local, au lieu d'un simple message.
- Cartes de fiche des toiles : la hauteur suit le contenu (titre, champs,
  image), sans vide en bas ni texte coupé.
- Consignes de saisie (tags, listes de fiches, choix possibles) affichées
  en indice gris dans le champ, plus sous le champ.
- Paramètres : la section du dossier ouvert s'appelle « Univers ».

### Performances (univers de test : 10 000 fiches, 30 000 liens)

- Vue d'ensemble des fiches : 88 s → 1 s (requête réécrite).
- Synchronisation des toiles à l'ouverture : 4 s → 0,3 s (index sans
  casse sur les chemins, seules les cartes qui changent sont réécrites ;
  index du coffre en version 4).
- Frappe dans le texte d'une fiche : 70 ms → 5 ms par frappe (liens de
  l'aperçu résolus par un index, aperçu masqué non construit, écran non
  reconstruit à chaque frappe).
- Ouverture d'une fiche plus rapide : petite fiche lue sans attente,
  graphe local lu autour de la fiche seulement, panneaux de droite
  affichés juste après le texte, transitions sans « instantané » sur
  ordinateur.
- Graphe global à 5 000 nœuds : environ 3 fois plus fluide (étiquettes
  des halos qui n'étaient plus mises en cache, caméra qui ne reconstruit
  plus tout l'écran, couleurs et groupes calculés une fois).
- Ouverture d'une fiche : 158 → 61 ms (90 % des ouvertures). Sur
  ordinateur, les écrans s'affichent sans animation de transition :
  l'animation imposait une image calculée hors champ à chaque ouverture.
- Graphe global à 5 000 nœuds : 26 → 90 images/s. Les halos de faction
  et l'ordre des étiquettes ne sont plus recalculés à chaque image, et le
  survol d'un nœud ne redessine que le graphe.
- Benchmark automatique : `tool/benchmark.sh` (mode profile), rapport
  JSON dans `build/perf/`, échec si une mesure régresse de plus de 10 %.
  Nouvelle étape : une carte 8K ouverte (fluidité et mémoire).

### Installateurs

- Linux : `.deb` (Debian, Ubuntu, Mint) et AppImage ; Windows : `.exe`
  (Inno Setup) ; Android : un APK par architecture et, nouveau, un
  **AAB** pour le Play Store. Pas de version macOS pour cette version. Les paquets Android sont signés
  avec la clé de publication si les secrets de la CI
  (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`,
  `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`) existent, sinon avec la
  clé de débogage.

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
