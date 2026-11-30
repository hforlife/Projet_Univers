import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';

/// Une modification de toile annulable (patron Commande).
///
/// Chaque commande sait s'appliquer et se défaire sur une toile
/// immuable : l'historique n'a qu'à garder la liste des commandes.
sealed class CommandeToile {
  const new();

  Toile appliquer(Toile t);
  Toile annuler(Toile t);
}

/// Éléments remplacés (déplacement, redimensionnement, alignement…).
final class ModifierElements extends CommandeToile {
  const new({required this.avant, required this.apres});

  final List<ElementToile> avant;
  final List<ElementToile> apres;

  static Toile _remplacer(Toile t, List<ElementToile> par) {
    final Map<String, ElementToile> parId = <String, ElementToile>{
      for (final ElementToile e in par) e.id: e,
    };
    return t.copier(
      elements: <ElementToile>[
        for (final ElementToile e in t.elements) parId[e.id] ?? e,
      ],
    );
  }

  @override
  Toile appliquer(Toile t) => _remplacer(t, apres);

  @override
  Toile annuler(Toile t) => _remplacer(t, avant);
}

/// Flèches remplacées (libellé, couleur, sens, tracé, relation…).
final class ModifierConnexions extends CommandeToile {
  const new({required this.avant, required this.apres});

  final List<ConnexionToile> avant;
  final List<ConnexionToile> apres;

  static Toile _remplacer(Toile t, List<ConnexionToile> par) {
    final Map<String, ConnexionToile> parId = <String, ConnexionToile>{
      for (final ConnexionToile c in par) c.id: c,
    };
    return t.copier(
      connexions: <ConnexionToile>[
        for (final ConnexionToile c in t.connexions) parId[c.id] ?? c,
      ],
    );
  }

  @override
  Toile appliquer(Toile t) => _remplacer(t, apres);

  @override
  Toile annuler(Toile t) => _remplacer(t, avant);
}

/// Tout le contenu remplacé (rafraîchissement d'une toile générée).
final class RemplacerContenu extends CommandeToile {
  const new({required this.avant, required this.apres});

  final Toile avant;
  final Toile apres;

  @override
  Toile appliquer(Toile t) => t.copier(
    elements: apres.elements,
    connexions: apres.connexions,
    brut: apres.brut,
  );

  @override
  Toile annuler(Toile t) => t.copier(
    elements: avant.elements,
    connexions: avant.connexions,
    brut: avant.brut,
  );
}

/// Ajout d'éléments et de flèches (collage, duplication, création).
final class AjouterContenu extends CommandeToile {
  const new({
    this.elements = const <ElementToile>[],
    this.connexions = const <ConnexionToile>[],
  });

  final List<ElementToile> elements;
  final List<ConnexionToile> connexions;

  @override
  Toile appliquer(Toile t) => t.copier(
    elements: <ElementToile>[...t.elements, ...elements],
    connexions: <ConnexionToile>[...t.connexions, ...connexions],
  );

  @override
  Toile annuler(Toile t) {
    final Set<String> ids = <String>{
      for (final ElementToile e in elements) e.id,
    };
    final Set<String> idsC = <String>{
      for (final ConnexionToile c in connexions) c.id,
    };
    return t.copier(
      elements: <ElementToile>[
        for (final ElementToile e in t.elements)
          if (!ids.contains(e.id)) e,
      ],
      connexions: <ConnexionToile>[
        for (final ConnexionToile c in t.connexions)
          if (!idsC.contains(c.id)) c,
      ],
    );
  }
}

/// Suppression d'éléments (et des flèches qui les touchent) ; l'annulation
/// les remet à leur place exacte dans l'ordre de dessin.
final class SupprimerContenu extends CommandeToile {
  new depuis(Toile t, Set<String> ids)
    : elements = <(int, ElementToile)>[
        for (final (int i, ElementToile e) in t.elements.indexed)
          if (ids.contains(e.id)) (i, e),
      ],
      connexions = <(int, ConnexionToile)>[
        for (final (int i, ConnexionToile c) in t.connexions.indexed)
          if (ids.contains(c.de) || ids.contains(c.vers) || ids.contains(c.id))
            (i, c),
      ];

  final List<(int, ElementToile)> elements;
  final List<(int, ConnexionToile)> connexions;

  @override
  Toile appliquer(Toile t) {
    final Set<String> ids = <String>{
      for (final (int _, ElementToile e) in elements) e.id,
    };
    final Set<String> idsC = <String>{
      for (final (int _, ConnexionToile c) in connexions) c.id,
    };
    return t.copier(
      elements: <ElementToile>[
        for (final ElementToile e in t.elements)
          if (!ids.contains(e.id)) e,
      ],
      connexions: <ConnexionToile>[
        for (final ConnexionToile c in t.connexions)
          if (!idsC.contains(c.id)) c,
      ],
    );
  }

  @override
  Toile annuler(Toile t) {
    final List<ElementToile> e = <ElementToile>[...t.elements];
    for (final (int i, ElementToile x) in elements) {
      e.insert(i.clamp(0, e.length), x);
    }
    final List<ConnexionToile> c = <ConnexionToile>[...t.connexions];
    for (final (int i, ConnexionToile x) in connexions) {
      c.insert(i.clamp(0, c.length), x);
    }
    return t.copier(elements: e, connexions: c);
  }
}

/// Historique : annuler et rétablir.
class HistoriqueToile {
  new({this.limite = 200});

  final int limite;
  final List<CommandeToile> _faites = <CommandeToile>[];
  final List<CommandeToile> _defaites = <CommandeToile>[];

  bool get peutAnnuler => _faites.isNotEmpty;
  bool get peutRetablir => _defaites.isNotEmpty;

  /// Applique [c] à [t], l'empile et vide la pile « rétablir ».
  Toile executer(Toile t, CommandeToile c) {
    _faites.add(c);
    if (_faites.length > limite) _faites.removeAt(0);
    _defaites.clear();
    return c.appliquer(t);
  }

  Toile annuler(Toile t) {
    if (_faites.isEmpty) return t;
    final CommandeToile c = _faites.removeLast();
    _defaites.add(c);
    return c.annuler(t);
  }

  Toile retablir(Toile t) {
    if (_defaites.isEmpty) return t;
    final CommandeToile c = _defaites.removeLast();
    _faites.add(c);
    return c.appliquer(t);
  }

  void vider() {
    _faites.clear();
    _defaites.clear();
  }
}
