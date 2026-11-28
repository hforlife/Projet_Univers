import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/recherche/data/recherche_repository.dart';
import 'package:projet_univers/features/recherche/domain/resultat_recherche.dart';
import 'package:projet_univers/features/tags/domain/arbre_tags.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'recherche_providers.g.dart';

@riverpod
RechercheRepository? rechercheRepository(Ref ref) {
  final IndexCoffre? index = ref.watch(
    coffreOuvertControleurProvider.select((CoffreOuvert? o) => o?.index),
  );
  return index == null ? null : RechercheRepository(index);
}

/// Résultats de la recherche plein texte pour [saisie].
@riverpod
Future<List<ResultatRecherche>> resultatsRecherche(
  Ref ref,
  String saisie,
) async {
  // Les résultats suivent l'index : une fiche modifiée est retrouvée.
  ref.watch(fichesIndexeesProvider);
  final RechercheRepository? depot = ref.watch(rechercheRepositoryProvider);
  if (depot == null) return const <ResultatRecherche>[];
  return await depot.rechercher(saisie);
}

/// Arbre des tags du coffre ouvert.
@riverpod
List<NoeudTag> arbreTags(Ref ref) {
  final List<ResumeFiche> fiches =
      ref.watch(fichesIndexeesProvider).value ?? const <ResumeFiche>[];
  final Map<String, Set<String>> parTag = <String, Set<String>>{};
  for (final ResumeFiche f in fiches) {
    for (final String t in f.tags) {
      (parTag[t] ??= <String>{}).add(f.id);
    }
  }
  return ArbreTags.construire(parTag);
}

/// Dossiers du coffre (relus quand les fiches changent : un déplacement
/// peut créer un dossier).
@riverpod
List<String> dossiersCoffre(Ref ref) {
  ref.watch(fichesIndexeesProvider);
  return ref.watch(entiteServiceProvider)?.depot.listerDossiers() ??
      const <String>[];
}
