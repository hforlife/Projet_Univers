import 'package:flutter/foundation.dart';

/// Entrée de la liste des coffres récents (préférences locales).
@immutable
class CoffreRecent {
  const CoffreRecent({
    required this.racine,
    required this.nom,
    required this.ouvertLe,
  });

  static const String _cleRacine = 'racine';
  static const String _cleNom = 'nom';
  static const String _cleOuvertLe = 'ouvertLe';

  final String racine;
  final String nom;
  final DateTime ouvertLe;

  /// Lit une entrée ; renvoie `null` si elle est incomplète (préférences
  /// d'une ancienne version ou modifiées à la main).
  static CoffreRecent? depuisJson(Object? brut) {
    if (brut is! Map<String, Object?>) return null;
    final Object? racine = brut[_cleRacine];
    final Object? nom = brut[_cleNom];
    final Object? ouvertLe = brut[_cleOuvertLe];
    if (racine is! String || nom is! String || ouvertLe is! String) {
      return null;
    }
    final DateTime? date = DateTime.tryParse(ouvertLe);
    if (date == null) return null;
    return CoffreRecent(racine: racine, nom: nom, ouvertLe: date);
  }

  Map<String, Object?> versJson() => <String, Object?>{
    _cleRacine: racine,
    _cleNom: nom,
    _cleOuvertLe: ouvertLe.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      other is CoffreRecent &&
      other.racine == racine &&
      other.nom == nom &&
      other.ouvertLe == ouvertLe;

  @override
  int get hashCode => Object.hash(racine, nom, ouvertLe);
}
