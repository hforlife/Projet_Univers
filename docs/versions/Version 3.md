---
type: version
version: 3.0.0
statut: à démarrer
tags: [projet-univers, version-3, prompts]
---
# Version 3 — Projet Univers « Monde »

> Retour au sommaire : [[00 - Accueil]] · Versions précédentes : [[Version 1]] · [[Version 2]]

## 1. Description de la V3

La V3 apporte **les cartes du monde**, avec un éditeur façon Inkarnate relié aux fiches, et le **manuscrit avancé**. Elle s'appuie sur trois engagements transversaux, aussi importants que les nouvelles fonctions :

1. **Simple pour tout le monde.** Quelqu'un qui n'a jamais utilisé ce genre d'outil doit créer son premier univers, sa première fiche et sa première carte en moins de 10 minutes, sans tutoriel externe.
2. **Fluide.** 60 images/s partout, et 120 sur les écrans qui le permettent. Aucune action ne bloque l'interface plus de 100 ms.
3. **Rapide sur du matériel modeste.** Démarrage en moins de 1,5 s sur un PC de 4 Go de RAM, et tout reste utilisable sur un Android d'entrée de gamme.

**Règles héritées** : local d'abord, fichiers ouverts (Markdown, JSON Canvas), écritures atomiques, SQLite = index reconstructible, interface en français.

### Périmètre

| Inclus en V3 | Reporté |
| --- | --- |
| Mode Simple / Mode Avancé, accueil guidé, aide intégrée | Tutoriels vidéo intégrés |
| Optimisation des performances sur tous les écrans existants | Accélération GPU personnalisée hors Flutter |
| Nouvelle liste des fiches (cartes, tableau éditable, par type) | Vues personnalisées enregistrables (V3.1) |
| Graphe global repensé (filtres, regroupement par faction, panneau latéral) | Graphe 3D |
| Carte simple : image importée + repères, zones et trajets reliés aux fiches | |
| Éditeur de cartes : pinceaux de terrain, tampons, calques, texte sur courbe, styles, export | Génération de cartes par IA |
| Cartes imbriquées (monde → région → ville) et cartes par époque | Cartes 3D, relief en perspective |
| Manuscrit avancé : objectifs, versions, export EPUB, PDF et DOCX | Publication en ligne (V4) |
| Pack d'assets de départ original (dont un style « Sahel et savane ») | Packs vendus dans le store (V4) |

---

## 2. Facile à utiliser : les règles d'ergonomie de la V3

Ces règles s'appliquent à **tous les écrans**, anciens et nouveaux. Chaque lot doit les respecter.

| Règle | Concrètement |
| --- | --- |
| **Mode Simple par défaut** | Seules les fonctions essentielles sont visibles. Le Mode Avancé (dans Réglages) affiche tout : calques, champs personnalisés, relations typées, options du graphe. |
| **Jamais d'écran vide** | Chaque écran vide explique quoi faire et propose un bouton (« Ton graphe est vide. Relie deux fiches pour le voir apparaître. + Ajouter une relation »). |
| **Des mots simples** | Pas de jargon : « Relier à une autre fiche » plutôt que « Ajouter une relation typée » ; « Dossier de l'univers » plutôt que « Coffre » en Mode Simple. |
| **Tout s'annule** | Ctrl+Z partout (fiches, toiles, cartes, chronologie), plus une corbeille de 30 jours pour les fiches supprimées. Aucune confirmation inutile : on agit, on peut annuler. |
| **Une seule action principale par écran** | Un seul bouton orange visible à la fois (« Nouvelle fiche », « Placer un repère »…). |
| **Aide au bon moment** | Bulles d'aide au premier usage de chaque outil, masquables pour toujours ; touche F1 ou bouton « ? » pour l'aide de l'écran. |
| **Sauvegarde invisible** | Pas de bouton « Enregistrer » : un petit indicateur « Enregistré » suffit. |
| **Grandes cibles** | Zones cliquables d'au moins 44 px, texte d'au moins 14 px, contraste AA vérifié. |
| **Indices dans les champs** | Les consignes (« Sépare les alias par des virgules ») restent des indices gris dans le champ, jamais du contenu affiché. |

