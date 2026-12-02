---
type: version
version: 2.0.0
statut: à démarrer
tags: [projet-univers, version-2, prompts]
---
# Version 2 — Projet Univers « Visuel »

> Retour au sommaire : [[00 - Accueil]] · Version précédente : [[Version 1]]

## 1. Description de la V2

La V2 ajoute **deux nouvelles vues** sur les données de la V1, sans changer le format du coffre :

1. **Le tableau blanc infini (« Toiles »)** pour les cartes mentales, les arbres d'alliances, les généalogies et les schémas d'intrigue. Chaque carte posée sur la toile peut **pointer vers une fiche**, et une flèche tracée entre deux fiches peut **devenir une relation typée**.
2. **La chronologie** pour placer les événements de l'univers sur une frise, avec des **calendriers personnalisés** : ères, années négatives, mois inventés (par exemple « 800 ans avant l'ère actuelle » pour le Siècle oublié).

La V2 commence par un **lot de reprise**, parce que la V1 n'est terminée qu'en partie.

**Règles héritées de la V1** : local d'abord, fichiers ouverts, écritures atomiques, SQLite = index reconstructible, interface en français.

**Compatibilité** : les toiles sont enregistrées au format ouvert **JSON Canvas** (`.canvas`), celui qu'utilise Obsidian. Une toile créée ici s'ouvre donc dans Obsidian, et inversement.

### Périmètre

| Inclus en V2 | Reporté |
| --- | --- |
| Toiles infinies : cartes-fiches, notes, images, groupes, flèches étiquetées | Dessin à main levée, formes libres (V2.1) |
| Flèche entre fiches → relation typée (et inversement) | Collaboration en temps réel (V4) |
| Disposition automatique : carte mentale, arbre, généalogie | Cartes géographiques (V3) |
| Génération d'une toile depuis les relations d'une fiche | Export vidéo de la chronologie |
| Chronologie à couloirs (par personnage, faction, lieu) | Calendriers lunaires ou astronomiques complexes |
| Calendriers personnalisés (ères, mois, années négatives) | |
| Export PNG, SVG et PDF des toiles et de la frise | |
| Tactile sur Android (pincer pour zoomer, appui long) | |

---

## 2. Ajouts au modèle de données

**Fichiers du coffre**

```text
MonUnivers/
├── Toiles/
│   └── Alliances de la guerre finale.canvas   # format JSON Canvas
└── .univers/config.json                        # + calendriers
```

**Format d'une toile (JSON Canvas, avec des champs propres préfixés `univers_`)**

```json
{
  "nodes": [
    { "id": "n1", "type": "file", "file": "Personnages/Monkey D. Luffy.md",
      "x": 0, "y": 0, "width": 260, "height": 140, "univers_entite_id": "01JF8Z3K2M9X0Q7T4B6N5R1C8D" },
    { "id": "n2", "type": "text", "text": "Coalition de Joy Boy", "x": 400, "y": 0, "width": 220, "height": 80 },
    { "id": "g1", "type": "group", "label": "Géants d'Elbaph", "x": -50, "y": 300, "width": 600, "height": 300 }
  ],
  "edges": [
    { "id": "e1", "fromNode": "n1", "toNode": "n2", "label": "allié de",
      "univers_relation": "allie_de" }
  ]
}
```

**Date d'un événement (en-tête YAML d'une fiche `evenement`)**

```yaml
date_debut: { calendrier: mondial, ere: AE, annee: -800, precision: annee }
date_fin:   { calendrier: mondial, ere: AE, annee: -700, precision: annee }
couloirs: ["[[Joy Boy]]", "[[Imu]]"]
```

**Calendrier (dans `config.json`)**

```json
"calendriers": [{
  "code": "mondial", "nom": "Calendrier mondial",
  "eres": [{ "code": "AE", "nom": "Ère actuelle", "decalage_jours": 0 }],
  "mois": [{ "nom": "Janvier", "jours": 30 }],
  "jours_par_semaine": 7
}]
```

**Nouvelles tables de l'index**

| Table | Rôle | Colonnes principales |
| --- | --- | --- |
| `toiles` | Une ligne par fichier `.canvas` | `id`, `titre`, `chemin`, `modifie_le`, `hash_contenu` |
| `toile_elements` | Les éléments liés à une fiche | `toile_id`, `element_id`, `entite_id`, `type` |
| `evenements_dates` | Les dates normalisées pour trier | `entite_id`, `debut_abs`, `fin_abs`, `precision`, `calendrier` |
| `evenements_couloirs` | Les couloirs d'un événement | `entite_id`, `couloir_entite_id` |

`debut_abs` et `fin_abs` sont un **nombre de jours absolu** (entier signé), calculé depuis le calendrier. C'est ce qui permet de trier et d'afficher n'importe quelle date inventée sur une seule frise.

