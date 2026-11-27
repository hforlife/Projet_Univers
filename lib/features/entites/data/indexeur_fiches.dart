import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/serialiseur_fiche.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';

/// Bilan d'une synchronisation fichiers → index.
typedef BilanSynchronisation = ({
  int indexees,
  int inchangees,
  int retirees,
  int sansIdentifiant,
  int illisibles,
});

/// Met à jour l'index Drift à partir des fiches (tables `entites`,
/// `alias`, `tags`, `entite_tags` et `recherche`).
///
/// Chaque fiche est indexée dans UNE transaction : l'index n'est jamais
/// à moitié à jour pour une fiche.
class IndexeurFiches {
  const new(this.index, this.registre);

  final IndexCoffre index;
  final RegistreTypes registre;

  /// Clés du front-matter qui ont leur propre colonne ou table.
  static const Set<String> _horsChamps = <String>{
    ClesFiche.id,
    ClesFiche.type,
    ClesFiche.titre,
  };

  /// Empreinte d'un texte de fiche (réindexation incrémentale).
  static String empreinte(String texte) =>
      sha256.convert(utf8.encode(texte)).toString();

  /// Indexe (ou réindexe) [entite]. Sans effet si elle n'a pas d'id.
  Future<void> indexer(
    Entite entite, {
    required String texte,
    DateTime? modifieLe,
  }) async {
    final String? id = entite.id;
    final String? chemin = entite.chemin;
    if (id == null || chemin == null) return;
    final DateTime maintenant = (modifieLe ?? DateTime.now()).toUtc();
    final String type = registre
        .typePourFiche(code: entite.codeType, cheminRelatif: chemin)
        .code;
    final Map<String, Object?> champs = <String, Object?>{
      for (final MapEntry<String, Object?> e in entite.donnees.entries)
        if (!_horsChamps.contains(e.key)) e.key: e.value,
    };
    final String champsJson = jsonEncode(champs);

    await index.transaction(() async {
      // Une autre fiche indexée au même chemin (id modifié à la main) :
      // on la remplace.
      await (index.delete(index.entites)..where(
            ($EntitesTable t) =>
                t.chemin.equals(chemin) & t.id.equals(id).not(),
          ))
          .go();

      final EntiteIndexee? existante = await (index.select(
        index.entites,
      )..where(($EntitesTable t) => t.id.equals(id))).getSingleOrNull();

      await index
          .into(index.entites)
          .insertOnConflictUpdate(
            EntitesCompanion.insert(
              id: id,
              type: type,
              titre: entite.titre,
              chemin: chemin,
              champs: Value<String>(champsJson),
              creeLe: existante?.creeLe ?? maintenant,
              modifieLe: maintenant,
              hashContenu: empreinte(texte),
            ),
          );

      await (index.delete(
        index.aliasEntites,
      )..where(($AliasEntitesTable t) => t.entiteId.equals(id))).go();
      await index.batch((Batch b) {
        b.insertAll(index.aliasEntites, <AliasEntitesCompanion>[
          for (final String a in entite.alias)
            AliasEntitesCompanion.insert(entiteId: id, alias: a),
        ], mode: InsertMode.insertOrIgnore);
      });

      await (index.delete(
        index.entiteTags,
      )..where(($EntiteTagsTable t) => t.entiteId.equals(id))).go();
      for (final String tag in entite.tags) {
        await index
            .into(index.tags)
            .insert(
              TagsCompanion.insert(chemin: tag),
              mode: InsertMode.insertOrIgnore,
            );
        final TagIndexe ligne = await (index.select(
          index.tags,
        )..where(($TagsTable t) => t.chemin.equals(tag))).getSingle();
        await index
            .into(index.entiteTags)
            .insert(
              EntiteTagsCompanion.insert(entiteId: id, tagId: ligne.id),
              mode: InsertMode.insertOrIgnore,
            );
      }

      await index.customStatement(
        'DELETE FROM ${IndexCoffre.tableRecherche} WHERE entite_id = ?',
        <Object?>[id],
      );
      await index.customStatement(
        'INSERT INTO ${IndexCoffre.tableRecherche} '
        '(entite_id, titre, contenu, champs) VALUES (?, ?, ?, ?)',
        <Object?>[id, entite.titre, entite.corps, _texteChamps(champs)],
      );
      await _nettoyerTags();
    });
  }

  /// Retire une fiche de l'index (les alias et tags suivent en cascade).
  Future<void> retirer(String id) => index.transaction(() async {
    await (index.delete(
      index.entites,
    )..where(($EntitesTable t) => t.id.equals(id))).go();
    await index.customStatement(
      'DELETE FROM ${IndexCoffre.tableRecherche} WHERE entite_id = ?',
      <Object?>[id],
    );
    await _nettoyerTags();
  });

  /// Met l'index en accord avec les fichiers du coffre : fiches nouvelles
  /// ou modifiées (empreinte différente) réindexées, fiches disparues
  /// retirées. Les fiches sans `id:` (Obsidian) sont comptées mais pas
  /// indexées : l'import du lot 6 leur attribuera un identifiant.
  Future<BilanSynchronisation> synchroniser(EntiteRepository depot) async {
    final List<EntiteIndexee> lignes = await index.select(index.entites).get();
    final Map<String, EntiteIndexee> parChemin = <String, EntiteIndexee>{
      for (final EntiteIndexee l in lignes) l.chemin: l,
    };
    final Set<String> vues = <String>{};
    int indexees = 0;
    int inchangees = 0;
    int sansId = 0;
    int illisibles = 0;

    for (final String chemin in depot.listerFiches()) {
      final String texte;
      try {
        texte = await File(depot.absolu(chemin)).readAsString();
      } on FileSystemException {
        illisibles++;
        continue;
      } on FormatException {
        illisibles++; // Fichier non UTF-8.
        continue;
      }
      final EntiteIndexee? ligne = parChemin[chemin];
      if (ligne != null && ligne.hashContenu == empreinte(texte)) {
        vues.add(ligne.id);
        inchangees++;
        continue;
      }
      switch (SerialiseurFiche.lire(texte, chemin: chemin)) {
        case Succes<Entite>(valeur: final Entite e) when e.id != null:
          await indexer(
            e,
            texte: texte,
            modifieLe: File(depot.absolu(chemin)).lastModifiedSync(),
          );
          vues.add(e.id!);
          indexees++;
        case Succes<Entite>():
          sansId++;
        case Echec<Entite>():
          illisibles++;
      }
    }

    int retirees = 0;
    for (final EntiteIndexee l in lignes) {
      if (!vues.contains(l.id)) {
        await retirer(l.id);
        retirees++;
      }
    }
    return (
      indexees: indexees,
      inchangees: inchangees,
      retirees: retirees,
      sansIdentifiant: sansId,
      illisibles: illisibles,
    );
  }

  /// Supprime les tags qui ne sont plus utilisés par aucune fiche.
  Future<void> _nettoyerTags() => index.customStatement(
    'DELETE FROM tags WHERE id NOT IN (SELECT tag_id FROM entite_tags)',
  );

  /// Valeurs des champs en texte, pour la recherche plein texte.
  static String _texteChamps(Map<String, Object?> champs) {
    final StringBuffer b = StringBuffer();
    void ajouter(Object? v) {
      switch (v) {
        case final Map<String, Object?> m:
          m.values.forEach(ajouter);
        case final List<Object?> l:
          l.forEach(ajouter);
        case null:
          break;
        default:
          b
            ..write(v)
            ..write(' ');
      }
    }

    ajouter(champs);
    return b.toString().trim();
  }
}
