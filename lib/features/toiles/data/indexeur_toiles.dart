import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/data/index/flux_index.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/toiles/data/serialiseur_toile.dart';
import 'package:projet_univers/features/toiles/data/toile_repository.dart';
import 'package:projet_univers/features/toiles/domain/donnees_carte_fiche.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/generation_toile.dart';
import 'package:projet_univers/features/toiles/domain/resume_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';

/// Bilan d'une synchronisation des toiles.
typedef BilanToiles = ({
  int indexees,
  int inchangees,
  int retirees,
  int illisibles,
});

/// Met à jour les tables `toiles` et `toile_elements` à partir des
/// fichiers `.canvas` (l'index reste un cache reconstructible).
class IndexeurToiles {
  const new(this.index);

  final IndexCoffre index;

  /// Indexe (ou réindexe) la toile [chemin], en UNE transaction.
  Future<void> indexer(
    String chemin,
    Toile toile, {
    required String texte,
    DateTime? modifieLe,
    bool resoudre = true,
  }) async {
    await index.transaction(() async {
      final ToileIndexee? existante = await _parChemin(chemin);
      final int id;
      final ToilesCompanion ligne = ToilesCompanion(
        titre: Value<String>(Toile.titreDe(chemin)),
        chemin: Value<String>(chemin),
        modifieLe: Value<DateTime>((modifieLe ?? DateTime.now()).toUtc()),
        hashContenu: Value<String>(IndexeurFiches.empreinte(texte)),
      );
      if (existante == null) {
        id = await index.into(index.toiles).insert(ligne);
      } else {
        id = existante.id;
        await (index.update(
          index.toiles,
        )..where(($ToilesTable t) => t.id.equals(id))).write(ligne);
        await (index.delete(
          index.toileElements,
        )..where(($ToileElementsTable t) => t.toileId.equals(id))).go();
      }
      // Recherche plein texte : la toile, sous l'id « toile:<chemin> ».
      await index.customStatement(
        'DELETE FROM ${IndexCoffre.tableRecherche} WHERE entite_id = ?',
        <Object?>[idRecherche(chemin)],
      );
      await index.customStatement(
        'INSERT INTO ${IndexCoffre.tableRecherche} '
        '(entite_id, titre, contenu, champs) VALUES (?, ?, ?, ?)',
        <Object?>[
          idRecherche(chemin),
          Toile.titreDe(chemin),
          texteRecherche(toile),
          '',
        ],
      );
      await index.batch((Batch b) {
        b.insertAll(index.toileElements, <ToileElementsCompanion>[
          for (final ElementToile e in toile.elements)
            if (_fichierDe(e) case final String fichier)
              ToileElementsCompanion.insert(
                toileId: id,
                elementId: e.id,
                type: e.codeType,
                fichier: Value<String?>(fichier),
                entiteIdDeclare: Value<String?>(switch (e) {
                  ElementFichier(:final String? entiteId) => entiteId,
                  _ => null,
                }),
              ),
        ], mode: InsertMode.insertOrIgnore);
      });
    });
    if (resoudre) await resoudreFiches();
  }

  /// Préfixe des toiles dans la table de recherche (les fiches y sont
  /// sous leur ULID, sans préfixe).
  static const String prefixeRecherche = 'toile:';

  static String idRecherche(String chemin) => '$prefixeRecherche$chemin';

  /// Texte cherchable d'une toile : cartes texte, noms des groupes,
  /// liens web.
  static String texteRecherche(Toile t) => <String>[
    for (final ElementToile e in t.elements)
      switch (e) {
        ElementTexte(:final String texte) => texte,
        ElementGroupe(:final String? libelle) => libelle ?? '',
        ElementLien(:final String url) => url,
        _ => '',
      },
  ].where((String x) => x.trim().isNotEmpty).join('\n');

  static String? _fichierDe(ElementToile e) => switch (e) {
    ElementFichier(:final String fichier) => fichier,
    ElementImage(:final String fichier) => fichier,
    _ => null,
  };

  Future<ToileIndexee?> _parChemin(String chemin) => (index.select(
    index.toiles,
  )..where(($ToilesTable t) => t.chemin.equals(chemin))).getSingleOrNull();

