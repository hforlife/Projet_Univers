import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/calendriers/data/requetes_dates.dart';
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/coffres/domain/config_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'calendriers_providers.g.dart';

/// Calendriers du coffre ouvert : le grégorien, puis ceux de
/// `config.json`.
@riverpod
CatalogueCalendriers catalogueCalendriers(Ref ref) {
  final List<Object?>? brut = ref.watch(
    coffreOuvertControleurProvider.select(
      (CoffreOuvert? o) => o?.coffre.config.calendriers,
    ),
  );
  return brut == null
      ? CatalogueCalendriers.defaut
      : CatalogueCalendriers.depuisConfig(brut);
}

/// Dates de toutes les fiches, triées (vide sans coffre ouvert).
@riverpod
Stream<List<DateChronologie>> chronologie(Ref ref) {
  final IndexCoffre? index = ref.watch(
    coffreOuvertControleurProvider.select((CoffreOuvert? o) => o?.index),
  );
  return index == null
      ? Stream<List<DateChronologie>>.value(const <DateChronologie>[])
      : RequetesDates(index).chronologie();
}

/// Enregistre les calendriers inventés du coffre (`config.json`), puis
/// replace toutes les dates des fiches sur l'axe des jours absolus.
///
/// Les entrées de `config.json` illisibles par cette version sont
/// gardées à la fin de la liste, jamais supprimées.
Future<Result<Object?>> enregistrerCalendriers(
  WidgetRef ref,
  List<Calendrier> calendriers,
) async {
  final Result<CoffreOuvert> r = await ref
      .read(coffreOuvertControleurProvider.notifier)
      .modifierConfig(
        (ConfigCoffre c) => c.copyWith(
          calendriers: <Object?>[
            for (final Calendrier x in calendriers)
              if (x != Calendrier.gregorien) x.versJson(),
            for (final Object? e in c.calendriers)
              if (Calendrier.depuisJson(e) == null) e,
          ],
        ),
      );
  if (r case Succes<CoffreOuvert>()) {
    final EntiteService? s = ref.read(entiteServiceProvider);
    await s?.indexeur.recalculerDates();
  }
  return r;
}
