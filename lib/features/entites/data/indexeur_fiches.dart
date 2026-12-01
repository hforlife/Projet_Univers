import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/serialiseur_fiche.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/relation.dart';

/// Fiche à indexer : son contenu lu et le texte exact du fichier.
typedef FicheAIndexer = ({Entite entite, String texte, DateTime? modifieLe});

/// Résultat de la lecture des fichiers d'un coffre ([lireFiches]).
typedef LectureFiches = ({
  List<FicheAIndexer> aIndexer,
  List<String> inchangees,
  int sansId,
  int illisibles,
});

/// Lit les fiches [chemins] (relatifs à [racine]) : celles dont
/// l'empreinte diffère de [empreintes] sont analysées. Fonction pure,
/// exécutée dans un isolat pendant la synchronisation.
LectureFiches lireFiches(
  String racine,
  List<String> chemins,
  Map<String, String> empreintes,
) {
  final List<FicheAIndexer> aIndexer = <FicheAIndexer>[];
  final List<String> inchangees = <String>[];
  int sansId = 0;
  int illisibles = 0;
  for (final String chemin in chemins) {
    final File fichier = File(
      p.joinAll(<String>[racine, ...p.posix.split(chemin)]),
    );
    final String texte;
    try {
      texte = fichier.readAsStringSync();
    } on FileSystemException {
      illisibles++;
      continue;
    } on FormatException {
      illisibles++; // Fichier non UTF-8.
      continue;
    }
    if (empreintes[chemin] == IndexeurFiches.empreinte(texte)) {
      inchangees.add(chemin);
      continue;
    }
    switch (SerialiseurFiche.lire(texte, chemin: chemin)) {
      case Succes<Entite>(valeur: final Entite e) when e.id != null:
        aIndexer.add((
          entite: e,
          texte: texte,
          modifieLe: fichier.lastModifiedSync(),
        ));
      case Succes<Entite>():
        sansId++;
      case Echec<Entite>():
        illisibles++;
    }
  }
  return (
    aIndexer: aIndexer,
    inchangees: inchangees,
    sansId: sansId,
    illisibles: illisibles,
  );
}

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
  const new(
    this.index,
    this.registre, {
    this.calendriers = CatalogueCalendriers.defaut,
  });

  final IndexCoffre index;
  final RegistreTypes registre;

  /// Pour placer les dates des fiches sur l'axe des jours absolus
  /// (table `evenements_dates`).
  final CatalogueCalendriers calendriers;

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
    bool resoudre = true,
  }) => indexerLot(<FicheAIndexer>[
    (entite: entite, texte: texte, modifieLe: modifieLe),
  ], resoudre: resoudre);

  /// Indexe plusieurs fiches en UNE transaction, avec des requêtes
  /// groupées : quelques requêtes en tout au lieu de dizaines par fiche
  /// (renommage, synchronisation d'un gros coffre).
  Future<void> indexerLot(
    List<FicheAIndexer> lot, {
    bool resoudre = true,
  }) async {
    final List<_Ligne> lignes = <_Ligne>[
      for (final FicheAIndexer f in lot)
        if (_ligne(f) case final _Ligne l) l,
    ];
    if (lignes.isEmpty) return;

    await index.transaction(() async {
      // Par paquets : SQLite limite le nombre de paramètres d'une requête.
      for (final List<_Ligne> paquet in _paquets(lignes)) {
        final List<String> pIds = <String>[for (final _Ligne l in paquet) l.id];
        final List<String> chemins = <String>[
          for (final _Ligne l in paquet) l.chemin,
        ];
        final Map<String, DateTime> creations = <String, DateTime>{
          for (final EntiteIndexee e in await (index.select(
            index.entites,
          )..where(($EntitesTable t) => t.id.isIn(pIds))).get())
            e.id: e.creeLe,
        };
        // Une autre fiche indexée au même chemin (id modifié à la main) :
        // elle est remplacée.
        await (index.delete(index.entites)..where(
              ($EntitesTable t) => t.chemin.isIn(chemins) & t.id.isNotIn(pIds),
            ))
            .go();
        await (index.delete(
          index.aliasEntites,
        )..where(($AliasEntitesTable t) => t.entiteId.isIn(pIds))).go();
        await (index.delete(
          index.entiteTags,
        )..where(($EntiteTagsTable t) => t.entiteId.isIn(pIds))).go();
        await (index.delete(
          index.liens,
        )..where(($LiensTable t) => t.sourceId.isIn(pIds))).go();
        await (index.delete(
          index.relations,
        )..where(($RelationsTable t) => t.sourceId.isIn(pIds))).go();
        await (index.delete(
          index.evenementsDates,
        )..where(($EvenementsDatesTable t) => t.entiteId.isIn(pIds))).go();
        await index.customStatement(
          'DELETE FROM ${IndexCoffre.tableRecherche} WHERE entite_id IN '
          '(${List<String>.filled(pIds.length, '?').join(', ')})',
          pIds,
        );

        final Set<String> tags = <String>{
          for (final _Ligne l in paquet) ...l.entite.tags,
        };
        await index.batch((Batch b) {
          b
            ..insertAllOnConflictUpdate(index.entites, <EntitesCompanion>[
              for (final _Ligne l in paquet)
                EntitesCompanion.insert(
                  id: l.id,
                  type: l.type,
                  titre: l.entite.titre,
                  chemin: l.chemin,
                  champs: Value<String>(jsonEncode(l.champs)),
                  creeLe: creations[l.id] ?? l.modifieLe,
                  modifieLe: l.modifieLe,
                  hashContenu: empreinte(l.texte),
                ),
            ])
            ..insertAll(index.aliasEntites, <AliasEntitesCompanion>[
              for (final _Ligne l in paquet)
                for (final String a in l.entite.alias)
                  AliasEntitesCompanion.insert(entiteId: l.id, alias: a),
            ], mode: InsertMode.insertOrIgnore)
            ..insertAll(index.tags, <TagsCompanion>[
              for (final String t in tags) TagsCompanion.insert(chemin: t),
            ], mode: InsertMode.insertOrIgnore)
            ..insertAll(index.liens, <LiensCompanion>[
              for (final _Ligne l in paquet)
                for (final LienTrouve lien in Wikilien.extraire(l.texte))
                  // Les pièces jointes (`![[carte.png]]`) ne sont pas des
                  // liens entre fiches.
                  if (lien.cible.isNotEmpty &&
                      !Wikilien.visePieceJointe(lien.cible))
                    LiensCompanion.insert(
                      sourceId: l.id,
                      cibleTexte: lien.cible,
                      position: lien.debut,
                    ),
            ], mode: InsertMode.insertOrReplace)
            ..insertAll(index.relations, <RelationsCompanion>[
              for (final _Ligne l in paquet)
                for (final (int i, RelationFiche r)
                    in l.entite.relations.indexed)
                  RelationsCompanion.insert(
                    id: '${l.id}/$i',
                    sourceId: l.id,
                    cibleTexte: Value<String?>(r.nomCible),
                    typeRelation: r.type,
                    libelle: Value<String?>(r.libelle),
                  ),
            ])
            ..insertAll(index.evenementsDates, <EvenementsDatesCompanion>[
              for (final _Ligne l in paquet) ..._lignesDates(l.id, l.champs),
            ]);
          for (final _Ligne l in paquet) {
            b.customStatement(
              'INSERT INTO ${IndexCoffre.tableRecherche} '
              '(entite_id, titre, contenu, champs) VALUES (?, ?, ?, ?)',
              <Object?>[l.id, l.entite.titre, l.entite.corps, l.texteChamps],
            );
          }
        });

        if (tags.isNotEmpty) {
          final Map<String, int> idsTags = <String, int>{
            for (final TagIndexe t in await (index.select(
              index.tags,
            )..where(($TagsTable t) => t.chemin.isIn(tags))).get())
              t.chemin: t.id,
          };
          await index.batch((Batch b) {
            b.insertAll(index.entiteTags, <EntiteTagsCompanion>[
              for (final _Ligne l in paquet)
                for (final String t in l.entite.tags.toSet())
                  EntiteTagsCompanion.insert(
                    entiteId: l.id,
                    tagId: idsTags[t]!,
                  ),
            ], mode: InsertMode.insertOrIgnore);
          });
        }
      }
      await _nettoyerTags();
    });
    if (resoudre) await resoudreCibles();
  }

  List<EvenementsDatesCompanion> _lignesDates(
    String id,
    Map<String, Object?> champs,
  ) => <EvenementsDatesCompanion>[
    for (final DateFiche d in calendriers.datesDe(champs))
      EvenementsDatesCompanion.insert(
        entiteId: id,
        champ: d.champ,
        calendrier: d.calendrier,
        debutAbs: d.debut,
        finAbs: d.fin,
        precision: d.precision.code,
      ),
  ];

  /// Recalcule toutes les dates à partir des champs déjà indexés (sans
  /// relire les fichiers) : après une modification des calendriers, ou
  /// la migration qui a créé la table.
  Future<int> recalculerDates() async {
    final List<QueryRow> lignes = await index
        .customSelect('SELECT id, champs FROM entites')
        .get();
    final List<EvenementsDatesCompanion> dates = <EvenementsDatesCompanion>[];
    for (final QueryRow l in lignes) {
      final Object? champs;
      try {
        champs = jsonDecode(l.read<String>('champs'));
      } on FormatException {
        continue;
      }
      if (champs is Map<String, Object?>) {
        dates.addAll(_lignesDates(l.read<String>('id'), champs));
      }
    }
    await index.transaction(() async {
      await index.delete(index.evenementsDates).go();
      await index.batch((Batch b) => b.insertAll(index.evenementsDates, dates));
    });
    return dates.length;
  }

  /// Taille des paquets (paramètres SQL par requête `IN (...)`).
  static const int _taillePaquet = 400;

  static Iterable<List<_Ligne>> _paquets(List<_Ligne> lignes) sync* {
    for (int i = 0; i < lignes.length; i += _taillePaquet) {
      yield lignes.sublist(
        i,
        i + _taillePaquet > lignes.length ? lignes.length : i + _taillePaquet,
      );
    }
  }

  _Ligne? _ligne(FicheAIndexer f) {
    final String? id = f.entite.id;
    final String? chemin = f.entite.chemin;
    if (id == null || chemin == null) return null;
    final Map<String, Object?> champs = <String, Object?>{
      for (final MapEntry<String, Object?> e in f.entite.donnees.entries)
        if (!_horsChamps.contains(e.key)) e.key: e.value,
    };
    return _Ligne(
      id: id,
      chemin: chemin,
      entite: f.entite,
      texte: f.texte,
      type: registre
          .typePourFiche(code: f.entite.codeType, cheminRelatif: chemin)
          .code,
      champs: champs,
      texteChamps: _texteChamps(champs),
      modifieLe: (f.modifieLe ?? DateTime.now()).toUtc(),
    );
  }

  /// Noms sous lesquels on peut viser chaque fiche, normalisés, vers son
  /// id. Priorité (comme Obsidian) : nom du fichier, puis titre, puis
  /// alias, puis chemin (`[[Lieux/Niani]]`, `[[Monde/Lieux/Niani]]`).
  Future<Map<String, String>> nomsDesFiches() async {
    final Map<String, String> noms = <String, String>{};
    final List<EntiteIndexee> fiches = await index.select(index.entites).get();
    // Chemins les plus longs d'abord : en cas d'ambiguïté sur un suffixe,
    // la fiche la moins profonde l'emporte (comme Obsidian).
    final List<EntiteIndexee> parProfondeur = <EntiteIndexee>[...fiches]
      ..sort(
        (EntiteIndexee a, EntiteIndexee b) => '/'
            .allMatches(b.chemin)
            .length
            .compareTo('/'.allMatches(a.chemin).length),
      );
    for (final EntiteIndexee f in parProfondeur) {
      for (final String cle in Wikilien.clesChemin(f.chemin)) {
        noms[cle] = f.id;
      }
    }
    for (final AliasIndexe a in await index.select(index.aliasEntites).get()) {
      noms[Wikilien.normaliser(a.alias)] = a.entiteId;
    }
    for (final EntiteIndexee f in fiches) {
      noms[Wikilien.normaliser(f.titre)] = f.id;
    }
    for (final EntiteIndexee f in fiches) {
      noms[Wikilien.normaliser(p.posix.basenameWithoutExtension(f.chemin))] =
          f.id;
    }
    return noms;
  }

  /// Recalcule la fiche visée par chaque lien et chaque relation : un lien
  /// cassé est réparé dès que sa cible existe, un lien vers une fiche
  /// renommée ou supprimée redevient cassé.
  Future<void> resoudreCibles() async {
    final Map<String, String> noms = await nomsDesFiches();
    final List<LienIndexe> liens = await index.select(index.liens).get();
    final List<RelationIndexee> relations = await index
        .select(index.relations)
        .get();
    // Une seule requête groupée (batch) : les mises à jour une par une
    // coûtaient un aller-retour vers l'isolate SQLite chacune.
    await index.batch((Batch b) {
      for (final LienIndexe l in liens) {
        final String? cible = noms[Wikilien.cleCible(l.cibleTexte)];
        if (cible != l.cibleId) {
          b.update(
            index.liens,
            LiensCompanion(cibleId: Value<String?>(cible)),
            where: ($LiensTable t) =>
                t.sourceId.equals(l.sourceId) & t.position.equals(l.position),
          );
        }
      }
      for (final RelationIndexee r in relations) {
        final String? texte = r.cibleTexte;
        final String? cible = texte == null
            ? null
            : noms[Wikilien.cleCible(texte)];
        if (cible != r.cibleId) {
          b.update(
            index.relations,
            RelationsCompanion(cibleId: Value<String?>(cible)),
            where: ($RelationsTable t) => t.id.equals(r.id),
          );
        }
      }
    });
  }

  /// Copie le catalogue des types de relation dans la table
  /// `types_relation` (natifs et personnalisés).
  Future<void> synchroniserTypesRelation(
    CatalogueRelations catalogue, {
    required String Function(TypeRelation type) libelle,
  }) => index.batch((Batch b) {
    b.insertAllOnConflictUpdate(index.typesRelation, <TypesRelationCompanion>[
      for (final TypeRelation t in catalogue.types)
        TypesRelationCompanion.insert(
          code: t.code,
          libelle: libelle(t),
          inverse: Value<String?>(t.inverse),
        ),
    ]);
  });

  /// Retire une fiche de l'index (les alias et tags suivent en cascade).
  /// Les liens et relations QUI POINTAIENT vers elle redeviennent
  /// cassés (clé étrangère `SET NULL`).
  Future<void> retirer(String id, {bool resoudre = true}) async {
    await index.transaction(() async {
      await (index.delete(
        index.entites,
      )..where(($EntitesTable t) => t.id.equals(id))).go();
      await index.customStatement(
        'DELETE FROM ${IndexCoffre.tableRecherche} WHERE entite_id = ?',
        <Object?>[id],
      );
      await _nettoyerTags();
    });
    // Une autre fiche portant le même nom peut reprendre les liens.
    if (resoudre) await resoudreCibles();
  }

  /// Met l'index en accord avec les fichiers du coffre : fiches nouvelles
  /// ou modifiées (empreinte différente) réindexées, fiches disparues
  /// retirées. Les fiches sans `id:` (Obsidian) sont comptées mais pas
  /// indexées : l’adoption (`AdoptionNotes`) leur attribue un
  /// identifiant.
  Future<BilanSynchronisation> synchroniser(EntiteRepository depot) async {
    final List<EntiteIndexee> lignes = await index.select(index.entites).get();
    final Map<String, EntiteIndexee> parChemin = <String, EntiteIndexee>{
      for (final EntiteIndexee l in lignes) l.chemin: l,
    };
    // Lecture, empreintes et analyse hors du fil de l'interface.
    final Map<String, String> empreintes = <String, String>{
      for (final EntiteIndexee l in lignes) l.chemin: l.hashContenu,
    };
    final String racine = depot.racine;
    final List<String> chemins = depot.listerFiches();
    final LectureFiches lu = await Isolate.run(
      () => lireFiches(racine, chemins, empreintes),
    );
    final List<FicheAIndexer> aIndexer = lu.aIndexer;
    final Set<String> vues = <String>{
      for (final String c in lu.inchangees) parChemin[c]!.id,
      for (final FicheAIndexer f in aIndexer) f.entite.id!,
    };
    final int indexees = aIndexer.length;
    final int inchangees = lu.inchangees.length;
    final int sansId = lu.sansId;
    final int illisibles = lu.illisibles;

    await indexerLot(aIndexer, resoudre: false);

    int retirees = 0;
    for (final EntiteIndexee l in lignes) {
      if (!vues.contains(l.id)) {
        await retirer(l.id, resoudre: false);
        retirees++;
      }
    }
    if (indexees > 0 || retirees > 0) await resoudreCibles();
    // Les calendriers ont pu changer hors de l'appli (config.json).
    await recalculerDates();
    return (
      indexees: indexees,
      inchangees: inchangees,
      retirees: retirees,
      sansIdentifiant: sansId,
      illisibles: illisibles,
    );
  }

  /// Réindexe seulement les fichiers [chemins] (relatifs) : ceux qui
  /// ont changé (empreinte) sont relus, ceux qui ont disparu sont
  /// retirés. Sert à la surveillance des modifications externes.
  Future<BilanSynchronisation> synchroniserChemins(
    EntiteRepository depot,
    Iterable<String> chemins,
  ) async {
    int indexees = 0;
    int inchangees = 0;
    int retirees = 0;
    int sansId = 0;
    int illisibles = 0;
    final List<FicheAIndexer> aIndexer = <FicheAIndexer>[];
    final Set<String> uniques = chemins.toSet();
    final Map<String, EntiteIndexee> parChemin = <String, EntiteIndexee>{
      for (final List<String> paquet in _paquetsTextes(uniques.toList()))
        for (final EntiteIndexee e in await (index.select(
          index.entites,
        )..where(($EntitesTable t) => t.chemin.isIn(paquet))).get())
          e.chemin: e,
    };

    for (final String chemin in uniques) {
      final File fichier = File(depot.absolu(chemin));
      final EntiteIndexee? ligne = parChemin[chemin];
      if (!fichier.existsSync()) {
        if (ligne != null) {
          await retirer(ligne.id, resoudre: false);
          retirees++;
        }
        continue;
      }
      final String texte;
      try {
        texte = await fichier.readAsString();
      } on FileSystemException {
        illisibles++;
        continue;
      } on FormatException {
        illisibles++;
        continue;
      }
      if (ligne != null && ligne.hashContenu == empreinte(texte)) {
        inchangees++;
        continue;
      }
      switch (SerialiseurFiche.lire(texte, chemin: chemin)) {
        case Succes<Entite>(valeur: final Entite e) when e.id != null:
          aIndexer.add((
            entite: e,
            texte: texte,
            modifieLe: fichier.lastModifiedSync(),
          ));
          indexees++;
        case Succes<Entite>():
          sansId++;
          if (ligne != null) {
            await retirer(ligne.id, resoudre: false);
            retirees++;
          }
        case Echec<Entite>():
          // YAML cassé pendant une saisie dans un autre éditeur : on garde
          // la dernière version indexée.
          illisibles++;
      }
    }
    await indexerLot(aIndexer, resoudre: false);
    if (indexees > 0 || retirees > 0) await resoudreCibles();
    return (
      indexees: indexees,
      inchangees: inchangees,
      retirees: retirees,
      sansIdentifiant: sansId,
      illisibles: illisibles,
    );
  }

  /// Réindexation COMPLÈTE : l'index des fiches est vidé puis reconstruit
  /// à partir des fichiers (index douteux, après une restauration…).
  Future<BilanSynchronisation> reconstruire(EntiteRepository depot) async {
    await index.transaction(() async {
      await index.delete(index.evenementsDates).go();
      await index.delete(index.relations).go();
      await index.delete(index.liens).go();
      await index.delete(index.entiteTags).go();
      await index.delete(index.aliasEntites).go();
      await index.delete(index.entites).go();
      await index.delete(index.tags).go();
      // Les toiles (« toile:… ») ont leurs propres lignes : gardées.
      await index.customStatement(
        'DELETE FROM ${IndexCoffre.tableRecherche} '
        "WHERE entite_id NOT LIKE 'toile:%'",
      );
    });
    return await synchroniser(depot);
  }

  static Iterable<List<String>> _paquetsTextes(List<String> valeurs) sync* {
    for (int i = 0; i < valeurs.length; i += _taillePaquet) {
      yield valeurs.sublist(
        i,
        i + _taillePaquet > valeurs.length ? valeurs.length : i + _taillePaquet,
      );
    }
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

class _Ligne {
  new({
    required this.id,
    required this.chemin,
    required this.entite,
    required this.texte,
    required this.type,
    required this.champs,
    required this.texteChamps,
    required this.modifieLe,
  });

  final String id;
  final String chemin;
  final Entite entite;
  final String texte;
  final String type;
  final Map<String, Object?> champs;
  final String texteChamps;
  final DateTime modifieLe;
}
