---
type: version
version: 1.0.0
statut: à démarrer
tags: [projet-univers, version-1, prompts]
---
# Version 1 — Projet Univers

> Retour au sommaire : [[00 - Accueil]]

## 1. Description du projet

**Projet Univers** (nom provisoire) est un logiciel **gratuit, léger et 100 % local** pour les auteurs. Il réunit au même endroit tout ce qu'il faut pour construire un univers de fiction, qu'il s'agisse d'un monde original ou de la cartographie d'un univers existant (One Piece, MCU, Ankama…) pour un usage personnel.

**Pourquoi.** Les outils actuels sont soit généralistes (Obsidian), soit payants et en ligne (World Anvil, Campfire), soit limités à la rédaction (Manuskript, bibisco). Aucun ne propose fiches guidées, rédaction, liens et graphe **gratuitement, hors ligne, en français, sur un PC modeste ou un Android**. Le public visé en priorité : les jeunes créateurs africains qui rêvent de bâtir leur propre univers.

**Ce que fait la V1.**
- Des **coffres** : un dossier = un univers, compatible avec Obsidian.
- Des **fiches typées et guidées** : Personnage, Lieu, Faction, Événement, Système de pouvoir, Objet, Espèce, Note.
- Un **éditeur Markdown** avec des liens `[[...]]`, des alias, des relations typées et des rétroliens.
- Une **recherche plein texte**, des tags hiérarchiques et une palette de commandes.
- Un **graphe** interactif global et local.
- L'**import et l'export** Obsidian, l'export ZIP et PDF, et des sauvegardes automatiques.
- Un **manuscrit simple** (chapitres ordonnés, compteur de mots) et un mode concentration.

**Plateformes** : Windows, Linux, macOS, Android. **Stack** : Flutter, Dart, Riverpod, Drift (SQLite + FTS5), go_router. Détails dans [[06 - Architecture]] et [[04 - Modèle de données]].

**Règle d'or** : les fichiers `.md` (avec en-tête YAML) sont la source de vérité ; SQLite n'est qu'un index reconstructible.

---

## 2. Prompt de création du projet

> À coller tel quel dans un agent de code (Claude Code ou autre), à la racine d'un dossier vide. Ensuite, utiliser les prompts de lot (section 3) un par un.

```text
Tu es un développeur Flutter senior. Crée le projet « Projet Univers » (nom provisoire) :
un logiciel gratuit, 100 % local, pour les auteurs qui construisent des univers de fiction
(fiches, rédaction, liens, graphe). Plateformes : Windows, Linux, macOS, Android.

PRINCIPES NON NÉGOCIABLES
- Local d'abord : aucun appel réseau obligatoire, aucune télémétrie.
- Les fichiers Markdown (.md + en-tête YAML) sont la SOURCE DE VÉRITÉ.
  SQLite (Drift) n'est qu'un INDEX reconstructible à partir des fichiers.
- Coffre compatible Obsidian : wikilinks [[Nom]] et [[Nom|alias]], dossiers lisibles.
- Léger : démarrage < 2 s sur PC 4 Go de RAM, < 250 Mo de mémoire avec 2 000 fiches.
- Écritures atomiques (fichier temporaire puis renommage) ; mises à jour SQLite en transaction.
- Interface en français par défaut (fichiers ARB), prête pour l'anglais.

STACK
- Flutter stable, Dart avec null safety stricte, analysis_options strict (very_good_analysis ou équivalent).
- État : Riverpod avec génération de code. Navigation : go_router.
- Base : Drift (SQLite) avec FTS5. Fichiers : dart:io + package watcher. YAML : package yaml.
- Identifiants : ULID. Tests : flutter_test + mocktail.

CONVENTIONS DE CODE
- Architecture par fonctionnalité : lib/features/<feature>/{data,domain,application,presentation}.
- Un fichier par responsabilité (entité, dépôt, service, provider, écran, widget).
- Types explicites partout, `switch` en expression / pattern matching plutôt que des if en cascade,
  constantes et enums plutôt que des chaînes magiques.
- Code complet, prêt pour la production, commenté en français aux endroits non évidents.
- Gestion d'erreurs typée (classe Failure / Result), jamais d'exception silencieuse.

STRUCTURE D'UN COFFRE
MonUnivers/
  .univers/config.json      (nom, version du schéma, types personnalisés)
  .univers/index.sqlite     (index reconstructible)
  .univers/sauvegardes/
  Personnages/ Lieux/ Factions/ Evenements/ Pouvoirs/ Objets/ Especes/ Notes/ Chapitres/ Medias/

FORMAT D'UNE FICHE
---
id: <ULID>
type: personnage
titre: Monkey D. Luffy
alias: [Luffy]
statut: vivant
relations:
  - { type: allie_de, cible: "[[Roronoa Zoro]]" }
tags: [arc/elbaph]
---
Texte libre en Markdown avec des [[liens]].

TABLES DE L'INDEX
entites(id, type, titre, chemin, champs JSON, cree_le, modifie_le, hash_contenu)
alias(entite_id, alias) · liens(source_id, cible_id NULL, cible_texte, position)
relations(id, source_id, cible_id, type_relation, libelle) · types_relation(code, libelle, inverse)
tags(id, chemin) · entite_tags(entite_id, tag_id) · recherche (FTS5 : titre, contenu, champs)

MÉTHODE
- On avance LOT PAR LOT. Ne commence que le lot demandé.
- Pour chaque lot : propose d'abord un court plan (fichiers créés ou modifiés), puis code,
  puis écris les tests, puis donne la commande pour lancer l'appli et les tests.
- À la fin de chaque lot, vérifie les critères de réception un par un et dis lesquels sont tenus.

COMMENCE PAR LE LOT 0 (voir le prompt du lot 0).
```

