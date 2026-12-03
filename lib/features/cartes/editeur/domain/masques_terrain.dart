import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:projet_univers/features/cartes/editeur/domain/dessin_carte.dart';

/// Contenu d'une tuile de masques : 8 poids (un par terrain) par pixel,
/// rangés en deux images RVBA (`a` : terrains 0 à 3, `b` : 4 à 7). La
/// somme des 8 poids vaut 255.
typedef DonneesTuile = ({Uint8List a, Uint8List b});

/// Masques de terrain d'une carte dessinée, en tuiles de [cote] × [cote]
/// pixels de masque. Un pixel de masque couvre [facteur] × [facteur]
/// pixels de la carte : le mélange par shader lisse les bords.
///
/// Une tuile jamais peinte n'occupe pas de mémoire : elle vaut [fond]
/// partout.
class MasquesTerrain {
  new({
    required this.largeur,
    required this.hauteur,
    this.facteur = 4,
    this.fond = TerrainCarte.eau,
  }) : largeurMasque = (largeur + facteur - 1) ~/ facteur,
       hauteurMasque = (hauteur + facteur - 1) ~/ facteur {
    colonnes = (largeurMasque + cote - 1) ~/ cote;
    lignes = (hauteurMasque + cote - 1) ~/ cote;
    _tuiles = List<DonneesTuile?>.filled(colonnes * lignes, null);
    versions = List<int>.filled(colonnes * lignes, 0);
  }

  static const int cote = 256;

  /// Taille de la carte, en pixels.
  final int largeur;
  final int hauteur;
  final int facteur;
  final TerrainCarte fond;
  final int largeurMasque;
  final int hauteurMasque;
  late final int colonnes;
  late final int lignes;
  late final List<DonneesTuile?> _tuiles;

  /// Incrémentée à chaque modification d'une tuile (pour le rendu).
  late final List<int> versions;

  /// Tuiles modifiées depuis le dernier enregistrement.
  final Set<int> nonEnregistrees = <int>{};

  int get nombreTuiles => colonnes * lignes;

  /// Rectangle (pixels de la carte) couvert par la tuile [i].
  Rect rectTuile(int i) {
    final double c = (cote * facteur).toDouble();
    return Rect.fromLTWH((i % colonnes) * c, (i ~/ colonnes) * c, c, c);
  }

  bool estPeinte(int i) => _tuiles[i] != null;

  /// Tuile [i] telle quelle (null : toute [fond]).
  DonneesTuile? brute(int i) => _tuiles[i];

  /// Tuile [i], créée (remplie de [fond]) au besoin.
  DonneesTuile tuile(int i) => _tuiles[i] ??= tuileUnie(fond);

  static DonneesTuile tuileUnie(TerrainCarte t) {
    final Uint8List a = Uint8List(cote * cote * 4);
    final Uint8List b = Uint8List(cote * cote * 4);
    final Uint8List cible = t.index < 4 ? a : b;
    final int canal = t.index % 4;
    for (int p = canal; p < cible.length; p += 4) {
      cible[p] = 255;
    }
    return (a: a, b: b);
  }

  /// Remplace la tuile [i] (chargement, annulation).
  void remplacer(int i, DonneesTuile? donnees) {
    _tuiles[i] = donnees;
    versions[i]++;
    nonEnregistrees.add(i);
  }

  /// Copie de la tuile [i] (pour annuler).
  DonneesTuile? copie(int i) {
    final DonneesTuile? t = _tuiles[i];
    return t == null
        ? null
        : (a: Uint8List.fromList(t.a), b: Uint8List.fromList(t.b));
  }

  /// Poids (0 à 255) du terrain [t] au point [carte] (pixels de la carte).
  int poids(TerrainCarte t, Offset carte) {
    final int mx = (carte.dx / facteur).floor().clamp(0, largeurMasque - 1);
    final int my = (carte.dy / facteur).floor().clamp(0, hauteurMasque - 1);
    final int i = (my ~/ cote) * colonnes + mx ~/ cote;
    final DonneesTuile? d = _tuiles[i];
    if (d == null) return t == fond ? 255 : 0;
    final int p = ((my % cote) * cote + mx % cote) * 4 + t.index % 4;
    return (t.index < 4 ? d.a : d.b)[p];
  }

