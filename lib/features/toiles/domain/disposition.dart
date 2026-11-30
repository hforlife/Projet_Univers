import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Façons de disposer automatiquement des cartes.
enum TypeDisposition {
  /// Carte mentale : la racine au centre, les niveaux en cercles.
  radiale(code: 'radiale'),

  /// Arbre hiérarchique, de haut en bas.
  arbreVertical(code: 'arbre_vertical'),

  /// Arbre hiérarchique, de gauche à droite.
  arbreHorizontal(code: 'arbre_horizontal'),

  /// Généalogie : générations alignées, couples côte à côte.
  genealogie(code: 'genealogie');

  new({required this.code});

  final String code;

  static TypeDisposition? depuisCode(Object? code) {
    for (final TypeDisposition t in values) {
      if (t.code == code) return t;
    }
    return null;
  }
}

/// Une carte à placer.
@immutable
class NoeudDispo {
  const new(this.id, this.largeur, this.hauteur);

  final String id;
  final double largeur;
  final double hauteur;
}

/// Un lien entre deux cartes ([type] : code de relation, facultatif).
@immutable
class LienDispo {
  const new(this.de, this.vers, [this.type]);

  final String de;
  final String vers;
  final String? type;
}

/// Calcul des dispositions. Fonctions pures (sans Flutter), utilisables
/// dans un isolate. Toutes garantissent qu'aucune carte n'en chevauche
/// une autre (écart minimal `ecart`).
///
/// Résultat : coin haut-gauche de chaque carte, la racine (ou le premier
/// élément) près de l'origine.
abstract final class Disposition {
  /// Relations « parent → enfant » (généalogie) : code et sens.
  static const Set<String> parentDe = <String>{
    'parent_de',
    'pere_de',
    'mere_de',
  };
  static const Set<String> enfantDe = <String>{
    'enfant_de',
    'fils_de',
    'fille_de',
  };

  /// Relations de couple (types personnalisés courants).
  static const Set<String> couple = <String>{
    'conjoint_de',
    'epoux_de',
    'epouse_de',
    'marie_a',
    'mariee_a',
    'couple',
    'en_couple_avec',
  };

  static Map<String, Offset> calculer(
    TypeDisposition type,
    List<NoeudDispo> noeuds,
    List<LienDispo> liens, {
    String? racine,
    double ecart = 60,
  }) {
    if (noeuds.isEmpty) return const <String, Offset>{};
    return switch (type) {
      TypeDisposition.radiale => _radiale(noeuds, liens, racine, ecart),
      TypeDisposition.arbreVertical => _arbre(
        noeuds,
        liens,
        racine,
        ecart,
        horizontal: false,
      ),
      TypeDisposition.arbreHorizontal => _arbre(
        noeuds,
        liens,
        racine,
        ecart,
        horizontal: true,
      ),
      TypeDisposition.genealogie => _genealogie(noeuds, liens, ecart),
    };
  }

  // ------------------------------------------------------------- forêt

  /// Arbres couvrants (parcours en largeur, liens non orientés), en
  /// commençant par [racine] puis par les nœuds les plus connectés.
  static List<_Arbre> _foret(
    List<NoeudDispo> noeuds,
    List<LienDispo> liens,
    String? racine,
  ) {
    final Map<String, List<String>> voisins = <String, List<String>>{
      for (final NoeudDispo n in noeuds) n.id: <String>[],
    };
    for (final LienDispo l in liens) {
      if (!voisins.containsKey(l.de) || !voisins.containsKey(l.vers)) continue;
      if (l.de == l.vers) continue;
      voisins[l.de]!.add(l.vers);
      voisins[l.vers]!.add(l.de);
    }
    final List<String> ordre = <String>[for (final NoeudDispo n in noeuds) n.id]
      ..sort((String a, String b) {
        if (a == racine) return -1;
        if (b == racine) return 1;
        final int d = voisins[b]!.length.compareTo(voisins[a]!.length);
        return d != 0 ? d : a.compareTo(b);
      });
    final Set<String> vus = <String>{};
    final List<_Arbre> foret = <_Arbre>[];
    for (final String r in ordre) {
      if (!vus.add(r)) continue;
      final Map<String, List<String>> enfants = <String, List<String>>{
        r: <String>[],
      };
      final Map<String, int> profondeur = <String, int>{r: 0};
      final Queue<String> file = Queue<String>()..add(r);
      while (file.isNotEmpty) {
        final String x = file.removeFirst();
        final List<String> v = <String>[...voisins[x]!]..sort();
        for (final String y in v) {
          if (!vus.add(y)) continue;
          enfants[x]!.add(y);
          enfants[y] = <String>[];
          profondeur[y] = profondeur[x]! + 1;
          file.add(y);
        }
      }
      foret.add(_Arbre(r, enfants, profondeur));
    }
    return foret;
  }

