import 'package:drift/drift.dart';

// Tables de l'index du coffre (.univers/index.sqlite).
//
// RAPPEL : l'index n'est qu'un CACHE reconstructible à partir des fichiers
// .md. Il ne contient aucune donnée qui n'existe pas déjà dans le coffre.
//
// Les noms SQL suivent le schéma de référence (entites, alias, liens…).
// Les classes de lignes portent le suffixe « Indexe(e) » pour ne pas se
// confondre avec les entités du domaine (lot 2).

/// Une fiche indexée.
@DataClassName('EntiteIndexee')
class Entites extends Table {
  /// ULID de la fiche (champ `id:` du front-matter).
  TextColumn get id => text()();

  /// Code du type (`personnage`, `lieu`… ou type personnalisé).
  TextColumn get type => text()();

  TextColumn get titre => text()();

  /// Chemin relatif à la racine du coffre, séparateurs `/`.
  TextColumn get chemin => text().unique()();

  /// Champs du front-matter, en JSON.
  TextColumn get champs => text().withDefault(const Constant('{}'))();

  DateTimeColumn get creeLe => dateTime()();
  DateTimeColumn get modifieLe => dateTime()();

  /// Empreinte du fichier, pour la réindexation incrémentale (lot 6).
  TextColumn get hashContenu => text()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Alias d'une fiche (champ `alias:`).
@DataClassName('AliasIndexe')
class AliasEntites extends Table {
  TextColumn get entiteId =>
      text().references(Entites, #id, onDelete: KeyAction.cascade)();
  TextColumn get alias => text()();

  @override
  String get tableName => 'alias';

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{entiteId, alias};
}

/// Wikilinks `[[...]]` trouvés dans le texte d'une fiche.
@DataClassName('LienIndexe')
class Liens extends Table {
  @ReferenceName('liensSortants')
  TextColumn get sourceId =>
      text().references(Entites, #id, onDelete: KeyAction.cascade)();

  /// Fiche visée, `null` si elle n'existe pas (lien cassé).
  @ReferenceName('liensEntrants')
  TextColumn get cibleId =>
      text().nullable().references(Entites, #id, onDelete: KeyAction.setNull)();

  /// Texte du lien tel qu'écrit, sans les crochets.
  TextColumn get cibleTexte => text()();

  /// Position (décalage en caractères) dans le fichier source.
  IntColumn get position => integer()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{sourceId, position};
}

/// Catalogue des types de relation et de leurs inverses.
@DataClassName('TypeRelationIndexe')
class TypesRelation extends Table {
  TextColumn get code => text()();
  TextColumn get libelle => text()();

  /// Code de la relation inverse (`parent_de` ↔ `enfant_de`). Une
  /// relation symétrique est son propre inverse.
  TextColumn get inverse => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{code};
}

/// Relations typées (champ `relations:` du front-matter).
@DataClassName('RelationIndexee')
class Relations extends Table {
  TextColumn get id => text()();
  @ReferenceName('relationsSortantes')
  TextColumn get sourceId =>
      text().references(Entites, #id, onDelete: KeyAction.cascade)();

  /// Fiche visée, `null` si elle n'existe pas encore.
  @ReferenceName('relationsEntrantes')
  TextColumn get cibleId =>
      text().nullable().references(Entites, #id, onDelete: KeyAction.setNull)();

  /// Cible telle qu'écrite (`[[Roronoa Zoro]]`) : permet de résoudre la
  /// relation quand la fiche cible sera créée. Ajout au schéma de
  /// référence, sur le modèle de `liens.cible_texte`.
  TextColumn get cibleTexte => text().nullable()();

  /// Code du type ; pas de clé étrangère : une relation personnalisée
  /// peut ne pas (encore) figurer au catalogue.
  TextColumn get typeRelation => text()();

  TextColumn get libelle => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Tags hiérarchiques (`arc/elbaph`).
@DataClassName('TagIndexe')
class Tags extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get chemin => text().unique()();
}

/// Association fiche ↔ tag.
@DataClassName('EntiteTagIndexee')
class EntiteTags extends Table {
  TextColumn get entiteId =>
      text().references(Entites, #id, onDelete: KeyAction.cascade)();
  IntColumn get tagId =>
      integer().references(Tags, #id, onDelete: KeyAction.cascade)();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{entiteId, tagId};
}

/// Une toile (fichier `.canvas`) indexée — schéma v2.
@DataClassName('ToileIndexee')
class Toiles extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Nom du fichier, sans `.canvas`.
  TextColumn get titre => text()();

  /// Chemin relatif à la racine du coffre, séparateurs `/`.
  TextColumn get chemin => text().unique()();
  DateTimeColumn get modifieLe => dateTime()();

  /// Empreinte du fichier (réindexation incrémentale).
  TextColumn get hashContenu => text()();
}

/// Éléments d'une toile qui pointent vers un fichier (fiche, image) —
/// schéma v2.
@DataClassName('ElementToileIndexe')
class ToileElements extends Table {
  IntColumn get toileId =>
      integer().references(Toiles, #id, onDelete: KeyAction.cascade)();

  /// `id` du nœud dans le fichier `.canvas`.
  TextColumn get elementId => text()();

  /// Code JSON Canvas du nœud (`file`…).
  TextColumn get type => text()();

  /// Chemin du fichier visé, tel qu'écrit dans la toile.
  TextColumn get fichier => text().nullable()();

  /// `univers_entite_id` écrit dans la toile (sans contrainte : la fiche
  /// peut avoir disparu).
  TextColumn get entiteIdDeclare => text().nullable()();

  /// Fiche visée, retrouvée par son chemin puis par l'id déclaré ;
  /// `null` si aucune (fichier absent, note sans id…).
  @ReferenceName('elementsDeToiles')
  TextColumn get entiteId =>
      text().nullable().references(Entites, #id, onDelete: KeyAction.setNull)();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{toileId, elementId};
}

/// Dates des fiches sur l'axe des jours absolus — schéma v3.
///
/// Une ligne par champ de date valide (`date_debut`, `naissance`…), plus
/// la `periode` d'un événement (début → fin). Recalculée quand les
/// calendriers changent : les jours absolus en dépendent.
@DataClassName('DateIndexee')
class EvenementsDates extends Table {
  TextColumn get entiteId =>
      text().references(Entites, #id, onDelete: KeyAction.cascade)();

  /// Clé du champ dans le front-matter, ou `periode`.
  TextColumn get champ => text()();
  TextColumn get calendrier => text()();
  IntColumn get debutAbs => integer()();
  IntColumn get finAbs => integer()();

  /// Code de `PrecisionDate`.
  TextColumn get precision => text()();

  @override
  String get tableName => 'evenements_dates';

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{entiteId, champ};
}