---

## 3. Prompt de reprise (à donner en premier)

```text
Tu reprends le projet Flutter « Projet Univers » dont la V1 est partiellement terminée.
Lis d'abord le dépôt en entier, ainsi que « Version 1.md » et « Version 2.md » s'ils sont présents.

1. Fais un AUDIT de la V1 : pour chaque lot 0 à 7 de Version 1.md, indique ce qui est fait,
   partiel ou absent, en vérifiant le code et en lançant `flutter analyze` et `flutter test`.
   Rends un tableau : Lot · Tâche · Statut · Preuve (fichier ou test).
2. Ne touche à rien avant que je valide l'audit.
3. Ensuite, on attaque la V2 lot par lot, en respectant les conventions de la V1 :
   features/<feature>/{data,domain,application,presentation}, un fichier par responsabilité,
   types explicites, pattern matching plutôt que des if en cascade, constantes et enums plutôt
   que des chaînes magiques, écritures atomiques, transactions Drift, i18n FR, tests pour chaque lot.
4. Les toiles utilisent le format ouvert JSON Canvas (.canvas) : conserve TOUS les champs inconnus
   à la relecture, et préfixe nos champs propres par `univers_`.
```

---

## 4. Lots de développement

Durée totale estimée : **environ 12 semaines** à une personne, sans compter le lot 0, qui dépend de l'état réel de la V1.

### Lot 0 — Reprise et stabilisation de la V1
**Durée** : selon l'audit (1 à 3 semaines)
**Tâches**
- [ ] Faire l'audit de la V1 avec le prompt de reprise.
- [ ] Terminer les tâches partielles qui bloquent la V2 : index Drift, liens, relations typées, renommage sûr.
- [ ] Corriger les bugs relevés pendant les tests, et monter la couverture du domaine à 80 % ou plus.
- [ ] Taguer la version `v1.0.0` et publier les installateurs.

**Critère de réception** : `flutter analyze` sans erreur, tous les tests au vert, et tous les critères de réception de la V1 vérifiés.

**Prompt**
```text
Lot V2-0 — Reprise. À partir de l'audit validé, termine en priorité ce qui bloque la V2 :
index Drift complet, analyseur de wikilinks, relations typées avec inverses, renommage sûr.
Corrige les bugs listés, ajoute les tests manquants jusqu'à 80 % de couverture du domaine,
puis vérifie un par un les critères de réception des lots 0 à 7 de Version 1.md.
```

### Lot 1 — Toiles : format et stockage
**Durée** : 1,5 semaine
**Tâches**
- [ ] Modèle `Toile`, `ElementToile` (fichier, texte, image, lien, groupe) et `ConnexionToile`, avec une sérialisation JSON Canvas **sans perte**.
- [ ] Créer, ouvrir, renommer, supprimer et déplacer une toile dans `Toiles/`.
- [ ] Tables `toiles` et `toile_elements` + migration Drift.
- [ ] Mettre à jour le chemin dans les toiles quand une fiche est renommée ou déplacée.
- [ ] Watcher : réindexation des `.canvas` modifiés dans Obsidian.

**Critère de réception** : une toile créée dans Obsidian s'ouvre et se réenregistre sans perdre un seul champ, et une toile créée ici s'ouvre dans Obsidian.

**Prompt**
```text
Lot V2-1 — Toiles : format et stockage. Crée la feature toiles (data/domain/application/presentation).
Modèles : Toile, ElementToile (sealed : fichier, texte, image, lien, groupe), ConnexionToile
(fromNode, toNode, fromSide, toSide, label, color). Sérialiseur JSON Canvas SANS PERTE : champs inconnus
conservés, nos champs préfixés univers_ (univers_entite_id, univers_relation). CRUD des fichiers .canvas
dans Toiles/ avec écriture atomique, tables toiles + toile_elements et leur migration Drift, mise à jour
des chemins quand une fiche est renommée ou déplacée (dans la même transaction que le renommage V1),
watcher pour les .canvas modifiés ailleurs. Tests : aller-retour sur 10 toiles Obsidian réelles.
```

### Lot 2 — Moteur du tableau blanc
**Durée** : 2,5 semaines
**Tâches**
- [ ] Espace infini : zoom (10 % à 400 %), déplacement, mini-carte.
- [ ] Rendu performant : index spatial (quadtree), éléments hors écran non dessinés, niveau de détail selon le zoom.
- [ ] Sélection simple, multiple et au lasso ; déplacer, redimensionner, aligner ; grille magnétique.
- [ ] Annuler et rétablir (pile de commandes), copier, coller et dupliquer.
- [ ] Sauvegarde automatique 2 s après la dernière modification.
- [ ] Tactile : pincer pour zoomer, deux doigts pour se déplacer, appui long pour le menu.

