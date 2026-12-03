import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/calendriers/domain/date_univers.dart';
import 'package:projet_univers/features/cartes/data/carte_repository.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'cartes_providers.g.dart';

/// Dépôt des cartes de l'univers ouvert.
@Riverpod(keepAlive: true)
CarteRepository? carteRepository(Ref ref) {
  final String? racine = ref.watch(
    coffreOuvertControleurProvider.select(
      (CoffreOuvert? o) => o?.coffre.racine,
    ),
  );
  return racine == null ? null : CarteRepository(racine);
}

/// Cartes de l'univers (peu nombreuses : lues depuis leurs fichiers).
/// Invalidé après chaque import ou enregistrement.
@Riverpod(keepAlive: true)
Future<List<Carte>> cartes(Ref ref) async {
  final CarteRepository? d = ref.watch(carteRepositoryProvider);
  return d == null ? const <Carte>[] : await d.lister();
}

/// Repères qui désignent la fiche [ficheId], avec leur carte (mini-carte
/// de la fiche Lieu).
@riverpod
List<(Carte, Repere)> reperesDeFiche(Ref ref, String ficheId) =>
    <(Carte, Repere)>[
      for (final Carte c in ref.watch(cartesProvider).value ?? const <Carte>[])
        for (final Repere r in c.reperes)
          if (r.ficheId == ficheId) (c, r),
    ];

/// Carte ouverte dans la section « Cartes » (gardée d'une section à
/// l'autre) ; `null` : la liste des cartes.
@Riverpod(keepAlive: true)
class CarteOuverte extends _$CarteOuverte {
  @override
  String? build() {
    ref.watch(
      carteRepositoryProvider.select((CarteRepository? d) => d?.racine),
    );
    return null;
  }

  // Méthode plutôt que setter : appelée via ref.read(...notifier).
  // ignore: use_setters_to_change_properties
  void ouvrir(String? chemin) => state = chemin;
}

/// Début (jours absolus) d'une date de version ; `null` si illisible.
int? debutEpoque(Object? epoque, CatalogueCalendriers catalogue) {
  final DateUnivers? d = DateUnivers.depuisYaml(epoque);
  return d == null ? null : catalogue.intervalle(d)?.debut;
}

/// Fond de [carte] pour l'époque finissant à [fin] : la version la plus
/// récente qui commence avant, sinon le fond principal (`null`).
VersionCarte? versionPour(
  Carte carte,
  int? fin,
  CatalogueCalendriers catalogue,
) {
  if (fin == null) return null;
  VersionCarte? meilleure;
  int? debutMeilleure;
  for (final VersionCarte v in carte.versions) {
    final int? d = debutEpoque(v.epoque, catalogue);
    if (d == null || d > fin) continue;
    if (debutMeilleure == null || d > debutMeilleure) {
      meilleure = v;
      debutMeilleure = d;
    }
  }
  return meilleure;
}
