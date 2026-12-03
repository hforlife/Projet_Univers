import 'package:flutter/foundation.dart';

/// Instantané du texte d'un chapitre.
@immutable
class VersionChapitre {
  const new({
    required this.id,
    required this.date,
    required this.mots,
    this.auto = false,
    this.libelle,
  });

  factory depuisJson(Map<String, Object?> j) => VersionChapitre(
    id: j['id']! as String,
    date: DateTime.parse(j['date']! as String),
    mots: (j['mots'] as int?) ?? 0,
    auto: j['auto'] == true,
    libelle: j['libelle'] as String?,
  );

  /// Nom du fichier de l'instantané, sans `.md`.
  final String id;
  final DateTime date;
  final int mots;

  /// Pris automatiquement à l'enregistrement (sinon : à la demande).
  final bool auto;

  /// Nom donné par l'auteur (« Avant la réécriture »).
  final String? libelle;

  Map<String, Object?> versJson() => <String, Object?>{
    'id': id,
    'date': date.toIso8601String(),
    'mots': mots,
    if (auto) 'auto': true,
    'libelle': ?libelle,
  };

  @override
  bool operator ==(Object other) =>
      other is VersionChapitre &&
      other.id == id &&
      other.date == date &&
      other.mots == mots &&
      other.auto == auto &&
      other.libelle == libelle;

  @override
  int get hashCode => Object.hash(id, date, mots, auto, libelle);
}