**Critère de réception** : 1 000 éléments sur une toile à 30 images/s ou plus sur un PC milieu de gamme, et un fonctionnement fluide au doigt sur Android.

**Prompt**
```text
Lot V2-2 — Moteur du tableau blanc. Implémente un canvas infini maison (CustomPainter + widgets
positionnés pour les cartes éditables) : matrice de vue (zoom 0,1–4, déplacement), mini-carte,
index spatial quadtree avec culling hors écran et niveaux de détail (au-dessous de 30 % de zoom,
les cartes affichent seulement leur titre et leur couleur), sélection simple/multiple/lasso,
déplacement, redimensionnement, alignement, grille magnétique optionnelle, annuler/rétablir via
le pattern Command, copier/coller/dupliquer, sauvegarde automatique avec un délai de 2 s, gestes
tactiles (pincer, deux doigts, appui long). Benchmark : 1 000 éléments à 30 images/s ou plus.
```

### Lot 3 — Éléments et liens avec les fiches
**Durée** : 2 semaines
**Tâches**
- [ ] Carte-fiche : glisser une fiche depuis l'explorateur vers la toile ; elle affiche l'image, le titre, le type et 2 champs clés.
- [ ] Carte texte (Markdown avec des `[[liens]]`), carte image, groupe titré et coloré.
- [ ] Flèches : droites ou courbes, avec un libellé, une couleur et un sens.
- [ ] **Flèche ↔ relation** : tracer une flèche entre deux cartes-fiches propose de créer la relation typée ; supprimer la flèche propose de garder ou de supprimer la relation.
- [ ] Double-clic sur une carte-fiche : ouverture de la fiche ; carte texte : édition sur place.
- [ ] Les fiches présentes sur une toile apparaissent dans les rétroliens (« Présente dans la toile X »).

**Critère de réception** : une relation créée par une flèche apparaît dans la fiche, dans le graphe et dans le fichier `.md`.

**Prompt**
```text
Lot V2-3 — Éléments et liens. Ajoute : la carte-fiche (glisser-déposer depuis l'explorateur, affichage
image + titre + type + 2 champs clés définis par type), la carte texte Markdown avec wikilinks,
la carte image, le groupe titré et coloré, et les flèches (droites ou courbes, libellé, couleur, sens).
Synchronisation flèche ↔ relation : entre deux cartes-fiches, tracer une flèche ouvre un sélecteur
de types_relation et crée la relation (fichier .md + index, en une transaction) ; supprimer la flèche
demande s'il faut garder ou supprimer la relation. Double-clic : ouvrir la fiche ou éditer le texte.
Ajoute « Présente dans les toiles » dans le panneau des rétroliens. Tests de bout en bout.
```

