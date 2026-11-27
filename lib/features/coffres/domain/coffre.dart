import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/features/coffres/domain/config_coffre.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';

/// Un coffre : un dossier = un univers.
@immutable
class Coffre {
  const Coffre({required this.racine, required this.config});

  /// Chemin absolu du dossier du coffre.
  final String racine;

  /// Contenu de `.univers/config.json`.
  final ConfigCoffre config;

  String get nom => config.nom;

  String get cheminIndex => StructureCoffre.cheminIndex(racine);

  /// Chemin absolu de l'image de couverture, s'il y en a une.
  String? get cheminCouverture {
    final String? relatif = config.couverture;
    if (relatif == null) return null;
    return p.joinAll(<String>[racine, ...p.posix.split(relatif)]);
  }

  @override
  bool operator ==(Object other) =>
      other is Coffre && other.racine == racine && other.config == config;

  @override
  int get hashCode => Object.hash(racine, config);

  @override
  String toString() => 'Coffre($nom, $racine)';
}