  // ------------------------------------------------------------- arbre

  /// Arbre « à la Reingold-Tilford » : chaque sous-arbre est placé à
  /// côté du précédent, aussi près que le permettent leurs CONTOURS
  /// (niveau par niveau), puis le parent est centré sur ses enfants.
  static Map<String, Offset> _arbre(
    List<NoeudDispo> noeuds,
    List<LienDispo> liens,
    String? racine,
    double ecart, {
    required bool horizontal,
  }) {
    final Map<String, NoeudDispo> parId = <String, NoeudDispo>{
      for (final NoeudDispo n in noeuds) n.id: n,
    };
    // Dans l'axe des frères : la largeur (vertical) ou la hauteur.
    double large(String id) =>
        horizontal ? parId[id]!.hauteur : parId[id]!.largeur;
    double haut(String id) =>
        horizontal ? parId[id]!.largeur : parId[id]!.hauteur;
    final double pasNiveau =
        noeuds.map((NoeudDispo n) => haut(n.id)).reduce(math.max) + ecart * 1.5;

    final Map<String, Offset> centres = <String, Offset>{};
    double decalage = 0;
    for (final _Arbre a in _foret(noeuds, liens, racine)) {
      // Position de chaque nœud par rapport à son parent (axe des frères).
      final Map<String, double> relatif = <String, double>{};

      /// Contour du sous-arbre de [v] : niveau → (gauche, droite), par
      /// rapport au centre de [v].
      Map<int, (double, double)> placer(String v) {
        final List<String> fils = a.enfants[v]!;
        final double w = large(v) / 2;
        if (fils.isEmpty) {
          return <int, (double, double)>{0: (-w, w)};
        }
        final List<Map<int, (double, double)>> contours =
            <Map<int, (double, double)>>[];
        final List<double> positions = <double>[];
        Map<int, (double, double)> cumul = <int, (double, double)>{};
        for (final String f in fils) {
          final Map<int, (double, double)> c = placer(f);
          double x = 0;
          if (cumul.isNotEmpty) {
            // Décalage minimal pour que les contours ne se touchent pas.
            x = -double.infinity;
            for (final MapEntry<int, (double, double)> e in c.entries) {
              final (double, double)? droite = cumul[e.key];
              if (droite != null) {
                x = math.max(x, droite.$2 - e.value.$1 + ecart);
              }
            }
            if (x == -double.infinity) x = 0;
          }
          positions.add(x);
          contours.add(c);
          for (final MapEntry<int, (double, double)> e in c.entries) {
            final (double, double) d = (e.value.$1 + x, e.value.$2 + x);
            final (double, double)? old = cumul[e.key];
            cumul[e.key] = old == null
                ? d
                : (math.min(old.$1, d.$1), math.max(old.$2, d.$2));
          }
        }
        // Parent centré sur ses enfants extrêmes.
        final double milieu = (positions.first + positions.last) / 2;
        for (int i = 0; i < fils.length; i++) {
          relatif[fils[i]] = positions[i] - milieu;
        }
        cumul = <int, (double, double)>{
          for (final MapEntry<int, (double, double)> e in cumul.entries)
            e.key + 1: (e.value.$1 - milieu, e.value.$2 - milieu),
        };
        cumul[0] = (-w, w);
        return cumul;
      }

      final Map<int, (double, double)> contour = placer(a.racine);
      final double gauche = contour.values
          .map(((double, double) c) => c.$1)
          .reduce(math.min);
      final double droite = contour.values
          .map(((double, double) c) => c.$2)
          .reduce(math.max);
      // Positions absolues (descente depuis la racine).
      final double xRacine = decalage - gauche;
      void absolu(String v, double x) {
        final double y = a.profondeur[v]! * pasNiveau;
        centres[v] = horizontal ? Offset(y, x) : Offset(x, y);
        for (final String f in a.enfants[v]!) {
          absolu(f, x + relatif[f]!);
        }
      }

      absolu(a.racine, xRacine);
      decalage += droite - gauche + ecart * 2;
    }
    return _coins(centres, parId);
  }

