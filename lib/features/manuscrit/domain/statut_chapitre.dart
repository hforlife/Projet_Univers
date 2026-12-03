import 'package:projet_univers/features/entites/domain/entite.dart';

/// Avancement d'un chapitre, écrit dans le front-matter (`statut: relu`).
enum StatutChapitre {
  idee,
  brouillon,
  relu,
  termine;

  /// Clé du front-matter.
  static const String cle = 'statut';

  /// Statut d'un chapitre : valeur reconnue, sinon « brouillon » (un
  /// chapitre écrit dans Obsidian, sans statut, est un brouillon).
  static StatutChapitre de(Entite chapitre) =>
      depuisTexte(chapitre.valeur(cle)) ?? brouillon;

  static StatutChapitre? depuisTexte(Object? v) {
    if (v is! String) return null;
    final String t = v.trim().toLowerCase();
    for (final StatutChapitre s in values) {
      if (s.name == t) return s;
    }
    // Formes accentuées écrites à la main.
    return switch (t) {
      'idée' => idee,
      'terminé' => termine,
      _ => null,
    };
  }
}

/// Objectif de mots d'un chapitre (`objectif: 3000`), ou `null`.
int? objectifChapitre(Entite chapitre) => switch (chapitre.valeur('objectif')) {
  final int n when n > 0 => n,
  final num n when n > 0 => n.round(),
  final String s => switch (int.tryParse(s.trim())) {
    final int n when n > 0 => n,
    _ => null,
  },
  _ => null,
};

/// Clé du front-matter de l'objectif d'un chapitre.
const String cleObjectifChapitre = 'objectif';
