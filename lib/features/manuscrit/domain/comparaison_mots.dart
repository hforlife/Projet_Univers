import 'package:flutter/foundation.dart';

/// Nature d'un morceau de comparaison.
enum TypeMorceau { egal, ajoute, retire }

/// Morceau de texte d'une comparaison.
@immutable
class Morceau {
  const new(this.type, this.texte);

  final TypeMorceau type;
  final String texte;

  @override
  bool operator ==(Object other) =>
      other is Morceau && other.type == type && other.texte == texte;

  @override
  int get hashCode => Object.hash(type, texte);

  @override
  String toString() => '${type.name}(${texte.replaceAll('\n', r'\n')})';
}

/// Bilan d'une comparaison.
typedef BilanComparaison = ({int ajoutes, int retires});

/// Comparaison mot à mot de deux versions d'un texte.
///
/// D'abord par lignes (paragraphes), puis mot à mot dans les paragraphes
/// modifiés : rapide même sur un long chapitre, et lisible (un paragraphe
/// réécrit ne se mélange pas à ses voisins).
abstract final class ComparaisonMots {
  /// Au-delà de ce nombre de différences, le reste d'un bloc est montré
  /// comme retiré puis ajouté (le calcul reste borné).
  static const int differencesMax = 2000;

  static final RegExp _ligne = RegExp(r'[^\n]*\n|[^\n]+');
  static final RegExp _mot = RegExp(r'\s+|[^\s]+');

  static List<Morceau> comparer(String avant, String apres) {
    final List<String> la = _couper(avant, _ligne);
    final List<String> lb = _couper(apres, _ligne);
    final List<Morceau> sortie = <Morceau>[];
    final List<_Op> ops = _myers(la, lb);
    int i = 0;
    while (i < ops.length) {
      if (ops[i].type == TypeMorceau.egal) {
        _ajouter(sortie, TypeMorceau.egal, ops[i].texte);
        i++;
        continue;
      }
      // Bloc modifié : lignes retirées et ajoutées consécutives.
      final StringBuffer retire = StringBuffer();
      final StringBuffer ajoute = StringBuffer();
      while (i < ops.length && ops[i].type != TypeMorceau.egal) {
        (ops[i].type == TypeMorceau.retire ? retire : ajoute).write(
          ops[i].texte,
        );
        i++;
      }
      if (retire.isEmpty || ajoute.isEmpty) {
        _ajouter(sortie, TypeMorceau.retire, retire.toString());
        _ajouter(sortie, TypeMorceau.ajoute, ajoute.toString());
        continue;
      }
      for (final _Op o in _myers(
        _couper(retire.toString(), _mot),
        _couper(ajoute.toString(), _mot),
      )) {
        _ajouter(sortie, o.type, o.texte);
      }
    }
    return _regrouperEspaces(sortie);
  }

  /// Mots ajoutés et retirés (les espaces ne comptent pas).
  static BilanComparaison bilan(List<Morceau> morceaux) {
    int ajoutes = 0;
    int retires = 0;
    final RegExp mot = RegExp(r'[^\s]+');
    for (final Morceau m in morceaux) {
      final int n = mot.allMatches(m.texte).length;
      if (m.type == TypeMorceau.ajoute) ajoutes += n;
      if (m.type == TypeMorceau.retire) retires += n;
    }
    return (ajoutes: ajoutes, retires: retires);
  }

  static List<String> _couper(String t, RegExp r) => <String>[
    for (final Match m in r.allMatches(t)) m[0]!,
  ];

  static void _ajouter(List<Morceau> s, TypeMorceau type, String texte) {
    if (texte.isEmpty) return;
    if (s.isNotEmpty && s.last.type == type) {
      s[s.length - 1] = Morceau(type, s.last.texte + texte);
    } else {
      s.add(Morceau(type, texte));
    }
  }