  // ------------------------------------------------------------ radiale

  /// Carte mentale : chaque sous-arbre reçoit un secteur proportionnel à
  /// son nombre de feuilles ; chaque anneau est assez loin pour que deux
  /// cartes voisines (corde) et deux anneaux ne se touchent jamais.
  static Map<String, Offset> _radiale(
    List<NoeudDispo> noeuds,
    List<LienDispo> liens,
    String? racine,
    double ecart,
  ) {
    final Map<String, NoeudDispo> parId = <String, NoeudDispo>{
      for (final NoeudDispo n in noeuds) n.id: n,
    };
    // Taille de sécurité : la diagonale de la plus grande carte.
    final double s =
        noeuds
            .map(
              (NoeudDispo n) =>
                  math.sqrt(n.largeur * n.largeur + n.hauteur * n.hauteur),
            )
            .reduce(math.max) +
        ecart;
    final Map<String, Offset> centres = <String, Offset>{};
    double decalage = 0;
    for (final _Arbre a in _foret(noeuds, liens, racine)) {
      final Map<String, int> feuilles = <String, int>{};
      int compter(String v) => feuilles[v] = a.enfants[v]!.isEmpty
          ? 1
          : a.enfants[v]!.map(compter).reduce((int x, int y) => x + y);
      compter(a.racine);
      final Map<String, double> angle = <String, double>{};
      void secteur(String v, double debut, double fin) {
        angle[v] = (debut + fin) / 2;
        double d = debut;
        for (final String f in a.enfants[v]!) {
          final double part = (fin - debut) * feuilles[f]! / feuilles[v]!;
          secteur(f, d, d + part);
          d += part;
        }
      }

      secteur(a.racine, 0, 2 * math.pi);
      // Rayon de chaque anneau.
      final int profondeurMax = a.profondeur.values.reduce(math.max);
      final List<double> rayon = List<double>.filled(profondeurMax + 1, 0);
      for (int p = 1; p <= profondeurMax; p++) {
        final List<double> angles = <double>[
          for (final MapEntry<String, int> e in a.profondeur.entries)
            if (e.value == p) angle[e.key]!,
        ]..sort();
        double minEcart = 2 * math.pi;
        for (int i = 0; i < angles.length; i++) {
          final double suivant = i + 1 < angles.length
              ? angles[i + 1]
              : angles.first + 2 * math.pi;
          if (angles.length > 1) {
            minEcart = math.min(minEcart, suivant - angles[i]);
          }
        }
        // Corde entre voisins ≥ s ; anneau ≥ précédent + s.
        final double parCorde = angles.length < 2
            ? 0
            : s / (2 * math.sin(math.min(minEcart, math.pi) / 2));
        rayon[p] = math.max(rayon[p - 1] + s, parCorde);
      }
      final double r = rayon.last;
      for (final MapEntry<String, int> e in a.profondeur.entries) {
        final double ang = angle[e.key]! - math.pi / 2;
        centres[e.key] = Offset(
          decalage + r + rayon[e.value] * math.cos(ang),
          rayon[e.value] * math.sin(ang),
        );
      }
      decalage += 2 * r + s + ecart;
    }
    return _coins(centres, parId);
  }

  // --------------------------------------------------------- généalogie