  /// Retire la toile [chemin] de l'index (ses éléments suivent).
  Future<void> retirer(String chemin) async {
    await (index.delete(
      index.toiles,
    )..where(($ToilesTable t) => t.chemin.equals(chemin))).go();
    await index.customStatement(
      'DELETE FROM ${IndexCoffre.tableRecherche} WHERE entite_id = ?',
      <Object?>[idRecherche(chemin)],
    );
  }

  /// Relie chaque carte à sa fiche : par le chemin écrit dans la toile
  /// (insensible à la casse, comme Obsidian), sinon par l'id déclaré
  /// (`univers_entite_id`), sinon aucune.
  ///
  /// Seules les lignes dont la fiche change sont réécrites ; la
  /// comparaison sans casse passe par `idx_entites_chemin`.
  Future<void> resoudreFiches() => index.customStatement('''
    WITH resolus AS MATERIALIZED (
      SELECT te.rowid AS ligne, COALESCE(
        (SELECT e.id FROM entites e
          WHERE e.chemin = te.fichier COLLATE NOCASE),
        (SELECT e.id FROM entites e WHERE e.id = te.entite_id_declare)
      ) AS id, te.entite_id AS avant
      FROM toile_elements te
    )
    UPDATE toile_elements SET entite_id = r.id
    FROM resolus r
    WHERE toile_elements.rowid = r.ligne AND r.avant IS NOT r.id''');

  /// Met l'index en accord avec les `.canvas` du coffre (empreintes).
  Future<BilanToiles> synchroniser(ToileRepository depot) async {
    final Map<String, ToileIndexee> connues = <String, ToileIndexee>{
      for (final ToileIndexee t in await index.select(index.toiles).get())
        t.chemin: t,
    };
    final List<String> chemins = depot.lister();
    final BilanToiles bilan = await _synchroniser(depot, chemins, connues);
    int retirees = 0;
    for (final String c in connues.keys.toSet().difference(chemins.toSet())) {
      await retirer(c);
      retirees++;
    }
    await resoudreFiches();
    return (
      indexees: bilan.indexees,
      inchangees: bilan.inchangees,
      retirees: bilan.retirees + retirees,
      illisibles: bilan.illisibles,
    );
  }

  /// Réindexe seulement les toiles [chemins] (modifications externes) :
  /// relues si leur empreinte a changé, retirées si elles ont disparu.
  Future<BilanToiles> synchroniserChemins(
    ToileRepository depot,
    Iterable<String> chemins,
  ) async {
    final Set<String> uniques = chemins.toSet();
    final Map<String, ToileIndexee> connues = <String, ToileIndexee>{
      for (final ToileIndexee t in await (index.select(
        index.toiles,
      )..where(($ToilesTable t) => t.chemin.isIn(uniques))).get())
        t.chemin: t,
    };
    final BilanToiles b = await _synchroniser(depot, uniques, connues);
    await resoudreFiches();
    return b;
  }

  Future<BilanToiles> _synchroniser(
    ToileRepository depot,
    Iterable<String> chemins,
    Map<String, ToileIndexee> connues,
  ) async {
    int indexees = 0;
    int inchangees = 0;
    int retirees = 0;
    int illisibles = 0;
    for (final String chemin in chemins) {
      final File f = File(depot.absolu(chemin));
      if (!f.existsSync()) {
        if (connues.containsKey(chemin)) {
          await retirer(chemin);
          retirees++;
        }
        continue;
      }
      final String texte;
      try {
        texte = await f.readAsString();
      } on FileSystemException {
        illisibles++;
        continue;
      } on FormatException {
        illisibles++;
        continue;
      }
      if (connues[chemin]?.hashContenu == IndexeurFiches.empreinte(texte)) {
        inchangees++;
        continue;
      }
      switch (SerialiseurToile.lire(texte, chemin: chemin)) {
        case Succes<Toile>(:final Toile valeur):
          await indexer(
            chemin,
            valeur,
            texte: texte,
            modifieLe: f.lastModifiedSync(),
            resoudre: false,
          );
          indexees++;
        case Echec<Toile>():
          // Toile en cours d'écriture ailleurs : la version indexée reste.
          illisibles++;
      }
    }
    return (
      indexees: indexees,
      inchangees: inchangees,
      retirees: retirees,
      illisibles: illisibles,
    );
  }

