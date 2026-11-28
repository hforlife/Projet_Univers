import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'onglets_controleur.g.dart';

/// Onglets de fiches ouvertes (ordinateur).
@immutable
class EtatOnglets {
  const new({this.chemins = const <String>[], this.actif});

  /// Fiches ouvertes, dans l'ordre des onglets.
  final List<String> chemins;

  /// Fiche affichée ; `null` : la section (explorateur, recherche…).
  final String? actif;

  @override
  bool operator ==(Object other) =>
      other is EtatOnglets &&
      listEquals(other.chemins, chemins) &&
      other.actif == actif;

  @override
  int get hashCode => Object.hash(Object.hashAll(chemins), actif);
}

/// Onglets du coffre ouvert ; vidés quand on change de coffre.
@Riverpod(keepAlive: true)
class Onglets extends _$Onglets {
  /// Au-delà, le plus ancien onglet inactif est fermé (mémoire).
  static const int maximum = 12;

  @override
  EtatOnglets build() {
    ref.watch(
      coffreOuvertControleurProvider.select(
        (CoffreOuvert? o) => o?.coffre.racine,
      ),
    );
    return const EtatOnglets();
  }

  /// Ouvre (ou active) l'onglet de [chemin].
  void ouvrir(String chemin) {
    final List<String> chemins = <String>[
      ...state.chemins.where((String c) => c != chemin),
    ];
    final int position = state.chemins.indexOf(chemin);
    if (position >= 0) {
      chemins.insert(position, chemin);
    } else {
      chemins.add(chemin);
      while (chemins.length > maximum) {
        chemins.removeAt(0);
      }
    }
    state = EtatOnglets(chemins: chemins, actif: chemin);
  }

  /// Ferme l'onglet ; l'onglet voisin (ou la section) devient actif.
  void fermer(String chemin) {
    final int i = state.chemins.indexOf(chemin);
    if (i < 0) return;
    final List<String> chemins = <String>[...state.chemins]..removeAt(i);
    String? actif = state.actif;
    if (actif == chemin) {
      actif = chemins.isEmpty ? null : chemins[i.clamp(0, chemins.length - 1)];
    }
    state = EtatOnglets(chemins: chemins, actif: actif);
  }

  /// Ferme tous les onglets (restauration d'une sauvegarde).
  void toutFermer() => state = const EtatOnglets();

  /// Revient à la section (les fiches restent ouvertes).
  void afficherSection() => state = EtatOnglets(chemins: state.chemins);

  void activer(String chemin) {
    if (state.chemins.contains(chemin)) {
      state = EtatOnglets(chemins: state.chemins, actif: chemin);
    }
  }

  /// La fiche a changé de chemin (renommage, déplacement).
  void remplacer(String ancien, String nouveau) {
    state = EtatOnglets(
      chemins: state.chemins
          .map((String c) => c == ancien ? nouveau : c)
          .toList(),
      actif: state.actif == ancien ? nouveau : state.actif,
    );
  }
}