---

## 3. Lots de développement

Durée totale estimée : **environ 14 semaines** à une personne. Chaque lot se termine par une version utilisable.

### Lot 0 — Socle
**Durée** : 1 semaine
**Tâches**
- [ ] Créer le projet Flutter avec les plateformes windows, linux, macos et android.
- [ ] Mettre en place l'arborescence `core/` + `features/` et un lint strict.
- [ ] Thème Material 3 clair et sombre (sombre par défaut), tokens de design (couleurs par type de fiche).
- [ ] Internationalisation : ARB FR (et EN vide), sélection de la langue.
- [ ] go_router avec les routes vides (accueil, espace de travail, paramètres).
- [ ] Riverpod initialisé, classe `Failure` / `Result`.
- [ ] CI (GitHub Actions) : analyse, tests, build desktop et APK.
- [ ] Prototype rapide des 3 options d'éditeur Markdown, avec une note de décision.

**Critère de réception** : l'appli démarre sur les 4 plateformes avec un écran d'accueil traduit, et la CI est verte.

**Prompt**
```text
Lot 0 — Socle. Crée le projet Flutter (windows, linux, macos, android) selon le prompt de création.
Mets en place : arborescence core/ + features/, lint strict, thème Material 3 clair/sombre (sombre par défaut)
avec des tokens de design (une couleur par type de fiche : personnage, lieu, faction, evenement, pouvoir,
objet, espece, note), i18n ARB (FR complet, EN vide), go_router avec les routes accueil / espace / parametres,
Riverpod, une classe Failure et un type Result. Ajoute un workflow GitHub Actions (analyze, test,
build linux + apk). Enfin, crée un dossier prototypes/ avec 3 mini-démos d'éditeur Markdown (appflowy_editor,
super_editor, re_editor + rendu markdown) et un fichier DECISION_EDITEUR.md qui compare leurs licences,
leurs performances et le support des [[wikilinks]]. Termine par la vérification du critère de réception.
```

### Lot 1 — Coffres
**Durée** : 1,5 semaine
**Tâches**
- [ ] Entité `Coffre` + `config.json` (nom, description, couverture, version du schéma).
- [ ] Créer un coffre (assistant : nom, couverture, modèle de départ) et générer l'arborescence.
- [ ] Ouvrir un coffre existant (sélecteur de dossier), y compris un dossier Obsidian.
- [ ] Base Drift dans `.univers/index.sqlite` : toutes les tables + migrations versionnées.
- [ ] Liste des coffres récents (préférences locales).
- [ ] Sur Android : coffres dans le dossier de l'appli, avec import et export.

**Critère de réception** : on crée un coffre, on ferme l'appli, on la rouvre, et le coffre est retrouvé avec son index.

**Prompt**
```text
Lot 1 — Coffres. Implémente la feature coffres (data/domain/application/presentation) :
entité Coffre, lecture/écriture atomique de .univers/config.json, assistant de création (nom, couverture,
modèle de départ : vide / mon univers / univers existant) qui génère l'arborescence standard,
ouverture d'un dossier existant (y compris un coffre Obsidian sans .univers/, que tu initialises),
base Drift .univers/index.sqlite avec TOUTES les tables du schéma et des migrations versionnées,
liste des coffres récents. Gère Android (dossier de l'application + import/export). Écris les tests
du dépôt et du service. Vérifie le critère : créer, fermer, rouvrir, tout est retrouvé.
```

### Lot 2 — Fiches et modèles
**Durée** : 2,5 semaines
**Tâches**
- [ ] Enum `TypeEntite` (8 types) et définition des champs par type (schéma déclaratif).
- [ ] Sérialisation front-matter YAML ↔ objet `Entite` (sans perte, ordre des clés stable).
- [ ] Créer, modifier, supprimer et déplacer une fiche, avec une écriture atomique du `.md` puis l'indexation.
- [ ] Formulaire de fiche généré à partir du schéma du type.
- [ ] Questions guides par type, masquables.
- [ ] Champs personnalisés et types personnalisés (stockés dans `config.json`).
- [ ] Image principale et galerie (fichiers dans `Medias/`).