---

## 3. Performances et fluidité : les objectifs chiffrés

| Mesure | Objectif V3 | Comment |
| --- | --- | --- |
| Démarrage à froid | < 1,5 s (PC 4 Go), < 2,5 s (Android d'entrée de gamme) | Ouverture de l'index seulement, chargement paresseux des vues, splash natif |
| Ouverture d'une fiche | < 80 ms | Cache LRU des fiches récentes, lecture YAML dans un isolate |
| Défilement des listes | 60 images/s avec 10 000 fiches | Listes virtualisées (`ListView.builder`, `SliverList`), hauteur fixe des lignes |
| Recherche | < 50 ms sur 10 000 fiches | FTS5 + requêtes préparées, anti-rebond de 120 ms |
| Graphe global | 60 images/s avec 5 000 nœuds | Simulation dans un isolate, rendu par lots (`drawRawAtlas` / `Vertices`), étiquettes seulement au-dessus d'un seuil de zoom |
| Toiles | 60 images/s avec 2 000 éléments | Quadtree, culling, niveaux de détail, images mises en cache en `ui.Image` |
| Cartes | 60 images/s en peignant sur une carte 8K | Carte découpée en tuiles de 512 px, seules les tuiles modifiées sont redessinées, shaders pour les mélanges |
| Mémoire | < 300 Mo avec un univers de 5 000 fiches et une carte 8K ouverte | Tuiles hors écran libérées, images réduites selon le zoom |
| Saisie | Aucune frappe perdue, aucun gel | Écriture disque et réindexation hors du thread UI |

**Règle de travail** : chaque lot ajoute ses tests de performance au benchmark automatique (`integration_test` + `flutter drive --profile`). Une régression de plus de 10 % bloque la livraison.

---

## 4. Ajouts au modèle de données

```text
MonUnivers/
├── Cartes/
│   ├── Monde connu.carte/            # une carte = un dossier
│   │   ├── carte.json                # calques, tampons, textes, repères, styles
│   │   ├── terrain/                  # masques de terrain en tuiles PNG 512×512
│   │   │   └── 0_0.png …
│   │   └── apercu.webp               # miniature pour les listes
│   └── Royaume d'Alabasta.carte/
├── Assets/                           # tampons et textures ajoutés par l'auteur
└── .univers/
    ├── corbeille/                    # fiches supprimées (30 jours)
    └── versions/                     # versions du manuscrit
```

**Extrait de `carte.json`**

```json
{
  "version": 1,
  "taille": { "largeur": 8192, "hauteur": 4608 },
  "style": "parchemin",
  "parent": null,
  "epoque": { "calendrier": "mondial", "annee": 1524 },
  "calques": [
    { "id": "terrain", "type": "terrain", "visible": true },
    { "id": "relief", "type": "tampons", "visible": true, "elements": [
      { "asset": "montagne_03", "x": 2100, "y": 980, "echelle": 1.2, "rotation": 0 }
    ]},
    { "id": "textes", "type": "textes", "elements": [
      { "texte": "Mer de Grand Line", "courbe": [[1200,2200],[2400,2050],[3600,2250]], "police": "titre" }
    ]},
    { "id": "reperes", "type": "reperes", "elements": [
      { "x": 3010, "y": 1840, "entite_id": "01JF…", "icone": "ville", "sous_carte": "Cartes/Royaume d'Alabasta.carte" }
    ]}
  ]
}
```

**Nouvelles tables de l'index** : `cartes` (id, titre, chemin, parent_id, epoque_abs), `carte_reperes` (carte_id, entite_id, x, y), `manuscrit_versions` (chapitre_id, date, mots, chemin).

---

## 5. Prompt de reprise (à donner en premier)

```text
Tu reprends le projet Flutter « Projet Univers ». La V1 et la V2 sont partiellement terminées.
Lis le dépôt en entier, ainsi que Version 1.md, Version 2.md et Version 3.md.

1. AUDIT : pour chaque lot de la V1 et de la V2, indique fait / partiel / absent, en lançant
   `flutter analyze`, `flutter test` et l'application en mode profile sur Linux.
   Rends un tableau : Version · Lot · Tâche · Statut · Preuve.
2. MESURE : relève les chiffres actuels pour chaque objectif de la section 3 de Version 3.md
   (démarrage, ouverture de fiche, défilement, recherche, graphe, toiles, mémoire),
   avec DevTools et des tests d'intégration en mode profile.
3. ERGONOMIE : liste les écrans qui ne respectent pas les règles de la section 2
   (écrans vides, jargon, indices affichés comme du contenu, actions non annulables).
4. Ne modifie rien avant que je valide l'audit.

Conventions (inchangées) : features/<feature>/{data,domain,application,presentation},
un fichier par responsabilité, types explicites, pattern matching plutôt que des if en cascade,
constantes et enums plutôt que des chaînes magiques, écritures atomiques, transactions Drift,
i18n FR, tests à chaque lot, aucun travail lourd sur le thread UI.
```

---

## 6. Lots de développement

Durée totale estimée : **environ 20 semaines** à une personne, sans compter le lot 0.

### Lot 0 — Reprise et stabilisation de la V2
**Durée** : selon l'audit (1 à 3 semaines)
**Tâches**
- [ ] Audit avec le prompt de reprise.
- [ ] Terminer ce qui bloque la V3 : format JSON Canvas sans perte, calendriers, dates normalisées.
- [ ] Corriger les défauts relevés dans la revue d'interface : titre du graphe local tronqué, indice des alias affiché sous le titre, cartes de champs vides (« — »), moitié droite vide de l'onglet Histoire, cartes de toile trop hautes, section « Univers » manquante dans les Réglages.
- [ ] Taguer `v2.0.0`.

**Critère de réception** : analyse sans erreur, tous les tests au vert, critères de la V2 vérifiés.

**Prompt**
```text
Lot V3-0 — Reprise. À partir de l'audit validé, termine ce qui bloque la V3, puis corrige ces défauts
d'interface : (1) le titre du graphe local et son sélecteur de profondeur ne doivent jamais être tronqués ;
(2) un graphe local sans relation affiche un état vide avec le bouton « Relier à une autre fiche » ;
(3) les indices de saisie (« Sépare les alias par des virgules ») sont des hintText, jamais du contenu ;
(4) les cartes de résumé en haut de fiche n'affichent que les champs remplis, plus un bouton « + Compléter » ;
(5) l'aperçu Markdown de l'onglet Histoire est masquable et masqué par défaut en Mode Simple ;
(6) les cartes-fiches des toiles ont une hauteur automatique ;
(7) ajoute une section « Univers » dans les Réglages (dossier, sauvegardes, réindexer).
Vérifie ensuite les critères de réception de la V2.
```

### Lot 1 — Performances et fluidité
**Durée** : 2,5 semaines
**Tâches**
- [ ] Mettre en place le benchmark automatique (section 3) et mesurer l'état de départ.
- [ ] Démarrage : n'ouvrir que l'index, charger les vues à la demande, splash natif, préchauffage des shaders.
- [ ] Déplacer hors du thread UI tout ce qui lit ou écrit des fichiers, analyse du YAML ou du Markdown, calcule une disposition.
- [ ] Listes virtualisées partout (explorateur, liste, recherche, rétroliens), `const` et `RepaintBoundary` aux bons endroits.
- [ ] Graphe : rendu par lots (`drawRawAtlas`/`Vertices`), étiquettes selon le zoom, simulation qui s'arrête quand le graphe est stable.
- [ ] Cache des images et des fiches récentes (LRU), libération mémoire des vues fermées.
- [ ] Animations de transition Material 3 (200–300 ms) cohérentes, jamais bloquantes.

**Critère de réception** : tous les objectifs de la section 3 atteints pour les écrans existants, mesurés en mode profile sur Linux et sur un Android d'entrée de gamme.

**Prompt**
```text
Lot V3-1 — Performances. Crée d'abord un dossier integration_test/perf/ avec un générateur d'univers
de test (10 000 fiches, 30 000 liens, 50 toiles) et un benchmark qui mesure chaque objectif de la
section 3 de Version 3.md, avec un rapport JSON comparé à la mesure précédente (échec si régression > 10 %).
Ensuite optimise : démarrage paresseux (index seul, vues chargées à la demande, préchauffage des shaders),
tout I/O, parsing et calcul de disposition dans des isolates (compute / Isolate.run ou un pool d'isolates),
listes virtualisées partout, RepaintBoundary et widgets const là où le profileur montre des reconstructions,
rendu du graphe par lots avec drawRawAtlas ou Vertices et étiquettes selon le zoom, arrêt de la simulation
à l'équilibre, cache LRU des fiches et images. Donne le tableau avant/après pour chaque objectif.
```

### Lot 2 — Simple pour tout le monde
**Durée** : 2 semaines
**Tâches**
- [x] Mode Simple / Mode Avancé (réglage global, Simple par défaut) et vocabulaire adapté à chaque mode.
- [x] Accueil guidé à la première ouverture : « Créer mon premier univers » en 3 étapes (nom, genre, premier personnage), avec un univers d'exemple à explorer.
- [x] États vides explicatifs sur chaque écran, avec une action.
- [x] Bulles d'aide au premier usage de chaque outil, aide F1 par écran, recherche dans l'aide.
- [x] Annuler / rétablir partout + corbeille de 30 jours.
- [x] Aperçu au survol des `[[liens]]` (mini-fiche) ; appui long sur mobile.
- [ ] Tests d'utilisabilité : 5 personnes qui ne connaissent pas l'outil, chronométrées sur 5 tâches.

**Critère de réception** : 4 personnes sur 5 créent un univers, une fiche, un lien et la retrouvent dans le graphe en moins de 10 minutes, sans aide.

**Prompt**
```text
Lot V3-2 — Simplicité. Ajoute un réglage ModeInterface { simple, avance } (simple par défaut) qui masque
en Mode Simple : champs personnalisés, relations typées avancées, options du graphe, calques.
Centralise le vocabulaire dans les ARB avec deux variantes par mode (ex. « Dossier de l'univers » / « Coffre »).
Crée l'accueil guidé en 3 étapes (nom de l'univers, genre parmi une liste, premier personnage) et un univers
d'exemple original. Ajoute un composant EtatVide (illustration, phrase, bouton d'action) utilisé par chaque écran,
un système de bulles d'aide au premier usage (mémorisé dans les préférences), une aide F1 contextuelle,
un historique annuler/rétablir global (pattern Command) et une corbeille de 30 jours dans .univers/corbeille/.
Ajoute l'aperçu au survol des wikilinks (appui long sur mobile). Fournis aussi un protocole de test
d'utilisabilité en français (5 tâches, grille de chronométrage).
```

### Lot 3 — Nouvelle liste des fiches et graphe global
**Durée** : 2 semaines
**Tâches**
- [x] Liste : barre de répartition par type (cliquable pour filtrer), affichages Cartes / Tableau / Par type, tri.
- [x] Cartes de fiche : initiales ou image, statut, 2 champs clés par type, nombre de liens, barre de complétude.
- [x] Tableau éditable : modifier plusieurs fiches à la fois (statut, affiliation, tags), colonnes choisies par type.
- [x] Panneau « Santé de l'univers » : fiches sans lien, liens cassés, personnages sans objectif, chacun ouvrant la liste filtrée.
- [x] Graphe global : panneau de filtres (types, relations, options), dispositions Forces / Radial / Hiérarchie / Par faction, halos de faction, taille selon les liens.
- [x] Panneau de la fiche sélectionnée dans le graphe, « Chemin le plus court vers… ».
- [x] Curseur d'époque branché sur la chronologie de la V2.

**Critère de réception** : conforme aux maquettes « Proposition — Liste des fiches » et « Proposition — Graphe global », objectifs de performance tenus.

**Prompt**
```text
Lot V3-3 — Liste et graphe. Reprends les maquettes « Proposition — Liste des fiches » et
« Proposition — Graphe global ». Liste : barre de répartition cliquable, trois affichages (cartes, tableau,
par type), cartes avec complétude (part des champs du schéma remplis), tableau éditable avec édition multiple
en une transaction, panneau Santé de l'univers basé sur des requêtes Drift. Graphe : filtres, quatre
dispositions calculées dans un isolate, halos de faction (enveloppe convexe lissée des membres),
taille des nœuds selon le degré, panneau latéral de la fiche sélectionnée, plus court chemin (BFS),
curseur d'époque qui filtre par evenements_dates. Tout doit tenir les objectifs de la section 3.
```

### Lot 4 — Cartes simples (image + repères)
**Durée** : 2,5 semaines
**Tâches**
- [x] Importer une image (PNG, JPG, WebP) comme fond de carte, découpée en tuiles pour les grandes images.
- [x] Repères reliés aux fiches (icône selon le type de lieu), zones (polygones colorés), trajets (lignes avec flèche et durée).
- [x] Clic sur un repère : aperçu de la fiche ; double-clic : ouverture.
- [x] Cartes imbriquées : un repère peut ouvrir une sous-carte, avec un fil d'Ariane (Monde › Alabasta › Alubarna).
- [x] Cartes par époque : plusieurs versions d'une carte reliées à une date, synchronisées avec le curseur d'époque.
- [x] Dans la fiche Lieu : une mini-carte qui montre où il se trouve.

**Critère de réception** : une carte 8K importée s'affiche et se déplace à 60 images/s, et tous les repères ouvrent la bonne fiche.

**Prompt**
```text
Lot V3-4 — Cartes simples. Crée la feature cartes : format dossier .carte (carte.json + tuiles),
import d'image avec découpage en tuiles 512×512 dans un isolate, visionneuse tuilée (chargement des tuiles
visibles seulement, niveaux de zoom pré-calculés), calques repères / zones / trajets, repères reliés à
une entité (table carte_reperes), aperçu au clic et ouverture au double-clic, sous-cartes avec fil d'Ariane,
versions par époque reliées à evenements_dates et au curseur d'époque, mini-carte dans la fiche Lieu.
Benchmark : image 8192×4608 à 60 images/s en déplacement et zoom.
```

### Lot 5 — Éditeur de cartes (façon Inkarnate)
**Durée** : 5 semaines
**Tâches**
- [x] Nouvelle carte : taille, style (parchemin, couleur, nuit, Sahel et savane), point de départ (vide, île générée, continent généré).
- [x] Pinceaux de terrain : terre, eau, sable, herbe, forêt, désert, neige, roche ; taille, dureté, opacité ; gomme. Masques en tuiles, mélange par shader.
- [x] Génération procédurale de côtes et d'îles (bruit de Perlin / simplex), retouchable au pinceau.
- [x] Tampons : bibliothèque d'assets (montagnes, arbres, villes, ruines, navires…), pose unique ou pinceau de dispersion, rotation, échelle, miroir.
- [x] Calques : ajouter, masquer, verrouiller, réordonner, opacité.
- [x] Textes : sur ligne ou sur courbe, polices de titre et de carte, contour et ombre.
- [x] Effets : contour de côte, ombre portée des tampons, vieillissement, grille carrée ou hexagonale, rose des vents, échelle.
- [x] Export PNG jusqu'à 8K, en arrière-plan avec une barre de progression.
- [x] Pack d'assets de départ **original ou sous licence CC0** (au moins 150 tampons), dont un style « Sahel et savane » : baobabs, cases, greniers, mosquées en banco, falaises, fleuve.

**Critère de réception** : peindre sur une carte 8K reste à 60 images/s ; une personne en Mode Simple crée une petite île avec une ville et un nom en moins de 5 minutes.

**Prompt**
```text
Lot V3-5 — Éditeur de cartes. Étends la feature cartes avec un éditeur : modèle de calques (terrain, tampons,
textes, repères, effets), pinceaux de terrain qui écrivent dans des masques en niveaux de gris découpés en tuiles
(seules les tuiles touchées sont mises à jour et réécrites), mélange des textures par FragmentProgram
(shaders GLSL dans shaders/), génération procédurale de côtes par bruit simplex dans un isolate,
tampons (pose, dispersion au pinceau avec densité et variation aléatoire, rotation, échelle, miroir),
texte sur courbe de Bézier, effets (contour de côte, ombres, vieillissement, grilles, rose des vents, échelle),
annuler/rétablir par tuile, export PNG 8K en tâche de fond. Prévois la structure d'un pack d'assets
(manifest.json + images) et un pack de départ de démonstration avec des formes simples en attendant les vrais
graphismes. En Mode Simple, n'affiche que : pinceau, gomme, tampons, texte, et 4 terrains.
```

### Lot 6 — Manuscrit avancé
**Durée** : 2 semaines
**Tâches**
- [x] Objectifs d'écriture (par jour, par chapitre, par tome) et statistiques simples (série de jours, mots par jour).
- [x] Statut des chapitres (idée, brouillon, relu, terminé) et vue tableau de liège.
- [x] Versions d'un chapitre (instantanés automatiques et manuels), comparaison entre deux versions.
- [x] Mode lecture : une fiche ou un chapitre mis en page comme un livre ou un wiki.
- [x] Export EPUB, PDF et DOCX avec page de titre, table des matières et styles.
- [x] Export d'une fiche personnage en carte image (PNG) à partager.

**Critère de réception** : un manuscrit de 12 chapitres s'exporte en EPUB valide (contrôlé par EPUBCheck) et en PDF lisible.

**Prompt**
```text
Lot V3-6 — Manuscrit avancé. Ajoute aux chapitres : statut (enum), objectif de mots, statistiques d'écriture
(table manuscrit_stats), vue tableau de liège glisser-déposer, instantanés de version dans .univers/versions/
avec comparaison mot à mot, mode lecture mis en page, export EPUB 3 (généré en Dart, validé par EPUBCheck dans
les tests), PDF (package pdf) et DOCX, chacun dans un isolate avec progression. Ajoute l'export d'une fiche
personnage en carte PNG partageable (RepaintBoundary.toImage, format 1080×1350).
```

### Lot 7 — Finition et livraison
**Durée** : 1,5 semaine
**Tâches**
- [ ] Repasser le benchmark complet et les tests d'utilisabilité.
- [ ] Univers d'exemple enrichi : une carte du monde, une sous-carte, un manuscrit de 3 chapitres.
- [ ] Guide de démarrage illustré en français (intégré et en PDF).
- [ ] Installateurs `v3.0.0` : DEB et AppImage (Linux), EXE/MSIX (Windows), DMG (macOS), APK et AAB (Android).

**Critère de réception** : toutes les cibles des sections 2 et 3 tenues, installateurs publiés.

**Prompt**
```text
Lot V3-7 — Livraison. Repasse le benchmark complet (rapport avant/après depuis le lot V3-1), corrige les
régressions, enrichis l'univers d'exemple (carte du monde, sous-carte, 3 chapitres), rédige GUIDE.md et un PDF
illustré en français pour débutants, prépare dans la CI les installateurs v3.0.0 (deb, AppImage, MSIX/EXE,
DMG, APK, AAB) et le CHANGELOG. Termine par la vérification, une par une, des règles de la section 2
et des objectifs de la section 3.
```

---

## 7. Suivi

| Lot | Statut | Début | Fin |
| --- | --- | --- | --- |
| 0 — Reprise et stabilisation V2 | Fait | 2026-12-02 | 2026-12-02 |
| 1 — Performances et fluidité | Objectifs tenus le 2026-12-04 (machine sur secteur, univers de 10 000 fiches), sauf la mémoire, à remesurer avec la carte 8K ouverte (voir lot 7). Écart : sur ordinateur, les écrans s'affichent sans animation de transition (comme un éditeur de texte) ; toute animation imposait une image hors champ à chaque ouverture de fiche. Les transitions Material 3 restent sur téléphone | 2026-12-02 | 2026-12-04 |
| 2 — Simple pour tout le monde | Fait, sauf les tests avec 5 personnes (protocole prêt : `docs/protocole_test_utilisabilite.md`). Ctrl+Z global : fiches créées, supprimées, déplacées, renommées ; le texte et les toiles gardent leur propre historique | 2026-12-02 | 2026-12-03 |
| 3 — Liste des fiches et graphe global | Fait (objectifs de performance à remesurer sur machine calme, avec le lot 1) | 2026-12-03 | 2026-12-03 |
| 4 — Cartes simples | Fait. Mesure 8K (8192×4608, 300 repères) : 3,9 ms par image en médiane, 6,6 ms à 90 % (objectif 16,7 ms) ; import 6 s, dans un isolat. Écarts : pas de tables `cartes` / `carte_reperes` dans l'index (les cartes, peu nombreuses, sont lues depuis `Cartes/*.carte`) ; les fonds datés suivent le curseur d'époque commun (graphe et cartes), et non `evenements_dates` | 2026-12-03 | 2026-12-03 |
| 5 — Éditeur de cartes | Fait, sauf le test « île avec une ville et un nom en moins de 5 minutes en Mode Simple », à faire avec de vraies personnes. Mesure 8K (8192×4608, 200 tampons, textes, grille, rose des vents) : un trait de pinceau coûte 3,3 ms par image en médiane, 6,7 ms à 90 % en vue d'ensemble (objectif 16,7 ms ; thread d'interface, rastérisation non comptée). Choix : masques au quart de la résolution de la carte, en tuiles de 256 px (1024 px de carte) ; chaque tuile est « cuite » par le shader en une image de 512 px, l'export appelle le shader directement. Écarts : le calque « repères » n'est pas affiché dans l'éditeur (il l'est dans la visionneuse) ; les 207 tampons du pack de départ sont des formes simples dessinées par programme (`tool/pack_tampons/`), en attendant de vrais graphismes | 2026-12-03 | 2026-12-03 |
| 6 — Manuscrit avancé | Fait. Critère vérifié par les tests : un manuscrit de 12 chapitres (titres, listes, tableaux, notes, images, liens) s'exporte en EPUB sans erreur ni avertissement d'EPUBCheck 5.4.0, et en PDF A5 de 36 pages lisible (texte extrait par poppler, table des matières qui renvoie aux bonnes pages). Le DOCX s'ouvre dans LibreOffice. Écarts : pas de tables `manuscrit_stats` / `manuscrit_versions` dans l'index (qui se reconstruit) ; le journal d'écriture et les objectifs sont dans `.univers/manuscrit.json` et les versions dans `.univers/versions/`, donc dans les sauvegardes. EPUBCheck (Java) se télécharge avec `tool/epubcheck.sh` ; sans lui, le test de validation est sauté. Le « tome » est le manuscrit entier. Dans le DOCX, les numéros de page de la table des matières se remplissent quand Word met les champs à jour. Les emoji ne s'affichent pas dans le PDF | 2026-12-03 | 2026-12-03 |
| 7 — Finition et livraison | En cours. Fait : univers d'exemple enrichi (carte du monde, sous-carte, manuscrit de 3 chapitres) ; guide du débutant illustré (GUIDE.md, écran « Guide du débutant » avec export PDF, `docs/Guide_Projet_Univers.pdf` joint aux versions) ; version 3.0.0, AAB dans la CI (signature si les secrets existent), CHANGELOG. Benchmark du 2026-12-04 comparé au lot 1 (2026-12-02) : ouverture d'une fiche 157,9 → 60,8 ms à 90 % ; graphe 25,7 → 89,8 images/s ; toile 37,6 → 205,7 ; recherche 39 → 31 ms au pire ; index 1 338 → 1 046 ms ; démarrage 269 → 230 ms. Reste : mesure de la mémoire avec la carte 8K ouverte (étape ajoutée au benchmark), tests d'utilisabilité avec 5 personnes (protocole : `docs/protocole_test_utilisabilite.md`), MSIX (l'EXE existe), publication de v3.0.0 | 2026-12-03 | |
