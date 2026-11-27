import 'package:flutter/foundation.dart';

/// Ce que l'index sait d'une fiche, pour les listes (sans lire le
/// fichier).
@immutable
class ResumeFiche {
  const new({
    required this.id,
    required this.type,
    required this.titre,
    required this.chemin,
  });

  final String id;

  /// Code du type résolu à l'indexation.
  final String type;
  final String titre;

  /// Chemin relatif au coffre.
  final String chemin;

  @override
  bool operator ==(Object other) =>
      other is ResumeFiche &&
      other.id == id &&
      other.type == type &&
      other.titre == titre &&
      other.chemin == chemin;

  @override
  int get hashCode => Object.hash(id, type, titre, chemin);
}