  /// Applique une touche de pinceau : disque de [rayon] pixels de la carte
  /// autour de [centre], qui pousse le terrain [terrain] avec [opacite]
  /// (0 à 1) ; le bord s'adoucit au-delà de [durete] (0 : flou, 1 : net).
  ///
  /// [avant] est appelé pour chaque tuile, avant qu'elle soit modifiée,
  /// avec de quoi la copier (annuler par tuile) : la copie ne se fait que
  /// si l'appelant n'a pas déjà celle du début du trait. Renvoie les
  /// tuiles touchées.
  Set<int> peindre(
    Offset centre,
    double rayon,
    TerrainCarte terrain, {
    double durete = 0.5,
    double opacite = 1,
    void Function(int tuile, DonneesTuile? Function() copie)? avant,
  }) {
    final Set<int> touchees = <int>{};
    final double cx = centre.dx / facteur;
    final double cy = centre.dy / facteur;
    final double r = math.max(rayon / facteur, 0.75);
    final int x0 = (cx - r).floor().clamp(0, largeurMasque - 1);
    final int x1 = (cx + r).ceil().clamp(0, largeurMasque - 1);
    final int y0 = (cy - r).floor().clamp(0, hauteurMasque - 1);
    final int y1 = (cy + r).ceil().clamp(0, hauteurMasque - 1);
    if (cx + r < 0 ||
        cy + r < 0 ||
        cx - r > largeurMasque ||
        cy - r > hauteurMasque) {
      return touchees;
    }
    final double h = durete.clamp(0, 0.99);
    final bool dansA = terrain.index < 4;
    final int canal = terrain.index % 4;
    for (int ty = y0 ~/ cote; ty <= y1 ~/ cote; ty++) {
      for (int tx = x0 ~/ cote; tx <= x1 ~/ cote; tx++) {
        final int i = ty * colonnes + tx;
        bool modifiee = false;
        final int ya = math.max(y0, ty * cote);
        final int yb = math.min(y1, ty * cote + cote - 1);
        final int xa = math.max(x0, tx * cote);
        final int xb = math.min(x1, tx * cote + cote - 1);
        DonneesTuile? d;
        for (int y = ya; y <= yb; y++) {
          final double dy = y + 0.5 - cy;
          for (int x = xa; x <= xb; x++) {
            final double dx = x + 0.5 - cx;
            final double dist = math.sqrt(dx * dx + dy * dy) / r;
            if (dist >= 1) continue;
            double f = dist <= h ? 1 : (1 - dist) / (1 - h);
            f = f * f * (3 - 2 * f) * opacite; // Bord adouci.
            if (f <= 0.004) continue;
            if (d == null) {
              avant?.call(i, () => copie(i));
              d = tuile(i);
            }
            final int p = ((y - ty * cote) * cote + (x - tx * cote)) * 4;
            modifiee |= _pousser(d, p, dansA, canal, f);
          }
        }
        if (modifiee) {
          versions[i]++;
          nonEnregistrees.add(i);
          touchees.add(i);
        }
      }
    }
    return touchees;
  }

  /// Pousse le canal choisi de [f] vers 255, les autres vers 0 : la somme
  /// reste 255.
  static bool _pousser(DonneesTuile d, int p, bool dansA, int canal, double f) {
    final Uint8List cible = dansA ? d.a : d.b;
    final int ancien = cible[p + canal];
    if (ancien == 255) return false;
    final double reste = 1 - f;
    int somme = 0;
    for (int k = 0; k < 4; k++) {
      if (dansA && k == canal) continue;
      final int v = (d.a[p + k] * reste).floor();
      d.a[p + k] = v;
      somme += v;
    }
    for (int k = 0; k < 4; k++) {
      if (!dansA && k == canal) continue;
      final int v = (d.b[p + k] * reste).floor();
      d.b[p + k] = v;
      somme += v;
    }
    cible[p + canal] = 255 - somme;
    return true;
  }

  /// Remplit tout depuis deux images RVBA de la taille du masque
  /// (génération procédurale).
  void remplirDepuis(Uint8List a, Uint8List b) {
    for (int ty = 0; ty < lignes; ty++) {
      for (int tx = 0; tx < colonnes; tx++) {
        final int i = ty * colonnes + tx;
        final DonneesTuile t = tuileUnie(fond);
        for (int y = 0; y < cote; y++) {
          final int my = ty * cote + y;
          if (my >= hauteurMasque) break;
          final int largeurLigne = math.min(cote, largeurMasque - tx * cote);
          final int src = (my * largeurMasque + tx * cote) * 4;
          final int dst = y * cote * 4;
          t.a.setRange(dst, dst + largeurLigne * 4, a, src);
          t.b.setRange(dst, dst + largeurLigne * 4, b, src);
        }
        remplacer(i, t);
      }
    }
  }
}
