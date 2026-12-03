import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:projet_univers/core/domain/relations_natives.dart';
import 'package:projet_univers/core/erreurs/journal_erreurs.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/calendriers/application/calendriers_providers.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/application/surveillance_coffre.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/coffres/domain/config_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/manuscrit_service.dart';
import 'package:projet_univers/features/entites/application/renommage_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/data/requetes_liens.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/relation.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';
import 'package:projet_univers/features/espace/domain/vue_ensemble.dart';
import 'package:projet_univers/features/toiles/application/toiles_providers.dart';
import 'package:projet_univers/features/toiles/application/toiles_service.dart';
import 'package:projet_univers/features/toiles/domain/resume_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'entites_providers.g.dart';

/// Types de fiches du coffre ouvert (natifs + personnalisés).
@riverpod
RegistreTypes registreTypes(Ref ref) {
  final ConfigCoffre? config = ref.watch(
    coffreOuvertControleurProvider.select(
      (CoffreOuvert? o) => o?.coffre.config,
    ),
  );
  if (config == null) return RegistreTypes.natif();
  return RegistreTypes.depuisConfig(
    typesPersonnalises: config.typesPersonnalises,
    champsPersonnalises: config.champsPersonnalises,
  );
}

/// Service des fiches du coffre ouvert, `null` si aucun coffre n'est
/// ouvert.
@riverpod
EntiteService? entiteService(Ref ref) {
  final CoffreOuvert? ouvert = ref.watch(coffreOuvertControleurProvider);
  if (ouvert == null) return null;
  return EntiteService(
    depot: EntiteRepository(ouvert.coffre.racine),
    indexeur: IndexeurFiches(
      ouvert.index,
      ref.watch(registreTypesProvider),
      calendriers: ref.watch(catalogueCalendriersProvider),
    ),
    toiles: ref.watch(toilesServiceProvider),
  );
}

/// Synchronisation fichiers → index, une fois par ouverture de coffre :
/// les fiches écrites ou modifiées dans Obsidian apparaissent.
@riverpod
Future<BilanSynchronisation?> synchronisationFiches(Ref ref) async {
  final String? racine = ref.watch(
    coffreOuvertControleurProvider.select(
      (CoffreOuvert? o) => o?.coffre.racine,
    ),
  );
  if (racine == null) return null;
  final EntiteService? service = ref.read(entiteServiceProvider);
  if (service == null) return null;
  final Result<BilanSynchronisation> r = await service.synchroniser();
  // Les toiles après les fiches : leurs cartes se relient aux fiches.
  if (await service.toiles?.synchroniser() case Echec<Object?>(
    :final Failure failure,
  )) {
    JournalErreurs.consigner(failure);
  }
  try {
    await service.indexeur.synchroniserTypesRelation(
      ref.read(catalogueRelationsProvider),
      libelle: (TypeRelation t) =>
          t.libelle ??
          relationsNatives
              .firstWhere(((String, String, String) n) => n.$1 == t.code)
              .$2,
    );
  } on Object catch (erreur, pile) {
    JournalErreurs.consigner(
      EchecIndex(
        message: 'Catalogue des relations non copié dans l’index.',
        cause: erreur,
        pileAppels: pile,
      ),
    );
  }
  if (r case Echec<BilanSynchronisation>(:final Failure failure)) {
    JournalErreurs.consigner(failure);
  }
  return r.valeurOuNull;
}

/// Source des événements de fichiers ; `null` : surveillance du système
/// (remplacée dans les tests).
@Riverpod(keepAlive: true)
FabriqueSurveillance? fabriqueSurveillance(Ref ref) => null;

/// Modifications faites HORS de l'appli dans le coffre ouvert : chaque
/// lot est d'abord appliqué à l'index (fiches touchées réindexées), puis
/// émis (une fiche ouverte peut alors se recharger).
///
/// La surveillance tourne tant que quelqu'un écoute (l'espace de
/// travail).
@riverpod
Stream<LotChangements> changementsExternes(Ref ref) {
  final String? racine = ref.watch(
    coffreOuvertControleurProvider.select(
      (CoffreOuvert? o) => o?.coffre.racine,
    ),
  );
  final EntiteService? service = ref.watch(entiteServiceProvider);
  if (racine == null || service == null) {
    return const Stream<LotChangements>.empty();
  }
  final SurveillanceCoffre surveillance = SurveillanceCoffre(
    racine: racine,
    fabrique: ref.watch(fabriqueSurveillanceProvider),
  );
  ref.onDispose(() => unawaited(surveillance.fermer()));
  surveillance.demarrer();
  return surveillance.changements.asyncMap((LotChangements lot) async {
    final Iterable<String> notes = lot.chemins.where(
      (String c) => !c.toLowerCase().endsWith(Toile.extension),
    );
    final Iterable<String> toiles = lot.chemins.where(
      (String c) => c.toLowerCase().endsWith(Toile.extension),
    );
    final Result<BilanSynchronisation> r = lot.complet
        ? await service.synchroniser()
        : await service.synchroniserChemins(notes);
    if (r case Echec<BilanSynchronisation>(:final Failure failure)) {
      JournalErreurs.consigner(failure);
    }
    final ToilesService? t = service.toiles;
    if (t != null && (lot.complet || toiles.isNotEmpty)) {
      final Result<Object?> rt = lot.complet
          ? await t.synchroniser()
          : await t.synchroniserChemins(toiles);
      if (rt case Echec<Object?>(:final Failure failure)) {
        JournalErreurs.consigner(failure);
      }
    }
    return lot;
  });
}