**Critère de réception** : une fiche Personnage créée dans l'appli s'ouvre correctement dans Obsidian, et une fiche modifiée dans Obsidian se relit sans perte.

**Prompt**
```text
Lot 2 — Fiches et modèles. Crée la feature entites : enum TypeEntite (personnage, lieu, faction,
evenement, pouvoir, objet, espece, note), un schéma déclaratif des champs par type (Personnage : alias,
statut [vivant/mort/inconnu], age, origine, affiliation, pouvoirs, apparence, personnalite, objectif, peur ;
définis les autres types de façon cohérente), un sérialiseur front-matter YAML ↔ Entite SANS PERTE
(clés inconnues conservées, ordre stable), le CRUD avec écriture atomique puis indexation dans Drift
(entites, alias, tags), un formulaire généré depuis le schéma, des questions guides par type (5 par type,
en français, masquables), des champs et types personnalisés stockés dans config.json, une image principale
et une galerie dans Medias/. Tests : aller-retour YAML sur 20 fiches variées, dont des fiches écrites à la main
façon Obsidian.
```

### Lot 3 — Éditeur et liens
**Durée** : 3 semaines
**Tâches**
- [ ] Intégrer l'éditeur choisi au lot 0, avec aperçu en direct et sauvegarde automatique 2 s après la dernière frappe.
- [ ] Analyseur de liens `[[Nom]]`, `[[Nom|alias]]`, `[[Nom#Section]]`.
- [ ] Autocomplétion dès `[[` (titres + alias).
- [ ] Lien vers une fiche absente : affichage distinct, et création de la fiche au clic.
- [ ] Relations typées : panneau, catalogue `types_relation` avec les inverses, relations personnalisées.
- [ ] Panneau des rétroliens (liens + relations entrantes).
- [ ] Renommage : réécriture de tous les liens du coffre, en une transaction et sur tous les fichiers concernés.
- [ ] Manuscrit simple : `Chapitres/` ordonné et compteur de mots ; mode concentration.

**Critère de réception** : renommer une fiche met à jour 100 % des liens qui y pointent, sans corrompre aucun fichier.

**Prompt**
```text
Lot 3 — Éditeur et liens. Intègre l'éditeur retenu dans DECISION_EDITEUR.md : aperçu en direct,
sauvegarde automatique avec un délai de 2 s. Écris un analyseur de wikilinks ([[Nom]], [[Nom|alias]],
[[Nom#Section]]) qui alimente la table liens (cible_id nul si la fiche est absente). Ajoute l'autocomplétion
dès [[ (titres + alias, tri par pertinence), un style distinct pour les liens cassés avec création de la fiche
au clic, un panneau Relations typées (catalogue types_relation avec les inverses : parent_de/enfant_de,
allie_de/allie_de, membre_de/a_pour_membre, situe_a/contient, possede/possede_par, participe_a/a_pour_participant),
un panneau Rétroliens, et le RENOMMAGE SÛR (réécriture de tous les fichiers concernés, écritures atomiques,
annulation complète si une étape échoue). Ajoute le manuscrit simple (Chapitres/ ordonnés, compteur de mots)
et un mode concentration. Tests : renommage sur un coffre de 500 fiches avec liens et alias.
```

### Lot 4 — Recherche et navigation
**Durée** : 1,5 semaine
**Tâches**
- [ ] Explorateur : par type et par dossier, tri, filtres, glisser-déposer pour déplacer.
- [ ] Recherche FTS5 (titre, contenu, champs), avec les extraits surlignés.
- [ ] Tags hiérarchiques (`#arc/elbaph`) avec un arbre des tags.
- [ ] Palette de commandes Ctrl+K : ouvrir, créer « X », lancer des actions.
- [ ] Onglets multiples sur ordinateur, navigation par onglets en bas sur Android.

**Critère de réception** : une recherche répond en moins de 100 ms sur un coffre de 2 000 fiches.

**Prompt**
```text
Lot 4 — Recherche et navigation. Implémente : l'explorateur (vue par type et vue par dossier, tri, filtres,
glisser-déposer pour déplacer une fiche avec mise à jour de l'index), la recherche FTS5 sur titre/contenu/champs
avec extraits surlignés et classement, les tags hiérarchiques (#a/b) avec un arbre, la palette de commandes
Ctrl+K (ouvrir une fiche, créer « X » si absente, actions), les onglets multiples sur desktop et la navigation
par onglets en bas sur Android. Ajoute un générateur de coffre de test (2 000 fiches) et un benchmark
qui vérifie : recherche < 100 ms.
```

