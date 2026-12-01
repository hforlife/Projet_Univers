import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Petit écrivain de SVG (texte), sans dépendance.
class EcrivainSvg {
  new(this.zone, {this.fond});

  /// Partie du plan exportée (le `viewBox`).
  final Rect zone;
  final Color? fond;
  final StringBuffer _corps = StringBuffer();

  static String couleur(Color c) {
    String h(double v) => (v * 255).round().toRadixString(16).padLeft(2, '0');
    return '#${h(c.r)}${h(c.g)}${h(c.b)}';
  }

  static String _opacite(Color c) =>
      c.a >= 0.999 ? '' : ' opacity="${c.a.toStringAsFixed(3)}"';

  static String echapper(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static String _n(double v) => v.toStringAsFixed(1);

  void rect(
    Rect r, {
    Color? remplissage,
    Color? trait,
    double epaisseur = 1,
    double rayon = 0,
  }) {
    _corps.write(
      '<rect x="${_n(r.left)}" y="${_n(r.top)}" width="${_n(r.width)}" '
      'height="${_n(r.height)}" rx="${_n(rayon)}"',
    );
    if (remplissage != null) {
      _corps.write(' fill="${couleur(remplissage)}"');
      if (remplissage.a < 0.999) {
        _corps.write(' fill-opacity="${remplissage.a.toStringAsFixed(3)}"');
      }
    } else {
      _corps.write(' fill="none"');
    }
    if (trait != null) {
      _corps.write(
        ' stroke="${couleur(trait)}" stroke-width="${_n(epaisseur)}"',
      );
      if (trait.a < 0.999) {
        _corps.write(' stroke-opacity="${trait.a.toStringAsFixed(3)}"');
      }
    }
    _corps.writeln('/>');
  }

  void cercle(Offset c, double r, Color remplissage) => _corps.writeln(
    '<circle cx="${_n(c.dx)}" cy="${_n(c.dy)}" r="${_n(r)}" '
    'fill="${couleur(remplissage)}"${_opacite(remplissage)}/>',
  );

  void ligne(Offset a, Offset b, Color c, {double epaisseur = 1}) =>
      _corps.writeln(
        '<line x1="${_n(a.dx)}" y1="${_n(a.dy)}" x2="${_n(b.dx)}" '
        'y2="${_n(b.dy)}" stroke="${couleur(c)}" '
        'stroke-width="${_n(epaisseur)}"${_opacite(c)}/>',
      );

  /// Courbe de Bézier cubique (flèches).
  void courbe(
    Offset a,
    Offset c1,
    Offset c2,
    Offset b,
    Color c, {
    double epaisseur = 2,
  }) => _corps.writeln(
    '<path d="M${_n(a.dx)},${_n(a.dy)} C${_n(c1.dx)},${_n(c1.dy)} '
    '${_n(c2.dx)},${_n(c2.dy)} ${_n(b.dx)},${_n(b.dy)}" fill="none" '
    'stroke="${couleur(c)}" stroke-width="${_n(epaisseur)}"/>',
  );

  void polygone(List<Offset> points, Color c) {
    final String liste = points
        .map((Offset o) => '${_n(o.dx)},${_n(o.dy)}')
        .join(' ');
    _corps.writeln('<polygon points="$liste" fill="${couleur(c)}"/>');
  }

  /// Texte sur une ligne, à partir de son coin haut-gauche.
  void texte(
    String t,
    Offset haut, {
    required Color couleur,
    double taille = 13,
    bool gras = false,
    bool italique = false,
    String ancre = 'start',
  }) {
    if (t.trim().isEmpty) return;
    _corps.writeln(
      '<text x="${_n(haut.dx)}" y="${_n(haut.dy + taille)}" '
      'font-size="${_n(taille)}" text-anchor="$ancre"'
      '${gras ? ' font-weight="700"' : ''}'
      '${italique ? ' font-style="italic"' : ''} '
      'fill="${EcrivainSvg.couleur(couleur)}">${echapper(t)}</text>',
    );
  }

  /// Texte coupé en lignes de [largeur] (approximation : largeur moyenne
  /// d'un caractère), au plus [hauteur] de haut. Renvoie la hauteur
  /// utilisée.
  double paragraphe(
    String t,
    Offset haut,
    double largeur,
    double hauteur, {
    required Color couleur,
    double taille = 13,
    bool gras = false,
  }) {
    final int parLigne = math.max(4, (largeur / (taille * 0.55)).floor());
    final double interligne = taille * 1.35;
    double y = 0;
    for (final String brut in t.split('\n')) {
      final List<String> mots = brut.split(' ');
      String ligne = '';
      void sortir() {
        if (y + interligne > hauteur) return;
        texte(
          ligne,
          haut + Offset(0, y),
          couleur: couleur,
          taille: taille,
          gras: gras,
        );
        y += interligne;
        ligne = '';
      }

      for (final String m in mots) {
        if (ligne.isNotEmpty && ligne.length + 1 + m.length > parLigne) {
          sortir();
        }
        ligne = ligne.isEmpty ? m : '$ligne $m';
      }
      sortir();
      if (y + interligne > hauteur) break;
    }
    return y;
  }

  /// Image liée par son chemin (relatif au fichier SVG).
  void image(String href, Rect r) => _corps.writeln(
    '<image href="${echapper(href)}" x="${_n(r.left)}" y="${_n(r.top)}" '
    'width="${_n(r.width)}" height="${_n(r.height)}" '
    'preserveAspectRatio="xMidYMid slice"/>',
  );

  /// Document complet.
  String fin() {
    final StringBuffer b = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln(
        '<svg xmlns="http://www.w3.org/2000/svg" '
        'width="${_n(zone.width)}" height="${_n(zone.height)}" '
        'viewBox="${_n(zone.left)} ${_n(zone.top)} ${_n(zone.width)} '
        '${_n(zone.height)}" font-family="Manrope, Inter, Arial, sans-serif">',
      );
    final Color? f = fond;
    if (f != null) {
      final Rect r = zone.inflate(1);
      b.writeln(
        '<rect x="${_n(r.left)}" y="${_n(r.top)}" width="${_n(r.width)}" '
        'height="${_n(r.height)}" fill="${couleur(f)}"/>',
      );
    }
    b
      ..write(_corps)
      ..writeln('</svg>');
    return b.toString();
  }
}
