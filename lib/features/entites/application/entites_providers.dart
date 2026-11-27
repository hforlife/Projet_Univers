import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:projet_univers/core/erreurs/journal_erreurs.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/coffres/domain/config_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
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
    indexeur: IndexeurFiches(ouvert.index, ref.watch(registreTypesProvider)),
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
  if (r case Echec<BilanSynchronisation>(:final Failure failure)) {
    JournalErreurs.consigner(failure);
  }
  return r.valeurOuNull;
}

/// Fiches indexées du coffre ouvert, triées par titre, mises à jour en
/// direct à chaque écriture dans l'index.
@riverpod
Stream<List<ResumeFiche>> fichesIndexees(Ref ref) {
  final IndexCoffre? index = ref.watch(
    coffreOuvertControleurProvider.select((CoffreOuvert? o) => o?.index),
  );
  if (index == null) {
    return Stream<List<ResumeFiche>>.value(const <ResumeFiche>[]);
  }
  return (index.select(index.entites)
        ..orderBy(<OrderClauseGenerator<$EntitesTable>>[
          ($EntitesTable t) =>
              OrderingTerm(expression: t.titre.collate(Collate.noCase)),
        ]))
      .watch()
      .map(
        (List<EntiteIndexee> lignes) => <ResumeFiche>[
          for (final EntiteIndexee l in lignes)
            ResumeFiche(
              id: l.id,
              type: l.type,
              titre: l.titre,
              chemin: l.chemin,
            ),
        ],
      );
}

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