  /// Toutes les toiles indexées, triées par titre, avec le nombre de
  /// cartes reliées à une fiche, en direct.
  Stream<List<ResumeToile>> toiles() => index
      .customSelect(
        'SELECT t.titre, t.chemin, t.modifie_le, '
        '(SELECT COUNT(*) FROM toile_elements e '
        'WHERE e.toile_id = t.id AND e.entite_id IS NOT NULL) AS cartes '
        'FROM toiles t ORDER BY t.titre COLLATE NOCASE',
        readsFrom: <ResultSetImplementation<HasResultSet, dynamic>>{
          index.toiles,
          index.toileElements,
        },
      )
      .map(
        (QueryRow r) => ResumeToile(
          titre: r.read<String>('titre'),
          chemin: r.read<String>('chemin'),
          modifieLe: r.read<DateTime>('modifie_le'),
          cartesFiches: r.read<int>('cartes'),
        ),
      )
      .watch()
      .sansPause();

  /// Toiles où figure la fiche [entiteId] (rétroliens), en direct.
  Stream<List<ResumeToile>> toilesDeFiche(String entiteId) => index
      .customSelect(
        'SELECT DISTINCT t.titre, t.chemin, t.modifie_le FROM toiles t '
        'JOIN toile_elements e ON e.toile_id = t.id '
        'WHERE e.entite_id = ? ORDER BY t.titre COLLATE NOCASE',
        variables: <Variable<Object>>[Variable<String>(entiteId)],
        readsFrom: <ResultSetImplementation<HasResultSet, dynamic>>{
          index.toiles,
          index.toileElements,
        },
      )
      .map(
        (QueryRow r) => ResumeToile(
          titre: r.read<String>('titre'),
          chemin: r.read<String>('chemin'),
          modifieLe: r.read<DateTime>('modifie_le'),
        ),
      )
      .watch()
      .sansPause();

  /// Données de toutes les fiches, pour leurs cartes, en direct.
  Stream<List<DonneesCarteFiche>> donneesFiches() => index
      .customSelect(
        'SELECT id, type, titre, chemin, champs FROM entites',
        readsFrom: <ResultSetImplementation<HasResultSet, dynamic>>{
          index.entites,
        },
      )
      .map((QueryRow r) {
        Map<String, Object?> champs = const <String, Object?>{};
        try {
          final Object? j = jsonDecode(r.read<String>('champs'));
          if (j is Map<String, Object?>) champs = j;
        } on FormatException {
          // Champs illisibles : la carte n'affiche que le titre.
        }
        return DonneesCarteFiche(
          id: r.read<String>('id'),
          type: r.read<String>('type'),
          titre: r.read<String>('titre'),
          chemin: r.read<String>('chemin'),
          champs: champs,
        );
      })
      .watch()
      .sansPause();

  /// Relations de l'index entre deux fiches existantes.
  Future<List<RelationEntreFiches>> relationsResolues() => index
      .customSelect(
        'SELECT source_id, cible_id, type_relation FROM relations '
        'WHERE cible_id IS NOT NULL',
        readsFrom: <ResultSetImplementation<HasResultSet, dynamic>>{
          index.relations,
        },
      )
      .map(
        (QueryRow r) => (
          source: r.read<String>('source_id'),
          cible: r.read<String>('cible_id'),
          type: r.read<String>('type_relation'),
        ),
      )
      .get();

  /// Vide les tables des toiles (reconstruction complète de l'index).
  Future<void> vider() => index.transaction(() async {
    await index.delete(index.toileElements).go();
    await index.delete(index.toiles).go();
    await index.customStatement(
      'DELETE FROM ${IndexCoffre.tableRecherche} WHERE entite_id LIKE ?',
      <Object?>['$prefixeRecherche%'],
    );
  });
}
