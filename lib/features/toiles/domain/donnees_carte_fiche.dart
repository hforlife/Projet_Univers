import 'package:flutter/foundation.dart';

/// Données d'une fiche pour sa carte sur une toile (lues dans l'index) :
/// la présentation les traduit (libellés, couleurs).
@immutable
class DonneesCarteFiche {
  const new({
    required this.id,
    required this.type,
    required this.titre,
    required this.chemin,
    this.champs = const <String, Object?>{},
  });

  final String id;
  final String type;
  final String titre;
  final String chemin;

  /// Front-matter sans `id`, `type`, `titre` (champs, image, tags…).
  final Map<String, Object?> champs;

  @override
  bool operator ==(Object other) =>
      other is DonneesCarteFiche &&
      other.id == id &&
      other.type == type &&
      other.titre == titre &&
      other.chemin == chemin &&
      mapEquals(other.champs, champs);

  @override
  int get hashCode => Object.hash(id, type, titre, chemin);
}
