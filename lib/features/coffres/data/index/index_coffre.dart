import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:projet_univers/core/domain/relations_natives.dart';
import 'package:projet_univers/features/coffres/data/index/tables_index.dart';

part 'index_coffre.g.dart';

/// Index SQLite d'un coffre (`.univers/index.sqlite`).
///
/// ## Migrations versionnées
/// - [schemaVersion] est la version courante du schéma ;
/// - chaque montée de version N-1 → N est écrite dans [_migrerVers] ;
/// - une base créée par une version PLUS RÉCENTE de l'appli lève
///   [IndexTropRecent] : comme l'index est reconstructible, le service
///   la supprime et en recrée une (voir `CoffreService`).
@DriftDatabase(
  tables: <Type>[
    Entites,
    AliasEntites,
    Liens,
    TypesRelation,
    Relations,
    Tags,
    EntiteTags,
    Toiles,
    ToileElements,
    EvenementsDates,
  ],
)
class IndexCoffre extends _$IndexCoffre {
  new(super.e);

  /// Index stocké dans [fichier]. Les requêtes s'exécutent dans un
  /// isolate dédié : l'interface ne se bloque jamais sur SQLite.
  factory fichier(File fichier) =>
      IndexCoffre(NativeDatabase.createInBackground(fichier));

  /// Index en mémoire, pour les tests.
  factory memoire() => IndexCoffre(NativeDatabase.memory());

  /// Nom de la table virtuelle FTS5 de recherche plein texte.
  static const String tableRecherche = 'recherche';

  /// Catalogue initial des types de relation (code, libellé, inverse).
  static const List<(String, String, String)> typesRelationInitiaux =
      relationsNatives;

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await _creerIndexSecondaires();
      await _creerRecherche();
      await _insererTypesRelationInitiaux();
    },
    onUpgrade: (Migrator m, int de, int vers) async {
      if (de > vers) {
        throw IndexTropRecent(versionIndex: de, versionAppli: vers);
      }
      // Une étape par version, dans l'ordre : jamais de saut.
      for (int cible = de + 1; cible <= vers; cible++) {
        await _migrerVers(m, cible);
      }
    },
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      // Journal WAL : lectures pendant les écritures, moins de fsync.
      await customStatement('PRAGMA journal_mode = WAL');
    },
  );

  /// Étape de migration vers la version [cible].
  Future<void> _migrerVers(Migrator m, int cible) async => switch (cible) {
    // v2 (V2, lot 1) : toiles.
    2 => await _creerTablesToiles(m),
    // v3 (V2, lot 5) : dates des fiches (calendriers). Remplie à la
    // synchronisation suivante, à partir des champs déjà indexés.
    3 => await _creerTableDates(m),
    // v4 (V3, lot 1) : chemins et titres comparés sans casse (résolution
    // des toiles, tri des fiches).
    4 => await _creerIndexSansCasse(),
    _ => throw StateError('Migration vers la version $cible non écrite.'),
  };

  Future<void> _creerTablesToiles(Migrator m) async {
    await m.createTable(toiles);
    await m.createTable(toileElements);
    await customStatement(_indexToileElements);
  }

  Future<void> _creerTableDates(Migrator m) async {
    await m.createTable(evenementsDates);
    await customStatement(_indexDates);
  }

  Future<void> _creerIndexSansCasse() async {
    for (final String sql in _indexSansCasse) {
      await customStatement(sql);
    }
  }

  static const String _indexChemin =
      'CREATE INDEX IF NOT EXISTS idx_entites_chemin '
      'ON entites (chemin COLLATE NOCASE)';
  static const String _indexTitre =
      'CREATE INDEX IF NOT EXISTS idx_entites_titre '
      'ON entites (titre COLLATE NOCASE)';
  static const List<String> _indexSansCasse = <String>[
    _indexChemin,
    _indexTitre,
  ];

  static const String _indexDates =
      'CREATE INDEX idx_evenements_dates_debut ON evenements_dates '
      '(debut_abs, fin_abs)';

  static const String _indexToileElements =
      'CREATE INDEX idx_toile_elements_entite ON toile_elements (entite_id)';

  Future<void> _creerIndexSecondaires() async {
    const List<String> instructions = <String>[
      'CREATE INDEX idx_entites_type ON entites (type)',
      'CREATE INDEX idx_alias_alias ON alias (alias COLLATE NOCASE)',
      'CREATE INDEX idx_liens_cible_id ON liens (cible_id)',
      'CREATE INDEX idx_liens_texte ON liens (cible_texte COLLATE NOCASE)',
      'CREATE INDEX idx_relations_source ON relations (source_id)',
      'CREATE INDEX idx_relations_cible ON relations (cible_id)',
      'CREATE INDEX idx_entite_tags_tag ON entite_tags (tag_id)',
      _indexToileElements,
      _indexDates,
      ..._indexSansCasse,
    ];
    for (final String sql in instructions) {
      await customStatement(sql);
    }
  }

  /// Table FTS5. `entite_id` n'est pas indexé : il sert à relier un
  /// résultat à sa fiche. `remove_diacritics 2` : « evenement » trouve
  /// « Événement ».
  Future<void> _creerRecherche() => customStatement(
    'CREATE VIRTUAL TABLE $tableRecherche USING fts5( '
    'entite_id UNINDEXED, titre, contenu, champs, '
    "tokenize = 'unicode61 remove_diacritics 2')",
  );

  Future<void> _insererTypesRelationInitiaux() => batch((Batch b) {
    b.insertAll(typesRelation, <TypesRelationCompanion>[
      for (final (String code, String libelle, String inverse)
          in typesRelationInitiaux)
        TypesRelationCompanion.insert(
          code: code,
          libelle: libelle,
          inverse: Value<String?>(inverse),
        ),
    ]);
  });

  /// Force l'ouverture (et donc la création ou la migration) de la base.
  ///
  /// Drift ouvre la base paresseusement ; on veut connaître une erreur
  /// d'ouverture tout de suite, pas à la première requête.
  Future<void> verifierOuverture() async {
    await customSelect('SELECT 1').get();
  }
}

/// La base a été créée par une version plus récente de l'appli.
class IndexTropRecent implements Exception {
  const new({required this.versionIndex, required this.versionAppli});

  final int versionIndex;
  final int versionAppli;

  @override
  String toString() =>
      'IndexTropRecent(index v$versionIndex, appli v$versionAppli)';
}
