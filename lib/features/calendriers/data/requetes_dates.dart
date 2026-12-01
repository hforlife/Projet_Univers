import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/coffres/data/index/flux_index.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';

/// Une date de la chronologie : la fiche, le champ, et ses bornes sur
/// l'axe des jours absolus.
typedef DateChronologie = ({
  String entiteId,
  String titre,
  String type,
  String chemin,
  String champ,
  String calendrier,
  int debut,
  int fin,
  Map<String, Object?> champs,
});

/// Lectures de la table `evenements_dates`.
class RequetesDates {
  const new(this.index);

  final IndexCoffre index;

  /// Toutes les dates, triées sur l'axe commun (tous calendriers
  /// confondus). `date_debut` et `date_fin` sont représentées par la
  /// `periode` de l'événement.
  Stream<List<DateChronologie>> chronologie() => index
      .customSelect(
        'SELECT d.entite_id, d.champ, d.calendrier, d.debut_abs, d.fin_abs, '
        'e.titre, e.type, e.chemin, e.champs '
        'FROM evenements_dates d JOIN entites e ON e.id = d.entite_id '
        'WHERE d.champ NOT IN (?, ?) '
        'ORDER BY d.debut_abs, d.fin_abs, e.titre',
        variables: <Variable<Object>>[
          const Variable<String>(CatalogueCalendriers.champDebut),
          const Variable<String>(CatalogueCalendriers.champFin),
        ],
        readsFrom: <ResultSetImplementation<dynamic, dynamic>>{
          index.evenementsDates,
          index.entites,
        },
      )
      .watch()
      .sansPause()
      .map(
        (List<QueryRow> lignes) => <DateChronologie>[
          for (final QueryRow r in lignes)
            (
              entiteId: r.read<String>('entite_id'),
              titre: r.read<String>('titre'),
              type: r.read<String>('type'),
              chemin: r.read<String>('chemin'),
              champ: r.read<String>('champ'),
              calendrier: r.read<String>('calendrier'),
              debut: r.read<int>('debut_abs'),
              fin: r.read<int>('fin_abs'),
              champs: switch (jsonDecode(r.read<String>('champs'))) {
                final Map<String, Object?> m => m,
                _ => const <String, Object?>{},
              },
            ),
        ],
      );
}
