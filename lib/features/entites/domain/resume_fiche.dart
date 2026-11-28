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
    this.modifieLe,
    this.tags = const <String>[],
  });

  final String id;

  /// Code du type résolu à l'indexation.
  final String type;
  final String titre;

  /// Chemin relatif au coffre.
  final String chemin;

  final DateTime? modifieLe;
  final List<String> tags;

  /// Dossier de la fiche (`Personnages`, `Lieux/Mali`…), vide à la racine.
  String get dossier {
    final int i = chemin.lastIndexOf('/');
    return i < 0 ? '' : chemin.substring(0, i);
  }

  @override
  bool operator ==(Object other) =>
      other is ResumeFiche &&
      other.id == id &&
      other.type == type &&
      other.titre == titre &&
      other.chemin == chemin &&
      other.modifieLe == modifieLe &&
      listEquals(other.tags, tags);

  @override
  int get hashCode =>
      Object.hash(id, type, titre, chemin, modifieLe, Object.hashAll(tags));
}