### Lot 5 — Graphe
**Durée** : 2 semaines
**Tâches**
- [ ] Construire le graphe (nœuds = fiches, arêtes = liens + relations) depuis l'index.
- [ ] Simulation physique (forces) dans un isolate, rendu avec CustomPainter.
- [ ] Graphe global + graphe local (profondeur 1 à 3) depuis une fiche.
- [ ] Couleur par type, style par type de relation, légende.
- [ ] Filtres (type, tag, relation), recherche d'un nœud, zoom, déplacement, clic pour ouvrir la fiche.
- [ ] Mode économe sur mobile : graphe local par défaut, limite de nœuds affichés.

**Critère de réception** : 2 000 nœuds affichés à 30 images/s ou plus sur un PC milieu de gamme.

**Prompt**
```text
Lot 5 — Graphe. Crée la feature graphe : construction du graphe depuis Drift (nœuds = entites ;
arêtes = liens + relations, typées), simulation physique (répulsion, ressorts, gravité centrale,
amortissement) calculée dans un isolate et envoyée par lots au thread UI, rendu CustomPainter avec
culling hors écran. Vue globale et vue locale (profondeur 1–3), couleurs par type (tokens du thème),
style par type de relation, légende, filtres (type/tag/relation), recherche d'un nœud, zoom/pan,
clic pour ouvrir la fiche. Sur Android : vue locale par défaut et plafond de nœuds configurable.
Benchmark : 2 000 nœuds à 30 images/s ou plus.
```

### Lot 6 — Import, export, sauvegardes
**Durée** : 1,5 semaine
**Tâches**
- [ ] Import d'un coffre Obsidian : détection des types (dossier ou front-matter), attribution des ULID, liens conservés.
- [ ] Réindexation complète et incrémentale (`hash_contenu`) + watcher des modifications externes.
- [ ] Export ZIP du coffre ; export d'une fiche en PDF.
- [ ] Sauvegardes automatiques horodatées (les 10 dernières) et restauration.

**Critère de réception** : un vrai coffre Obsidian est importé sans perte de liens.

**Prompt**
```text
Lot 6 — Import, export, sauvegardes. Implémente : l'import d'un coffre Obsidian (déduction du type
depuis le dossier ou le front-matter, sinon « note » ; ajout d'un id ULID dans le front-matter sans
toucher au reste ; conservation de tous les wikilinks), la réindexation complète et incrémentale
basée sur hash_contenu, le watcher qui réindexe les fichiers modifiés hors de l'appli, l'export ZIP
du coffre, l'export PDF d'une fiche, les sauvegardes automatiques horodatées (10 conservées)
dans .univers/sauvegardes/ avec un écran de restauration. Tests sur un coffre Obsidian réel de démonstration.
```

### Lot 7 — Finition et livraison
**Durée** : 1 semaine
**Tâches**
- [ ] Passe sur les performances : démarrage, mémoire, taille des binaires.
- [ ] Accessibilité : contraste AA, taille de police, navigation au clavier.
- [ ] Écran des paramètres complet (thème, langue, police, sauvegardes, types personnalisés).
- [ ] Coffre d'exemple livré avec l'appli (un mini-univers original, entièrement guidé).
- [ ] Installateurs : Windows (MSIX ou EXE), Linux (AppImage), macOS (DMG), Android (APK).
- [ ] README, guide de démarrage en français, choix de la licence open source.

**Critère de réception** : toutes les [[08 - Exigences non fonctionnelles|exigences non fonctionnelles]] sont tenues et les installateurs sont publiés.

**Prompt**
```text
Lot 7 — Finition et livraison. Mesure et optimise : démarrage à froid (< 2 s desktop 4 Go,
< 3 s Android d'entrée de gamme), mémoire (< 250 Mo avec 2 000 fiches), taille (< 40 Mo desktop,
< 30 Mo APK). Vérifie l'accessibilité (contraste AA, police réglable, clavier). Finalise l'écran
Paramètres. Crée un coffre d'exemple original (un mini-univers d'une quinzaine de fiches liées,
d'inspiration ouest-africaine) livré avec l'appli. Prépare les installateurs (MSIX/EXE, AppImage,
DMG, APK) dans la CI, rédige README.md et GUIDE.md en français. Termine par un tableau qui
vérifie chaque exigence non fonctionnelle.
```

---

## 4. Suivi

| Lot | Statut | Début | Fin |
| --- | --- | --- | --- |
| 0 — Socle | À faire | | |
| 1 — Coffres | À faire | | |
| 2 — Fiches et modèles | À faire | | |
| 3 — Éditeur et liens | À faire | | |
| 4 — Recherche et navigation | À faire | | |
| 5 — Graphe | À faire | | |
| 6 — Import, export, sauvegardes | À faire | | |
| 7 — Finition et livraison | À faire | | |