### Lot 4 — Cartes mentales et dispositions automatiques
**Durée** : 1,5 semaine
**Tâches**
- [ ] Disposition automatique : carte mentale radiale, arbre hiérarchique (haut-bas ou gauche-droite), généalogie.
- [ ] « Générer une toile depuis… » : une fiche + ses relations sur 1 à 3 niveaux, en choisissant les types de relation (par exemple les alliances d'une faction).
- [ ] Modèles de toiles prêts à l'emploi : arbre d'alliances, généalogie, structure d'intrigue en 3 actes, voyage du héros, conflit entre factions.
- [ ] Rafraîchir une toile générée quand les relations changent, sans perdre les éléments ajoutés à la main.

**Critère de réception** : l'arbre des alliances d'une faction de 50 fiches est généré en moins de 2 secondes, lisible et sans chevauchement.

**Prompt**
```text
Lot V2-4 — Dispositions automatiques. Implémente 3 algorithmes de disposition dans un isolate :
radial (carte mentale), arbre hiérarchique de type Reingold-Tilford (orientation haut-bas ou gauche-droite),
généalogie (couples côte à côte, générations alignées). Ajoute « Générer une toile depuis une fiche »
(profondeur 1–3, filtre par types de relation), les modèles de toiles en français (arbre d'alliances,
généalogie, intrigue en 3 actes, voyage du héros, conflit de factions) et le rafraîchissement d'une toile
générée qui conserve les éléments ajoutés à la main (marqués univers_manuel: true). Benchmark :
50 fiches générées en moins de 2 s, aucun chevauchement.
```

### Lot 5 — Calendriers et dates
**Durée** : 1,5 semaine
**Tâches**
- [ ] Éditeur de calendriers : ères avec décalage, mois (nom et nombre de jours), jours par semaine, calendrier grégorien fourni par défaut.
- [ ] Champ date structuré dans les fiches Événement (et la naissance ou la mort dans les fiches Personnage) : calendrier, ère, année, mois et jour optionnels, précision (jour, mois, année, siècle, approximative).
- [ ] Conversion vers un nombre de jours absolu (`debut_abs`, `fin_abs`) et table `evenements_dates`.
- [ ] Affichage lisible : « vers -800 AE », « 12 Lunemort 1522 ».

**Critère de réception** : 3 calendriers différents dans un même coffre, et leurs événements correctement triés ensemble.

**Prompt**
```text
Lot V2-5 — Calendriers et dates. Crée la feature calendriers : modèle Calendrier (ères avec
decalage_jours, mois avec nombre de jours, jours_par_semaine), stocké dans config.json, avec un éditeur
dans les Paramètres et un calendrier grégorien par défaut. Ajoute le type de champ DateUnivers
(calendrier, ère, année signée, mois et jour optionnels, précision : jour, mois, année, siècle, approximative)
pour Événement (date_debut, date_fin, couloirs) et Personnage (naissance, mort). Conversion bidirectionnelle
vers un nombre de jours absolu (int signé), table evenements_dates et sa migration, formatage lisible
en français. Tests avec des propriétés : conversion aller-retour sur 10 000 dates aléatoires par calendrier.
```

### Lot 6 — Chronologie
**Durée** : 2 semaines
**Tâches**
- [ ] Frise horizontale avec un zoom temporel continu (du millénaire au jour).
- [ ] Couloirs : par personnage, faction, lieu ou tag, ou un couloir unique.
- [ ] Événements ponctuels (points) et périodes (barres), couleurs par type ou par tag.
- [ ] Filtres, recherche, et un bouton « aller à » une date ou une ère.
- [ ] Créer un événement en cliquant sur la frise ; ajuster sa date en le faisant glisser (avec confirmation).
- [ ] Ères affichées en bandes de fond (par exemple « Siècle oublié »).

**Critère de réception** : 1 000 événements sur 5 000 ans, zoom et déplacement fluides, et une modification sur la frise écrite dans le fichier `.md`.

**Prompt**
```text
Lot V2-6 — Chronologie. Crée la feature chronologie : frise horizontale CustomPainter avec
un zoom temporel continu (échelles automatiques : millénaire, siècle, décennie, année, mois, jour),
couloirs regroupés par personnage, faction, lieu ou tag (ou un seul couloir), points pour les événements
ponctuels et barres pour les périodes, couleurs par type ou par tag, ères en bandes de fond, filtres,
recherche et « aller à ». Clic sur la frise pour créer un événement à cette date ; glisser un événement
modifie sa date après confirmation (écriture atomique + index). Benchmark : 1 000 événements sur 5 000 ans
à 30 images/s ou plus.
```

### Lot 7 — Intégration, export et livraison
**Durée** : 1 semaine
**Tâches**
- [ ] Liens `[[Nom de la toile]]` depuis les fiches ; toiles et chronologies dans la palette Ctrl+K et la recherche.
- [ ] Le graphe affiche, en option, les toiles comme des nœuds.
- [ ] Export PNG, SVG et PDF d'une toile et de la frise (zone visible ou tout).
- [ ] Coffre d'exemple enrichi : une toile d'alliances, une généalogie et une chronologie.
- [ ] Performances et accessibilité vérifiées sur Android ; installateurs `v2.0.0`.

**Critère de réception** : les exigences non fonctionnelles de la V1 tiennent toujours, et les installateurs `v2.0.0` sont publiés.

**Prompt**
```text
Lot V2-7 — Intégration et livraison. Ajoute : les wikilinks vers les toiles, les toiles et
la chronologie dans la recherche FTS5 et la palette Ctrl+K, une option du graphe pour afficher
les toiles comme nœuds, l'export PNG/SVG/PDF (zone visible ou tout) des toiles et de la frise,
et un coffre d'exemple enrichi (toile d'alliances, généalogie, chronologie avec un calendrier inventé).
Vérifie à nouveau toutes les exigences non fonctionnelles de la V1 sur desktop et Android,
puis prépare les installateurs v2.0.0 et le CHANGELOG en français.
```

---

## 5. Suivi

| Lot | Statut | Début | Fin |
| --- | --- | --- | --- |
| 0 — Reprise et stabilisation V1 | À faire | | |
| 1 — Toiles : format et stockage | À faire | | |
| 2 — Moteur du tableau blanc | À faire | | |
| 3 — Éléments et liens avec les fiches | À faire | | |
| 4 — Cartes mentales et dispositions | À faire | | |
| 5 — Calendriers et dates | À faire | | |
| 6 — Chronologie | À faire | | |
| 7 — Intégration, export, livraison | À faire | | |