  /// Un espace seul « égal » entre deux changements les rattache : « le
  /// chat noir » → « un chien blanc » se lit en deux blocs, pas en six.
  static List<Morceau> _regrouperEspaces(List<Morceau> m) {
    final List<Morceau> s = <Morceau>[];
    for (int i = 0; i < m.length; i++) {
      final Morceau x = m[i];
      final bool entreDeux =
          x.type == TypeMorceau.egal &&
          x.texte.trim().isEmpty &&
          !x.texte.contains('\n') &&
          i > 0 &&
          i < m.length - 1 &&
          m[i - 1].type != TypeMorceau.egal &&
          m[i + 1].type != TypeMorceau.egal;
      if (!entreDeux) {
        s.add(x);
        continue;
      }
      // Répartit l'espace dans le retrait et l'ajout qui l'entourent.
      final List<Morceau> avant = <Morceau>[];
      while (s.isNotEmpty && s.last.type != TypeMorceau.egal) {
        avant.insert(0, s.removeLast());
      }
      final List<Morceau> apres = <Morceau>[];
      int j = i + 1;
      while (j < m.length && m[j].type != TypeMorceau.egal) {
        apres.add(m[j]);
        j++;
      }
      String texte(List<Morceau> l, TypeMorceau t) => l
          .where((Morceau e) => e.type == t)
          .map((Morceau e) => e.texte)
          .join();
      final String r =
          '${texte(avant, TypeMorceau.retire)}${x.texte}'
          '${texte(apres, TypeMorceau.retire)}';
      final String a =
          '${texte(avant, TypeMorceau.ajoute)}${x.texte}'
          '${texte(apres, TypeMorceau.ajoute)}';
      _ajouter(s, TypeMorceau.retire, r);
      _ajouter(s, TypeMorceau.ajoute, a);
      i = j - 1;
    }
    return s;
  }

  /// Algorithme de Myers (plus courte suite d'éditions), après avoir
  /// écarté le début et la fin communs.
  static List<_Op> _myers(List<String> a, List<String> b) {
    int debut = 0;
    while (debut < a.length && debut < b.length && a[debut] == b[debut]) {
      debut++;
    }
    int fin = 0;
    while (fin < a.length - debut &&
        fin < b.length - debut &&
        a[a.length - 1 - fin] == b[b.length - 1 - fin]) {
      fin++;
    }
    final List<_Op> ops = <_Op>[
      for (int i = 0; i < debut; i++) _Op(TypeMorceau.egal, a[i]),
    ];
    final List<String> x = a.sublist(debut, a.length - fin);
    final List<String> y = b.sublist(debut, b.length - fin);
    ops.addAll(_coeur(x, y));
    for (int i = a.length - fin; i < a.length; i++) {
      ops.add(_Op(TypeMorceau.egal, a[i]));
    }
    return ops;
  }

  static List<_Op> _coeur(List<String> a, List<String> b) {
    final int n = a.length;
    final int m = b.length;
    if (n == 0 || m == 0) {
      return <_Op>[
        for (final String s in a) _Op(TypeMorceau.retire, s),
        for (final String s in b) _Op(TypeMorceau.ajoute, s),
      ];
    }
    final int max = n + m;
    final int limite = max < differencesMax ? max : differencesMax;
    final List<Int32List> traces = <Int32List>[];
    final Int32List v = Int32List(2 * max + 3);
    int? fin;
    for (int d = 0; d <= limite; d++) {
      // v pour k dans [-d, d] (seules valeurs lues à l'étape d).
      traces.add(Int32List.sublistView(v, max - d, max + d + 1).sublist(0));
      for (int k = -d; k <= d; k += 2) {
        int x;
        if (k == -d || (k != d && v[max + k - 1] < v[max + k + 1])) {
          x = v[max + k + 1];
        } else {
          x = v[max + k - 1] + 1;
        }
        int y = x - k;
        while (x < n && y < m && a[x] == b[y]) {
          x++;
          y++;
        }
        v[max + k] = x;
        if (x >= n && y >= m) {
          fin = d;
          break;
        }
      }
      if (fin != null) break;
    }
    if (fin == null) {
      // Trop de différences : tout retiré, puis tout ajouté.
      return <_Op>[
        for (final String s in a) _Op(TypeMorceau.retire, s),
        for (final String s in b) _Op(TypeMorceau.ajoute, s),
      ];
    }
    // Remonte le chemin.
    final List<_Op> inverse = <_Op>[];
    int x = n;
    int y = m;
    for (int d = fin; d > 0; d--) {
      final Int32List t = traces[d];
      int lire(int k) => t[k + d];
      final int k = x - y;
      final int kPrec = (k == -d || (k != d && lire(k - 1) < lire(k + 1)))
          ? k + 1
          : k - 1;
      final int xPrec = lire(kPrec);
      final int yPrec = xPrec - kPrec;
      while (x > xPrec && y > yPrec) {
        inverse.add(_Op(TypeMorceau.egal, a[x - 1]));
        x--;
        y--;
      }
      if (x == xPrec) {
        inverse.add(_Op(TypeMorceau.ajoute, b[y - 1]));
        y--;
      } else {
        inverse.add(_Op(TypeMorceau.retire, a[x - 1]));
        x--;
      }
    }
    while (x > 0 && y > 0) {
      inverse.add(_Op(TypeMorceau.egal, a[x - 1]));
      x--;
      y--;
    }
    return inverse.reversed.toList();
  }
}

class _Op {
  const new(this.type, this.texte);
  final TypeMorceau type;
  final String texte;
}
