import 'package:flutter/foundation.dart';

/// Pourquoi une sauvegarde a été faite (écrit dans son nom de fichier).
enum MotifSauvegarde {
  /// Sauvegarde périodique, quand le coffre a changé.
  automatique(suffixe: ''),

  /// Demandée par l'utilisateur.
  manuelle(suffixe: '_manuelle'),

  /// Faite juste avant une restauration, pour pouvoir revenir en arrière.
  avantRestauration(suffixe: '_avant-restauration');

  new({required this.suffixe});

  final String suffixe;
}

/// Une archive ZIP de `.univers/sauvegardes/`.
///
/// Nom : `AAAA-MM-JJ_HH-MM-SS[_motif].zip` (heure locale), par exemple
/// `2026-11-28_14-30-05.zip` ou `2026-11-28_14-30-05_manuelle.zip`.
@immutable
class Sauvegarde {
  const new({
    required this.chemin,
    required this.date,
    required this.motif,
    required this.taille,
  });

  /// Chemin absolu de l'archive.
  final String chemin;
  final DateTime date;
  final MotifSauvegarde motif;

  /// Taille en octets.
  final int taille;

  static final RegExp _forme = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})_(\d{2})-(\d{2})-(\d{2})(?:-(\d+))?'
    r'(_manuelle|_avant-restauration)?\.zip$',
  );

  static String _deux(int n) => n.toString().padLeft(2, '0');

  /// Nom de fichier d'une sauvegarde faite à [date] ; [numero] > 1
  /// départage deux sauvegardes de la même seconde.
  static String nomFichier(
    DateTime date,
    MotifSauvegarde motif, {
    int numero = 1,
  }) {
    final String horodatage =
        '${date.year.toString().padLeft(4, '0')}-${_deux(date.month)}-'
        '${_deux(date.day)}_${_deux(date.hour)}-${_deux(date.minute)}-'
        '${_deux(date.second)}';
    return '$horodatage${numero > 1 ? '-$numero' : ''}${motif.suffixe}.zip';
  }

  /// Date et motif lus dans un nom de fichier, ou `null` si ce n'est pas
  /// une sauvegarde.
  static (DateTime, MotifSauvegarde)? analyser(String nom) {
    final RegExpMatch? m = _forme.firstMatch(nom);
    if (m == null) return null;
    int g(int i) => int.parse(m.group(i)!);
    final MotifSauvegarde motif = switch (m.group(8)) {
      '_manuelle' => MotifSauvegarde.manuelle,
      '_avant-restauration' => MotifSauvegarde.avantRestauration,
      _ => MotifSauvegarde.automatique,
    };
    return (DateTime(g(1), g(2), g(3), g(4), g(5), g(6)), motif);
  }

  @override
  bool operator ==(Object other) =>
      other is Sauvegarde &&
      other.chemin == chemin &&
      other.date == date &&
      other.motif == motif &&
      other.taille == taille;

  @override
  int get hashCode => Object.hash(chemin, date, motif, taille);

  @override
  String toString() => 'Sauvegarde($chemin)';
}
