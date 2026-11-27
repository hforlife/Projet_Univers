import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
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
  ],
)
class IndexCoffre extends _$IndexCoffre {
  IndexCoffre(super.e);

  /// Index stocké dans [fichier]. Les requêtes s'exécutent dans un
  /// isolate dédié : l'interface ne se bloque jamais sur SQLite.
  factory IndexCoffre.fichier(File fichier) =>
      IndexCoffre(NativeDatabase.createInBackground(fichier));

  /// Index en mémoire, pour les tests.
  factory IndexCoffre.memoire() => IndexCoffre(NativeDatabase.memory());

  /// Nom de la table virtuelle FTS5 de recherche plein texte.
  static const String tableRecherche = 'recherche';

  /// Catalogue initial des types de relation (code, libellé, inverse).
  static const List<(String, String, String)> typesRelationInitiaux =
      <(String, String, String)>[
        ('parent_de', 'Parent de', 'enfant_de'),
        ('enfant_de', 'Enfant de', 'parent_de'),
        ('allie_de', 'Allié de', 'allie_de'),
        ('ennemi_de', 'Ennemi de', 'ennemi_de'),
        ('membre_de', 'Membre de', 'a_pour_membre'),
        ('a_pour_membre', 'A pour membre', 'membre_de'),
        ('situe_a', 'Situé à', 'contient'),
        ('contient', 'Contient', 'situe_a'),
        ('possede', 'Possède', 'possede_par'),
        ('possede_par', 'Possédé par', 'possede'),
        ('participe_a', 'Participe à', 'a_pour_participant'),
        ('a_pour_participant', 'A pour participant', 'participe_a'),
      ];

  @override
  int get schemaVersion => 1;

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
  ///
  /// Exemple pour une future v2 :
  /// `2 => await m.addColumn(entites, entites.nouvelleColonne),`
  Future<void> _migrerVers(Migrator m, int cible) async => switch (cible) {
    // Aucune migration : la v1 est la première version du schéma.
    _ => throw StateError('Migration vers la version $cible non écrite.'),
  };

  Future<void> _creerIndexSecondaires() async {
    const List<String> instructions = <String>[
      'CREATE INDEX idx_entites_type ON entites (type)',
      'CREATE INDEX idx_alias_alias ON alias (alias COLLATE NOCASE)',
      'CREATE INDEX idx_liens_cible_id ON liens (cible_id)',
      'CREATE INDEX idx_liens_texte ON liens (cible_texte COLLATE NOCASE)',
      'CREATE INDEX idx_relations_source ON relations (source_id)',
      'CREATE INDEX idx_relations_cible ON relations (cible_id)',
      'CREATE INDEX idx_entite_tags_tag ON entite_tags (tag_id)',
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
  const IndexTropRecent({
    required this.versionIndex,
    required this.versionAppli,
  });

  final int versionIndex;
  final int versionAppli;

  @override
  String toString() =>
      'IndexTropRecent(index v$versionIndex, appli v$versionAppli)';
}