  /// Généalogie : génération = 1 + celle du parent le plus jeune ; les
  /// couples partagent une génération et sont côte à côte ; dans une
  /// génération, les familles sont rangées sous leurs parents
  /// (barycentre), sans jamais se chevaucher.
  static Map<String, Offset> _genealogie(
    List<NoeudDispo> noeuds,
    List<LienDispo> liens,
    double ecart,
  ) {
    final Map<String, NoeudDispo> parId = <String, NoeudDispo>{
      for (final NoeudDispo n in noeuds) n.id: n,
    };
    final Map<String, Set<String>> parents = <String, Set<String>>{
      for (final NoeudDispo n in noeuds) n.id: <String>{},
    };
    final Map<String, Set<String>> conjoints = <String, Set<String>>{
      for (final NoeudDispo n in noeuds) n.id: <String>{},
    };
    for (final LienDispo l in liens) {
      if (!parId.containsKey(l.de) || !parId.containsKey(l.vers)) continue;
      if (l.de == l.vers) continue;
      if (parentDe.contains(l.type)) parents[l.vers]!.add(l.de);
      if (enfantDe.contains(l.type)) parents[l.de]!.add(l.vers);
      if (couple.contains(l.type)) {
        conjoints[l.de]!.add(l.vers);
        conjoints[l.vers]!.add(l.de);
      }
    }
    // Générations : un enfant est sous le plus jeune de ses parents, les
    // conjoints partagent une génération. Relaxation jusqu'au point fixe
    // (bornée : un cycle de parenté ne fait pas boucler).
    final Map<String, int> gen = <String, int>{
      for (final NoeudDispo n in noeuds) n.id: 0,
    };
    bool change = true;
    for (int tour = 0; change && tour <= noeuds.length; tour++) {
      change = false;
      for (final NoeudDispo n in noeuds) {
        int g = gen[n.id]!;
        for (final String p in parents[n.id]!) {
          g = math.max(g, gen[p]! + 1);
        }
        for (final String c in conjoints[n.id]!) {
          g = math.max(g, gen[c]!);
        }
        if (g != gen[n.id]) {
          gen[n.id] = g;
          change = true;
        }
      }
    }
    final int genMax = gen.values.reduce(math.max);
    final double pasGen =
        noeuds.map((NoeudDispo n) => n.hauteur).reduce(math.max) + ecart * 2;
    final Map<String, double> x = <String, double>{};
    final Map<String, Offset> coins = <String, Offset>{};

    for (int g = 0; g <= genMax; g++) {
      // Unités : un couple (composante de conjoints) ou une personne.
      final List<String> membres = <String>[
        for (final NoeudDispo n in noeuds)
          if (gen[n.id] == g) n.id,
      ]..sort();
      final Set<String> pris = <String>{};
      final List<List<String>> unites = <List<String>>[];
      for (final String m in membres) {
        if (pris.contains(m)) continue;
        final List<String> u = <String>[];
        final Queue<String> file = Queue<String>()..add(m);
        while (file.isNotEmpty) {
          final String v = file.removeFirst();
          if (!pris.add(v)) continue;
          u.add(v);
          for (final String c in conjoints[v]!) {
            if (gen[c] == g) file.add(c);
          }
        }
        unites.add(u);
      }
      // Rangées sous leurs parents (barycentre des parents connus).
      double cle(List<String> u) {
        final List<double> xs = <double>[
          for (final String v in u)
            for (final String p in parents[v]!)
              if (x[p] case final double px) px,
        ];
        return xs.isEmpty
            ? double.infinity
            : xs.reduce((double a, double b) => a + b) / xs.length;
      }

      final List<(double, List<String>)> triees =
          <(double, List<String>)>[
            for (final List<String> u in unites) (cle(u), u),
          ]..sort(
            ((double, List<String>) a, (double, List<String>) b) =>
                a.$1.compareTo(b.$1),
          );
      double curseur = -double.infinity;
      for (final (double cible, List<String> u) in triees) {
        final double largeurUnite =
            u.map((String v) => parId[v]!.largeur).reduce((a, b) => a + b) +
            ecart / 2 * (u.length - 1);
        // Centrée sous ses parents si la place le permet.
        double gauche = cible.isFinite ? cible - largeurUnite / 2 : 0;
        if (curseur.isFinite) gauche = math.max(gauche, curseur);
        if (!cible.isFinite && curseur.isFinite) gauche = curseur;
        double cx = gauche;
        for (final String v in u) {
          coins[v] = Offset(cx, g * pasGen);
          x[v] = cx + parId[v]!.largeur / 2;
          cx += parId[v]!.largeur + ecart / 2;
        }
        curseur = gauche + largeurUnite + ecart;
      }
    }
    return coins;
  }

  static Map<String, Offset> _coins(
    Map<String, Offset> centres,
    Map<String, NoeudDispo> parId,
  ) => <String, Offset>{
    for (final MapEntry<String, Offset> e in centres.entries)
      e.key:
          e.value -
          Offset(parId[e.key]!.largeur / 2, parId[e.key]!.hauteur / 2),
  };
}

class _Arbre {
  new(this.racine, this.enfants, this.profondeur);

  final String racine;
  final Map<String, List<String>> enfants;
  final Map<String, int> profondeur;
}
