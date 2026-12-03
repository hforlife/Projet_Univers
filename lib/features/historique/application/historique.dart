import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/historique/domain/commande.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'historique.g.dart';

/// Piles « annuler » et « rétablir » ; le dernier élément est le plus
/// récent.
class EtatHistorique {
  const new({
    this.annulables = const <Commande>[],
    this.retablissables = const <Commande>[],
  });

  final List<Commande> annulables;
  final List<Commande> retablissables;

  Commande? get prochaineAAnnuler => annulables.lastOrNull;
  Commande? get prochaineARetablir => retablissables.lastOrNull;
}

/// Résultat d'une annulation ou d'un rétablissement : la commande jouée
/// et l'effet sur les chemins (onglets à mettre à jour).
typedef Rejeu = ({Commande commande, ChangementChemin changement});

/// Historique global des actions annulables du coffre ouvert (création,
/// suppression, déplacement, renommage de fiches). Vidé quand le coffre
/// change. La frappe dans l'éditeur a son propre historique.
@Riverpod(keepAlive: true)
class Historique extends _$Historique {
  /// Nombre d'actions gardées.
  static const int taille = 100;

  bool _occupe = false;

  @override
  EtatHistorique build() {
    ref.watch(
      coffreOuvertControleurProvider.select(
        (CoffreOuvert? o) => o?.coffre.racine,
      ),
    );
    return const EtatHistorique();
  }

  /// Ajoute une action qui vient d'être faite. Les actions annulées ne
  /// peuvent plus être rétablies.
  void ajouter(Commande c) {
    final List<Commande> pile = <Commande>[...state.annulables, c];
    state = EtatHistorique(
      annulables: pile.length > taille
          ? pile.sublist(pile.length - taille)
          : pile,
    );
  }

  ServicesCommande? _services() {
    final EntiteService? entites = ref.read(entiteServiceProvider);
    if (entites == null) return null;
    return (entites: entites, renommage: ref.read(renommageServiceProvider));
  }

  /// Annule la dernière action ; `null` s'il n'y a rien à annuler. En cas
  /// d'échec, l'action quitte l'historique (le coffre a changé entre-temps).
  Future<Result<Rejeu>?> annuler() => _rejouer(annulation: true);

  /// Rétablit la dernière action annulée ; `null` s'il n'y en a pas.
  Future<Result<Rejeu>?> retablir() => _rejouer(annulation: false);

  Future<Result<Rejeu>?> _rejouer({required bool annulation}) async {
    final Commande? c = annulation
        ? state.prochaineAAnnuler
        : state.prochaineARetablir;
    final ServicesCommande? s = _services();
    if (c == null || s == null || _occupe) return null;
    _occupe = true;
    try {
      final Result<ChangementChemin> r = annulation
          ? await c.annuler(s)
          : await c.refaire(s);
      final List<Commande> annulables = <Commande>[...state.annulables]
        ..remove(c);
      final List<Commande> retablissables = <Commande>[...state.retablissables]
        ..remove(c);
      if (r is Succes<ChangementChemin>) {
        (annulation ? retablissables : annulables).add(c);
      }
      state = EtatHistorique(
        annulables: annulables,
        retablissables: retablissables,
      );
      return r.map(
        (ChangementChemin changement) => (commande: c, changement: changement),
      );
    } finally {
      _occupe = false;
    }
  }
}
