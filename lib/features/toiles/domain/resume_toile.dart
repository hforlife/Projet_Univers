import 'package:flutter/foundation.dart';

/// Toile telle que listée (index), sans son contenu.
@immutable
class ResumeToile {
  const new({
    required this.titre,
    required this.chemin,
    required this.modifieLe,
    this.cartesFiches = 0,
  });

  final String titre;

  /// Chemin relatif au coffre.
  final String chemin;
  final DateTime modifieLe;

  /// Nombre de cartes qui pointent vers une fiche du coffre.
  final int cartesFiches;

  @override
  bool operator ==(Object other) =>
      other is ResumeToile &&
      other.titre == titre &&
      other.chemin == chemin &&
      other.modifieLe == modifieLe &&
      other.cartesFiches == cartesFiches;

  @override
  int get hashCode => Object.hash(titre, chemin, modifieLe, cartesFiches);
}
