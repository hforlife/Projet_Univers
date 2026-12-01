import 'package:flutter/foundation.dart';
import 'package:projet_univers/core/domain/wikilien.dart';

/// Un élément daté de la frise : un événement (sa période), une
/// naissance, une mort… sur l'axe des jours absolus.
@immutable
class ElementFrise {
  const new({
    required this.entiteId,
    required this.champ,
    required this.titre,
    required this.type,
    required this.chemin,
    required this.debut,
    required this.fin,
    this.calendrier = '',
    this.champs = const <String, Object?>{},
    this.tags = const <String>[],
  });

  final String entiteId;

  /// `periode` (événement), `naissance`, `mort`…
  final String champ;
  final String titre;
  final String type;
  final String chemin;
  final int debut;
  final int fin;
  final String calendrier;

  /// Front-matter de la fiche (liens vers les participants, le lieu…).
  final Map<String, Object?> champs;
  final List<String> tags;

  /// Identifiant unique sur la frise (une fiche peut avoir plusieurs
  /// dates).
  String get cle => '$entiteId/$champ';

  /// Durée en jours (0 pour un jour précis).
  int get duree => fin - debut;

  /// Cibles des `[[liens]]` de son front-matter (participants, lieu,
  /// couloirs…), sans doublon.
  Set<String> get liens {
    final Set<String> r = <String>{};
    void lire(Object? v) {
      switch (v) {
        case final String s:
          for (final LienTrouve l in Wikilien.extraire(s)) {
            if (l.cible.trim().isNotEmpty) r.add(l.cible.trim());
          }
        case final List<Object?> l:
          l.forEach(lire);
        default:
      }
    }

    champs.values.forEach(lire);
    return r;
  }
}

/// Regroupement des éléments en couloirs.
enum ModeCouloirs { unique, personnages, factions, lieux, tags }

/// Un couloir (une ligne de la frise).
@immutable
class Couloir {
  const new({
    required this.cle,
    required this.libelle,
    required this.elements,
    this.type,
  });

  final String cle;
  final String libelle;

  /// Type de fiche du couloir (sa couleur), `null` pour un tag ou
  /// « Autres ».
  final String? type;

  /// Éléments, triés par début.
  final List<ElementFrise> elements;
}

/// Une fiche à qui un couloir peut appartenir.
typedef FicheCouloir = ({String id, String titre, String type});

/// Répartition des éléments dans les couloirs.
abstract final class Couloirs {
  static const String cleAutres = '_autres';
  static const String cleUnique = '_tout';

  static String? typeDe(ModeCouloirs m) => switch (m) {
    ModeCouloirs.personnages => 'personnage',
    ModeCouloirs.factions => 'faction',
    ModeCouloirs.lieux => 'lieu',
    ModeCouloirs.unique || ModeCouloirs.tags => null,
  };

  /// Couloirs pour [mode]. Un élément va dans le couloir de chaque fiche
  /// du bon type qu'il cite (ou qu'il est), donc parfois dans plusieurs ;
  /// les autres vont dans « Autres » ([libelleAutres]), en dernier.
  ///
  /// [resoudre] : la fiche visée par un lien (par son nom), ou `null`.
  static List<Couloir> calculer(
    List<ElementFrise> elements,
    ModeCouloirs mode, {
    required FicheCouloir? Function(String nom) resoudre,
    String libelleUnique = '',
    String libelleAutres = '',
  }) {
    final List<ElementFrise> tries = <ElementFrise>[...elements]
      ..sort((ElementFrise a, ElementFrise b) {
        final int c = a.debut.compareTo(b.debut);
        return c != 0 ? c : a.fin.compareTo(b.fin);
      });
    if (mode == ModeCouloirs.unique) {
      return <Couloir>[
        Couloir(cle: cleUnique, libelle: libelleUnique, elements: tries),
      ];
    }
    final Map<String, (String, String?, List<ElementFrise>)> parCle =
        <String, (String, String?, List<ElementFrise>)>{};
    final List<ElementFrise> autres = <ElementFrise>[];
    final String? type = typeDe(mode);
    for (final ElementFrise e in tries) {
      final Set<String> cles = <String>{};
      if (mode == ModeCouloirs.tags) {
        for (final String t in e.tags) {
          cles.add(t);
          (parCle[t] ??= ('#$t', null, <ElementFrise>[])).$3.add(e);
        }
      } else {
        // La fiche elle-même (la naissance d'un personnage va dans son
        // couloir), puis les fiches qu'elle cite.
        final List<FicheCouloir> candidates = <FicheCouloir>[
          if (e.type == type) (id: e.entiteId, titre: e.titre, type: e.type),
          for (final String nom in e.liens) ?resoudre(nom),
        ];
        for (final FicheCouloir f in candidates) {
          if (f.type != type || !cles.add(f.id)) continue;
          (parCle[f.id] ??= (f.titre, f.type, <ElementFrise>[])).$3.add(e);
        }
      }
      if (cles.isEmpty) autres.add(e);
    }
    final List<Couloir> r =
        <Couloir>[
          for (final MapEntry<String, (String, String?, List<ElementFrise>)> x
              in parCle.entries)
            Couloir(
              cle: x.key,
              libelle: x.value.$1,
              type: x.value.$2,
              elements: x.value.$3,
            ),
        ]..sort((Couloir a, Couloir b) {
          // Les plus chargés d'abord, puis par nom.
          final int c = b.elements.length.compareTo(a.elements.length);
          return c != 0
              ? c
              : a.libelle.toLowerCase().compareTo(b.libelle.toLowerCase());
        });
    if (autres.isNotEmpty) {
      r.add(Couloir(cle: cleAutres, libelle: libelleAutres, elements: autres));
    }
    return r;
  }
}
