import 'dart:convert';

import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/domain/coffre_recent.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Liste des coffres récents, dans les préférences locales de l'appli.
class CoffresRecentsRepository {
  CoffresRecentsRepository(this._stockage);

  static const String cle = 'coffres.recents';

  /// Nombre maximal d'entrées conservées.
  static const int maximum = 10;

  final SharedPreferences _stockage;

  /// Coffres récents, du plus récent au plus ancien.
  ///
  /// Une valeur illisible donne une liste vide : ce n'est qu'un
  /// raccourci, les coffres eux-mêmes ne sont pas touchés.
  List<CoffreRecent> lire() {
    final String? texte = _stockage.getString(cle);
    if (texte == null) return const <CoffreRecent>[];
    final Object? brut;
    try {
      brut = jsonDecode(texte);
    } on FormatException {
      return const <CoffreRecent>[];
    }
    if (brut is! List<Object?>) return const <CoffreRecent>[];
    return <CoffreRecent>[
      for (final Object? element in brut) ?CoffreRecent.depuisJson(element),
    ];
  }

  /// Place [recent] en tête (en retirant l'ancienne entrée du même coffre).
  Future<Result<List<CoffreRecent>>> memoriser(CoffreRecent recent) => _ecrire(
    <CoffreRecent>[
      recent,
      ...lire().where((CoffreRecent r) => r.racine != recent.racine),
    ].take(maximum).toList(),
  );

  /// Retire le coffre [racine] de la liste (le dossier n'est pas touché).
  Future<Result<List<CoffreRecent>>> oublier(String racine) => _ecrire(
    lire().where((CoffreRecent r) => r.racine != racine).toList(),
  );

  Future<Result<List<CoffreRecent>>> _ecrire(List<CoffreRecent> liste) async {
    final String texte = jsonEncode(<Object?>[
      for (final CoffreRecent r in liste) r.versJson(),
    ]);
    final Result<bool> resultat = await Result.capturer<bool>(
      () => _stockage.setString(cle, texte),
      versFailure: (Object erreur, StackTrace pile) => EchecPreferences(
        message: 'Enregistrement des coffres récents impossible.',
        cle: cle,
        cause: erreur,
        pileAppels: pile,
      ),
    );
    return switch (resultat) {
      Succes<bool>(valeur: true) => Succes<List<CoffreRecent>>(liste),
      Succes<bool>(valeur: false) => const Echec<List<CoffreRecent>>(
        EchecPreferences(
          message: 'La plateforme a refusé les coffres récents.',
          cle: cle,
        ),
      ),
      Echec<bool>(:final Failure failure) => Echec<List<CoffreRecent>>(
        failure,
      ),
    };
  }
}