/// Fiches indexées du coffre ouvert (avec leurs tags), triées par titre,
/// mises à jour en direct à chaque écriture dans l'index.
@riverpod
Stream<List<ResumeFiche>> fichesIndexees(Ref ref) =>
    ref.watch(requetesLiensProvider)?.fiches() ??
    Stream<List<ResumeFiche>>.value(const <ResumeFiche>[]);

/// Fiches avec champs, liens et taille du texte (vue d'ensemble).
@riverpod
Stream<List<FicheDetaillee>> fichesDetaillees(Ref ref) =>
    ref.watch(requetesLiensProvider)?.fichesDetaillees() ??
    Stream<List<FicheDetaillee>>.value(const <FicheDetaillee>[]);

/// Liens et relations cassés du coffre.
@riverpod
Stream<int> liensCasses(Ref ref) =>
    ref.watch(requetesLiensProvider)?.liensCasses() ?? Stream<int>.value(0);

/// Ids des fiches qui ont au moins un lien cassé.
@riverpod
Stream<Set<String>> fichesAvecLiensCasses(Ref ref) =>
    ref.watch(requetesLiensProvider)?.fichesAvecLiensCasses() ??
    Stream<Set<String>>.value(const <String>{});

/// Questions guides masquées (préférence locale, pour tous les coffres).
@Riverpod(keepAlive: true)
class QuestionsMasquees extends _$QuestionsMasquees {
  static const String cle = 'fiches.questionsMasquees';

  @override
  bool build() => ref.watch(sharedPreferencesProvider).getBool(cle) ?? false;

  Future<void> basculer() async {
    final bool nouvelle = !state;
    state = nouvelle;
    try {
      await ref.read(sharedPreferencesProvider).setBool(cle, nouvelle);
    } on Object catch (erreur, pile) {
      JournalErreurs.consigner(
        EchecPreferences(
          message: 'Préférence des questions guides non enregistrée.',
          cle: cle,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
  }
}

/// Types de relation du coffre ouvert (natifs + personnalisés).
@riverpod
CatalogueRelations catalogueRelations(Ref ref) {
  final List<Object?>? brut = ref.watch(
    coffreOuvertControleurProvider.select(
      (CoffreOuvert? o) => o?.coffre.config.typesRelation,
    ),
  );
  return CatalogueRelations.depuisConfig(brut ?? const <Object?>[]);
}

@riverpod
RequetesLiens? requetesLiens(Ref ref) {
  final IndexCoffre? index = ref.watch(
    coffreOuvertControleurProvider.select((CoffreOuvert? o) => o?.index),
  );
  return index == null ? null : RequetesLiens(index);
}

/// Titres et alias de toutes les fiches, en direct.
@riverpod
Stream<List<NomFiche>> nomsFiches(Ref ref) =>
    ref.watch(requetesLiensProvider)?.noms() ??
    Stream<List<NomFiche>>.value(const <NomFiche>[]);

/// Tout ce qu'un `[[lien]]` peut viser : les fiches (titres et alias),
/// puis les toiles (`[[Alliances]]` ou, comme Obsidian,
/// `[[Alliances.canvas]]`).
@riverpod
List<NomFiche> nomsLiables(Ref ref) => <NomFiche>[
  ...?ref.watch(nomsFichesProvider).value,
  for (final ResumeToile t
      in ref.watch(toilesIndexeesProvider).value ??
          const <ResumeToile>[]) ...<NomFiche>[
    NomFiche(nom: t.titre, titre: t.titre, chemin: t.chemin),
    NomFiche(
      nom: '${t.titre}${Toile.extension}',
      titre: t.titre,
      chemin: t.chemin,
      estAlias: true,
    ),
  ],
];

/// Fiches qui citent la fiche [id].
@riverpod
Stream<List<Retrolien>> retroliens(Ref ref, String id) =>
    ref.watch(requetesLiensProvider)?.retroliens(id) ??
    Stream<List<Retrolien>>.value(const <Retrolien>[]);

/// Relations d'autres fiches vers la fiche [id].
@riverpod
Stream<List<RelationEntrante>> relationsEntrantes(Ref ref, String id) =>
    ref.watch(requetesLiensProvider)?.relationsEntrantes(id) ??
    Stream<List<RelationEntrante>>.value(const <RelationEntrante>[]);

@riverpod
RenommageService? renommageService(Ref ref) {
  final EntiteService? service = ref.watch(entiteServiceProvider);
  if (service == null) return null;
  return RenommageService(
    depot: service.depot,
    indexeur: service.indexeur,
    toiles: service.toiles,
  );
}

@riverpod
ManuscritService? manuscritService(Ref ref) {
  final EntiteService? service = ref.watch(entiteServiceProvider);
  return service == null ? null : ManuscritService(service);
}
