// Les dessins se lisent mieux appel par appel qu'en cascades.
// ignore_for_file: cascade_invocations

// Génère le pack de tampons de départ (dessins originaux, CC0) :
//
//   flutter test tool/pack_tampons/generer_pack_test.dart
//
// Écrit assets/cartes/packs/depart/manifest.json et images/*.png. Chaque
// tampon est dessiné ici, à la main, avec des variations tirées d'une
// graine fixe : relancer le script redonne les mêmes images.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

const String _dossier = 'assets/cartes/packs/depart';

/// Les images sont rendues au double de leur taille sur la carte.
const double _rendu = 2;

const ui.Color _encre = ui.Color(0xFF3B2A1A);

ui.Paint _trait([double l = 1.6]) => ui.Paint()
  ..style = ui.PaintingStyle.stroke
  ..strokeWidth = l
  ..strokeJoin = ui.StrokeJoin.round
  ..strokeCap = ui.StrokeCap.round
  ..color = _encre;

ui.Paint _plein(ui.Color c) => ui.Paint()..color = c;

/// Teinte un peu variée autour de [c].
ui.Color _varier(math.Random r, ui.Color c, [double ampleur = 0.08]) {
  // Surtout la luminosité ; la teinte bouge à peine.
  final double l = (r.nextDouble() * 2 - 1) * ampleur;
  double v(double x) =>
      (x + l + (r.nextDouble() * 2 - 1) * ampleur * 0.2).clamp(0.0, 1.0);
  return ui.Color.from(alpha: 1, red: v(c.r), green: v(c.g), blue: v(c.b));
}

typedef Dessin = void Function(ui.Canvas c, math.Random r, ui.Size s);

class _Tampon {
  const new(this.id, this.nom, this.categorie, this.taille, this.dessin);
  final String id;
  final String nom;
  final String categorie;
  final ui.Size taille;
  final Dessin dessin;
}

// --- Formes ---------------------------------------------------------------

void _montagne(ui.Canvas c, math.Random r, ui.Size s, {bool neige = false}) {
  final double w = s.width;
  final double h = s.height;
  final double sommetX = w * (0.4 + r.nextDouble() * 0.2);
  final double sommetY = h * (0.08 + r.nextDouble() * 0.12);
  final ui.Offset g = ui.Offset(w * 0.06, h * 0.92);
  final ui.Offset d = ui.Offset(w * 0.94, h * 0.92);
  final ui.Path profil = ui.Path()
    ..moveTo(g.dx, g.dy)
    ..lineTo(sommetX - w * 0.1, sommetY + h * 0.25)
    ..lineTo(sommetX - w * 0.04, sommetY + h * 0.18)
    ..lineTo(sommetX, sommetY)
    ..lineTo(sommetX + w * 0.12, sommetY + h * 0.3)
    ..lineTo(sommetX + w * 0.18, sommetY + h * 0.26)
    ..lineTo(d.dx, d.dy)
    ..close();
  c.drawPath(profil, _plein(_varier(r, const ui.Color(0xFFD9C7A1))));
  // Versant à l'ombre.
  final ui.Path ombre = ui.Path()
    ..moveTo(sommetX, sommetY)
    ..lineTo(sommetX + w * 0.12, sommetY + h * 0.3)
    ..lineTo(sommetX + w * 0.18, sommetY + h * 0.26)
    ..lineTo(d.dx, d.dy)
    ..lineTo(sommetX + w * 0.02, d.dy)
    ..close();
  c.drawPath(ombre, _plein(_varier(r, const ui.Color(0xFFA48F6A))));
  if (neige) {
    final ui.Path calotte = ui.Path()
      ..moveTo(sommetX, sommetY)
      ..lineTo(sommetX - w * 0.1, sommetY + h * 0.22)
      ..lineTo(sommetX - w * 0.03, sommetY + h * 0.17)
      ..lineTo(sommetX + w * 0.03, sommetY + h * 0.24)
      ..lineTo(sommetX + w * 0.1, sommetY + h * 0.22)
      ..close();
    c.drawPath(calotte, _plein(const ui.Color(0xFFF7F4EC)));
  }
  // Hachures du versant.
  for (int i = 0; i < 4; i++) {
    final double t = 0.3 + i * 0.15;
    c.drawLine(
      ui.Offset(sommetX + w * 0.05 * (i + 1), sommetY + h * t),
      ui.Offset(
        sommetX + w * 0.05 * (i + 1) + w * 0.06,
        sommetY + h * t + h * 0.12,
      ),
      _trait(1),
    );
  }
  c.drawPath(profil, _trait());
}

void _chaine(ui.Canvas c, math.Random r, ui.Size s, {bool neige = false}) {
  final int n = 2 + r.nextInt(3);
  for (int i = 0; i < n; i++) {
    final double l = s.width / n * 1.5;
    final double x = i * (s.width - l) / math.max(1, n - 1);
    final double hauteur = s.height * (0.7 + r.nextDouble() * 0.3);
    c.save();
    c.translate(x, s.height - hauteur);
    _montagne(c, r, ui.Size(l, hauteur), neige: neige && r.nextBool());
    c.restore();
  }
}

void _colline(ui.Canvas c, math.Random r, ui.Size s) {
  final int n = 1 + r.nextInt(3);
  for (int i = 0; i < n; i++) {
    final double w = s.width * (0.55 + r.nextDouble() * 0.35);
    final double x = r.nextDouble() * (s.width - w);
    final double h = s.height * (0.35 + r.nextDouble() * 0.35);
    final ui.Rect rect = ui.Rect.fromLTWH(x, s.height - h, w, h * 2);
    final ui.Path p = ui.Path()..addArc(rect, math.pi, math.pi);
    c.drawPath(p, _plein(_varier(r, const ui.Color(0xFFCBC58F))));
    c.drawPath(p, _trait());
    for (int k = 0; k < 3; k++) {
      final double hx = x + w * (0.55 + k * 0.1);
      c.drawLine(
        ui.Offset(hx, s.height - h * (0.55 - k * 0.1)),
        ui.Offset(hx + w * 0.05, s.height - h * (0.35 - k * 0.1)),
        _trait(1),
      );
    }
  }
}

void _feuillu(ui.Canvas c, math.Random r, ui.Size s, {double echelle = 1}) {
  final double w = s.width * echelle;
  final double cx = s.width / 2;
  final double bas = s.height * 0.95;
  c.drawLine(
    ui.Offset(cx, bas),
    ui.Offset(cx, bas - s.height * 0.35 * echelle),
    _trait(2.4 * echelle)..color = const ui.Color(0xFF6B4A2B),
  );
  final ui.Color vert = _varier(r, const ui.Color(0xFF7FA05A));
  final ui.Offset centre = ui.Offset(cx, bas - s.height * 0.55 * echelle);
  final ui.Path couronne = ui.Path();
  for (int i = 0; i < 6; i++) {
    final double a = i / 6 * math.pi * 2 + r.nextDouble() * 0.4;
    couronne.addOval(
      ui.Rect.fromCircle(
        center: centre + ui.Offset(math.cos(a), math.sin(a) * 0.8) * w * 0.17,
        radius: w * (0.16 + r.nextDouble() * 0.05),
      ),
    );
  }
  c.drawPath(couronne, _plein(vert));
  c.drawPath(couronne, _trait(1.2));
  c.drawCircle(
    centre + ui.Offset(-w * 0.08, -w * 0.08),
    w * 0.06,
    _plein(const ui.Color(0x55FFFFFF)),
  );
}

void _conifere(ui.Canvas c, math.Random r, ui.Size s, {double echelle = 1}) {
  final double cx = s.width / 2;
  final double bas = s.height * 0.95;
  final double h = s.height * 0.85 * echelle;
  final double w = s.width * 0.55 * echelle;
  final ui.Color vert = _varier(r, const ui.Color(0xFF4E7A4A));
  for (int etage = 0; etage < 3; etage++) {
    final double haut = bas - h + etage * h * 0.22;
    final double base = bas - h * 0.15 - (2 - etage) * h * 0.18;
    final double l = w * (0.55 + etage * 0.22);
    final ui.Path p = ui.Path()
      ..moveTo(cx, haut)
      ..lineTo(cx + l / 2, base)
      ..lineTo(cx - l / 2, base)
      ..close();
    c.drawPath(p, _plein(vert));
    c.drawPath(p, _trait(1.2));
  }
  c.drawLine(
    ui.Offset(cx, bas),
    ui.Offset(cx, bas - h * 0.15),
    _trait(2 * echelle)..color = const ui.Color(0xFF6B4A2B),
  );
}

void _palmier(ui.Canvas c, math.Random r, ui.Size s) {
  final double courbe = (r.nextDouble() - 0.5) * s.width * 0.4;
  final ui.Offset bas = ui.Offset(s.width / 2, s.height * 0.95);
  final ui.Offset haut = ui.Offset(s.width / 2 + courbe, s.height * 0.3);
  final ui.Path tronc = ui.Path()
    ..moveTo(bas.dx, bas.dy)
    ..quadraticBezierTo(bas.dx, (bas.dy + haut.dy) / 2, haut.dx, haut.dy);
  c.drawPath(tronc, _trait(3)..color = const ui.Color(0xFF8A6A42));
  c.drawPath(tronc, _trait(1));
  final ui.Color vert = _varier(r, const ui.Color(0xFF6E9A4E));
  for (int i = 0; i < 6; i++) {
    final double a = -math.pi / 2 + (i - 2.5) * 0.55;
    final ui.Offset bout =
        haut +
        ui.Offset(math.cos(a), math.sin(a) * 0.6 + 0.35) * s.width * 0.38;
    final ui.Path feuille = ui.Path()
      ..moveTo(haut.dx, haut.dy)
      ..quadraticBezierTo(
        (haut.dx + bout.dx) / 2,
        math.min(haut.dy, bout.dy) - s.height * 0.08,
        bout.dx,
        bout.dy,
      );
    c.drawPath(feuille, _trait(4)..color = vert);
    c.drawPath(feuille, _trait(1));
  }
}

void _foret(ui.Canvas c, math.Random r, ui.Size s, {bool coniferes = false}) {
  final int n = 5 + r.nextInt(5);
  final List<ui.Offset> places = <ui.Offset>[
    for (int i = 0; i < n; i++)
      ui.Offset(
        r.nextDouble() * s.width * 0.7,
        s.height * 0.25 + r.nextDouble() * s.height * 0.45,
      ),
  ]..sort((ui.Offset a, ui.Offset b) => a.dy.compareTo(b.dy));
  for (final ui.Offset o in places) {
    c.save();
    c.translate(o.dx, o.dy);
    final ui.Size petit = ui.Size(s.width * 0.42, s.height * 0.42);
    if (coniferes || (r.nextDouble() < 0.3)) {
      _conifere(c, r, petit);
    } else {
      _feuillu(c, r, petit);
    }
    c.restore();
  }
}

void _maison(
  ui.Canvas c,
  math.Random r,
  ui.Offset bas,
  double l, {
  ui.Color? mur,
  ui.Color? toit,
}) {
  final double h = l * 0.6;
  final ui.Rect corps = ui.Rect.fromLTWH(bas.dx - l / 2, bas.dy - h, l, h);
  c.drawRect(corps, _plein(mur ?? _varier(r, const ui.Color(0xFFEDE2C8))));
  c.drawRect(corps, _trait(1));
  final ui.Path t = ui.Path()
    ..moveTo(corps.left - l * 0.1, corps.top)
    ..lineTo(bas.dx, corps.top - l * 0.5)
    ..lineTo(corps.right + l * 0.1, corps.top)
    ..close();
  c.drawPath(t, _plein(toit ?? _varier(r, const ui.Color(0xFFB0573C))));
  c.drawPath(t, _trait(1));
  c.drawRect(
    ui.Rect.fromLTWH(bas.dx - l * 0.1, bas.dy - h * 0.5, l * 0.2, h * 0.5),
    _plein(_encre),
  );
}

void _tour(ui.Canvas c, math.Random r, ui.Offset bas, double l, double h) {
  final ui.Rect corps = ui.Rect.fromLTWH(bas.dx - l / 2, bas.dy - h, l, h);
  c.drawRect(corps, _plein(_varier(r, const ui.Color(0xFFD8CFBF))));
  c.drawRect(corps, _trait(1.2));
  // Créneaux.
  final double cr = l / 5;
  for (int i = 0; i < 5; i += 2) {
    final ui.Rect k = ui.Rect.fromLTWH(
      corps.left + i * cr,
      corps.top - cr,
      cr,
      cr,
    );
    c.drawRect(k, _plein(_varier(r, const ui.Color(0xFFD8CFBF))));
    c.drawRect(k, _trait(1));
  }
  c.drawRect(
    ui.Rect.fromLTWH(
      bas.dx - l * 0.12,
      corps.top + h * 0.25,
      l * 0.24,
      h * 0.18,
    ),
    _plein(_encre),
  );
}

void _ville(ui.Canvas c, math.Random r, ui.Size s, {int maisons = 7}) {
  final ui.Rect enceinte = ui.Rect.fromLTWH(
    s.width * 0.08,
    s.height * 0.35,
    s.width * 0.84,
    s.height * 0.55,
  );
  if (maisons > 5) {
    c.drawOval(enceinte, _plein(const ui.Color(0x22000000)));
    c.drawOval(enceinte, _trait(2));
  }
  final List<ui.Offset> places = <ui.Offset>[
    for (int i = 0; i < maisons; i++)
      ui.Offset(
        enceinte.left + enceinte.width * (0.2 + r.nextDouble() * 0.6),
        enceinte.top + enceinte.height * (0.35 + r.nextDouble() * 0.55),
      ),
  ]..sort((ui.Offset a, ui.Offset b) => a.dy.compareTo(b.dy));
  for (final ui.Offset o in places) {
    _maison(
      c,
      r,
      o,
      s.width * (0.12 + r.nextDouble() * 0.06) * (maisons > 5 ? 1 : 1.7),
    );
  }
  if (maisons > 5) {
    _tour(
      c,
      r,
      ui.Offset(s.width * 0.5, s.height * 0.62),
      s.width * 0.14,
      s.height * 0.4,
    );
  }
}

void _chateau(ui.Canvas c, math.Random r, ui.Size s) {
  final double bas = s.height * 0.92;
  final ui.Rect mur = ui.Rect.fromLTWH(
    s.width * 0.18,
    bas - s.height * 0.32,
    s.width * 0.64,
    s.height * 0.32,
  );
  c.drawRect(mur, _plein(_varier(r, const ui.Color(0xFFD8CFBF))));
  c.drawRect(mur, _trait(1.4));
  _tour(c, r, ui.Offset(s.width * 0.2, bas), s.width * 0.16, s.height * 0.45);
  _tour(c, r, ui.Offset(s.width * 0.8, bas), s.width * 0.16, s.height * 0.45);
  _tour(c, r, ui.Offset(s.width * 0.5, bas), s.width * 0.22, s.height * 0.68);
  // Bannière.
  final ui.Offset mat = ui.Offset(s.width * 0.5, bas - s.height * 0.8);
  c.drawLine(mat, mat + ui.Offset(0, s.height * 0.14), _trait(1.2));
  final ui.Path drapeau = ui.Path()
    ..moveTo(mat.dx, mat.dy)
    ..lineTo(mat.dx + s.width * 0.16, mat.dy + s.height * 0.03)
    ..lineTo(mat.dx, mat.dy + s.height * 0.07)
    ..close();
  c.drawPath(drapeau, _plein(_varier(r, const ui.Color(0xFFB0573C), 0.2)));
  c.drawPath(drapeau, _trait(1));
  c.drawArc(
    ui.Rect.fromLTWH(
      s.width * 0.42,
      bas - s.height * 0.16,
      s.width * 0.16,
      s.height * 0.3,
    ),
    math.pi,
    math.pi,
    true,
    _plein(_encre),
  );
}

void _ruine(ui.Canvas c, math.Random r, ui.Size s) {
  final int n = 3 + r.nextInt(3);
  for (int i = 0; i < n; i++) {
    final double x = s.width * (0.1 + i * 0.8 / n);
    final double h = s.height * (0.2 + r.nextDouble() * 0.5);
    final double l = s.width * (0.08 + r.nextDouble() * 0.08);
    final ui.Path p = ui.Path()
      ..moveTo(x, s.height * 0.9)
      ..lineTo(x, s.height * 0.9 - h)
      ..lineTo(x + l * 0.4, s.height * 0.9 - h + l * 0.5)
      ..lineTo(x + l * 0.7, s.height * 0.9 - h * 0.8)
      ..lineTo(x + l, s.height * 0.9 - h * 0.85)
      ..lineTo(x + l, s.height * 0.9)
      ..close();
    c.drawPath(p, _plein(_varier(r, const ui.Color(0xFFCFC3AE))));
    c.drawPath(p, _trait(1.2));
  }
  for (int i = 0; i < 6; i++) {
    c.drawCircle(
      ui.Offset(
        r.nextDouble() * s.width,
        s.height * (0.88 + r.nextDouble() * 0.08),
      ),
      s.width * 0.02,
      _plein(const ui.Color(0xFF8A7F6C)),
    );
  }
}

void _navire(ui.Canvas c, math.Random r, ui.Size s, {int mats = 1}) {
  final double bas = s.height * 0.85;
  final ui.Path coque = ui.Path()
    ..moveTo(s.width * 0.08, bas - s.height * 0.12)
    ..lineTo(s.width * 0.92, bas - s.height * 0.14)
    ..quadraticBezierTo(s.width * 0.8, bas, s.width * 0.5, bas)
    ..quadraticBezierTo(
      s.width * 0.2,
      bas,
      s.width * 0.08,
      bas - s.height * 0.12,
    )
    ..close();
  c.drawPath(coque, _plein(_varier(r, const ui.Color(0xFF8A5A34))));
  c.drawPath(coque, _trait(1.4));
  for (int m = 0; m < mats; m++) {
    final double x = s.width * (mats == 1 ? 0.5 : 0.32 + m * 0.36 / (mats - 1));
    final double haut = s.height * (0.08 + (m == mats ~/ 2 ? 0 : 0.1));
    c.drawLine(
      ui.Offset(x, bas - s.height * 0.12),
      ui.Offset(x, haut),
      _trait(1.4),
    );
    final ui.Path voile = ui.Path()
      ..moveTo(x - s.width * 0.14, haut + s.height * 0.08)
      ..quadraticBezierTo(
        x,
        haut + s.height * 0.02,
        x + s.width * 0.14,
        haut + s.height * 0.08,
      )
      ..lineTo(x + s.width * 0.16, bas - s.height * 0.26)
      ..quadraticBezierTo(
        x,
        bas - s.height * 0.32,
        x - s.width * 0.16,
        bas - s.height * 0.26,
      )
      ..close();
    c.drawPath(voile, _plein(_varier(r, const ui.Color(0xFFF1E9D6), 0.04)));
    c.drawPath(voile, _trait(1.1));
  }
  // Vagues.
  for (int i = 0; i < 3; i++) {
    final double x = s.width * (0.15 + i * 0.3);
    c.drawArc(
      ui.Rect.fromLTWH(
        x,
        bas + s.height * 0.02,
        s.width * 0.12,
        s.height * 0.08,
      ),
      math.pi,
      math.pi,
      false,
      _trait(1),
    );
  }
}

void _rocher(ui.Canvas c, math.Random r, ui.Size s) {
  final int n = 1 + r.nextInt(3);
  for (int k = 0; k < n; k++) {
    final ui.Offset centre = ui.Offset(
      s.width * (0.3 + r.nextDouble() * 0.4),
      s.height * (0.55 + r.nextDouble() * 0.25),
    );
    final double rayon = s.width * (0.15 + r.nextDouble() * 0.15);
    final ui.Path p = ui.Path();
    for (int i = 0; i < 7; i++) {
      final double a = i / 7 * math.pi * 2;
      final double l = rayon * (0.7 + r.nextDouble() * 0.4);
      final ui.Offset o =
          centre + ui.Offset(math.cos(a) * l, math.sin(a) * l * 0.7);
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    p.close();
    c.drawPath(p, _plein(_varier(r, const ui.Color(0xFFA9A193))));
    c.drawPath(p, _trait(1.2));
  }
}

// --- Sahel et savane -------------------------------------------------------

void _baobab(ui.Canvas c, math.Random r, ui.Size s) {
  final double cx = s.width / 2;
  final double bas = s.height * 0.95;
  final double l = s.width * (0.22 + r.nextDouble() * 0.08);
  final double haut = s.height * (0.42 + r.nextDouble() * 0.1);
  final ui.Path tronc = ui.Path()
    ..moveTo(cx - l * 0.6, bas)
    ..quadraticBezierTo(cx - l * 0.75, (bas + haut) / 2, cx - l * 0.35, haut)
    ..lineTo(cx + l * 0.35, haut)
    ..quadraticBezierTo(cx + l * 0.75, (bas + haut) / 2, cx + l * 0.6, bas)
    ..close();
  c.drawPath(tronc, _plein(_varier(r, const ui.Color(0xFFB59A7E))));
  c.drawPath(tronc, _trait(1.4));
  final ui.Color vert = _varier(r, const ui.Color(0xFF8C9A52));
  for (int i = 0; i < 5; i++) {
    final double a = -math.pi / 2 + (i - 2) * 0.5;
    final ui.Offset bout =
        ui.Offset(cx, haut) +
        ui.Offset(math.cos(a), math.sin(a)) *
            s.width *
            (0.25 + r.nextDouble() * 0.1);
    c.drawLine(
      ui.Offset(cx, haut + 2),
      bout,
      _trait(2.4)..color = const ui.Color(0xFF8C735A),
    );
    c.drawLine(ui.Offset(cx, haut + 2), bout, _trait(0.8));
    c.drawCircle(bout, s.width * 0.07, _plein(vert));
    c.drawCircle(bout, s.width * 0.07, _trait(1));
  }
}

void _acacia(ui.Canvas c, math.Random r, ui.Size s) {
  final double cx = s.width / 2;
  final double bas = s.height * 0.95;
  final double haut = s.height * 0.45;
  final ui.Path tronc = ui.Path()
    ..moveTo(cx, bas)
    ..quadraticBezierTo(
      cx + s.width * 0.05,
      (bas + haut) / 2,
      cx - s.width * 0.02,
      haut,
    );
  c.drawPath(tronc, _trait(2.6)..color = const ui.Color(0xFF6B4A2B));
  final ui.Rect couronne = ui.Rect.fromCenter(
    center: ui.Offset(cx, haut - s.height * 0.05),
    width: s.width * (0.8 + r.nextDouble() * 0.15),
    height: s.height * 0.16,
  );
  c.drawOval(couronne, _plein(_varier(r, const ui.Color(0xFF8FA35A))));
  c.drawOval(couronne, _trait(1.2));
}

void _case(ui.Canvas c, math.Random r, ui.Offset bas, double l) {
  final double h = l * 0.45;
  final ui.Rect mur = ui.Rect.fromLTWH(bas.dx - l / 2, bas.dy - h, l, h);
  c.drawRect(mur, _plein(_varier(r, const ui.Color(0xFFC98E5C))));
  c.drawRect(mur, _trait(1));
  final ui.Path toit = ui.Path()
    ..moveTo(bas.dx - l * 0.62, mur.top + l * 0.04)
    ..lineTo(bas.dx, mur.top - l * 0.62)
    ..lineTo(bas.dx + l * 0.62, mur.top + l * 0.04)
    ..close();
  c.drawPath(toit, _plein(_varier(r, const ui.Color(0xFFD9B76A))));
  for (int i = 1; i < 5; i++) {
    c.drawLine(
      ui.Offset(bas.dx, mur.top - l * 0.62),
      ui.Offset(bas.dx - l * 0.62 + i * l * 0.25, mur.top + l * 0.04),
      _trait(0.6),
    );
  }
  c.drawPath(toit, _trait(1));
  c.drawArc(
    ui.Rect.fromLTWH(bas.dx - l * 0.1, bas.dy - h * 0.7, l * 0.2, h * 1.4),
    math.pi,
    math.pi,
    true,
    _plein(_encre),
  );
}

void _grenier(ui.Canvas c, math.Random r, ui.Offset bas, double l) {
  // Sur pilotis de pierre, toit de paille pointu.
  for (final double dx in <double>[-0.3, 0.3]) {
    c.drawRect(
      ui.Rect.fromLTWH(
        bas.dx + l * dx - l * 0.06,
        bas.dy - l * 0.18,
        l * 0.12,
        l * 0.18,
      ),
      _plein(const ui.Color(0xFF8A7F6C)),
    );
  }
  final ui.Rect corps = ui.Rect.fromLTWH(
    bas.dx - l * 0.4,
    bas.dy - l * 0.75,
    l * 0.8,
    l * 0.58,
  );
  c.drawRRect(
    ui.RRect.fromRectAndRadius(corps, ui.Radius.circular(l * 0.12)),
    _plein(_varier(r, const ui.Color(0xFFBF8455))),
  );
  c.drawRRect(
    ui.RRect.fromRectAndRadius(corps, ui.Radius.circular(l * 0.12)),
    _trait(1),
  );
  final ui.Path toit = ui.Path()
    ..moveTo(bas.dx - l * 0.55, corps.top + l * 0.06)
    ..lineTo(bas.dx, corps.top - l * 0.7)
    ..lineTo(bas.dx + l * 0.55, corps.top + l * 0.06)
    ..close();
  c.drawPath(toit, _plein(_varier(r, const ui.Color(0xFFE0C27A))));
  c.drawPath(toit, _trait(1));
  c.drawRect(
    ui.Rect.fromLTWH(
      bas.dx - l * 0.08,
      corps.top + l * 0.15,
      l * 0.16,
      l * 0.16,
    ),
    _plein(_encre),
  );
}

void _mosquee(ui.Canvas c, math.Random r, ui.Size s) {
  // Architecture de terre crue : façade à contreforts, pinacles et
  // torons (pièces de bois qui dépassent).
  final ui.Color banco = _varier(r, const ui.Color(0xFFC08A5A), 0.05);
  final double bas = s.height * 0.92;
  final ui.Rect facade = ui.Rect.fromLTWH(
    s.width * 0.12,
    bas - s.height * 0.42,
    s.width * 0.76,
    s.height * 0.42,
  );
  c.drawRect(facade, _plein(banco));
  c.drawRect(facade, _trait(1.4));
  const int tours = 3;
  for (int i = 0; i < tours; i++) {
    final double x = facade.left + facade.width * (0.12 + i * 0.38);
    final double h = s.height * (i == 1 ? 0.78 : 0.6);
    final ui.Path tour = ui.Path()
      ..moveTo(x - s.width * 0.07, bas - s.height * 0.2)
      ..lineTo(x - s.width * 0.05, bas - h)
      ..quadraticBezierTo(
        x,
        bas - h - s.height * 0.08,
        x + s.width * 0.05,
        bas - h,
      )
      ..lineTo(x + s.width * 0.07, bas - s.height * 0.2)
      ..close();
    c.drawPath(tour, _plein(banco));
    c.drawPath(tour, _trait(1.2));
    for (int k = 0; k < 3; k++) {
      final double y = bas - h + s.height * (0.12 + k * 0.14);
      c.drawLine(
        ui.Offset(x - s.width * 0.08, y),
        ui.Offset(x + s.width * 0.08, y),
        _trait(1.1),
      );
    }
  }
  for (int k = 0; k < 4; k++) {
    final double y = facade.top + facade.height * (0.2 + k * 0.2);
    for (int i = 0; i < 6; i++) {
      final double x = facade.left + facade.width * (0.08 + i * 0.17);
      c.drawLine(ui.Offset(x, y), ui.Offset(x + s.width * 0.03, y), _trait(1));
    }
  }
  c.drawArc(
    ui.Rect.fromLTWH(
      s.width * 0.44,
      bas - s.height * 0.18,
      s.width * 0.12,
      s.height * 0.3,
    ),
    math.pi,
    math.pi,
    true,
    _plein(_encre),
  );
}

void _falaise(ui.Canvas c, math.Random r, ui.Size s) {
  final ui.Path dessus = ui.Path()..moveTo(0, s.height * 0.35);
  final ui.Path face = ui.Path()..moveTo(0, s.height * 0.35);
  const int n = 8;
  final List<ui.Offset> bord = <ui.Offset>[
    for (int i = 0; i <= n; i++)
      ui.Offset(s.width * i / n, s.height * (0.3 + r.nextDouble() * 0.1)),
  ];
  for (final ui.Offset o in bord) {
    dessus.lineTo(o.dx, o.dy);
    face.lineTo(o.dx, o.dy);
  }
  face
    ..lineTo(s.width, s.height * 0.85)
    ..lineTo(0, s.height * 0.85)
    ..close();
  c.drawPath(face, _plein(_varier(r, const ui.Color(0xFFB07A4E))));
  // Strates.
  for (int k = 1; k < 4; k++) {
    final double y = s.height * (0.35 + k * 0.12);
    final ui.Path strate = ui.Path()..moveTo(0, y);
    for (int i = 1; i <= n; i++) {
      strate.lineTo(
        s.width * i / n,
        y + (r.nextDouble() - 0.5) * s.height * 0.04,
      );
    }
    c.drawPath(strate, _trait(0.9));
  }
  for (int i = 0; i < n; i++) {
    final double x = s.width * (i + 0.5) / n;
    c.drawLine(
      ui.Offset(x, s.height * 0.42),
      ui.Offset(x + s.width * 0.02, s.height * 0.8),
      _trait(0.7),
    );
  }
  c.drawPath(face, _trait(1.4));
  c.drawPath(dessus, _trait(2));
}

void _fleuve(ui.Canvas c, math.Random r, ui.Size s, {bool coude = false}) {
  final ui.Path p = ui.Path()
    ..moveTo(0, s.height * (0.4 + r.nextDouble() * 0.2));
  if (coude) {
    p.quadraticBezierTo(
      s.width * 0.6,
      s.height * 0.5,
      s.width * 0.55,
      s.height,
    );
  } else {
    p.cubicTo(
      s.width * 0.33,
      s.height * (0.2 + r.nextDouble() * 0.6),
      s.width * 0.66,
      s.height * (0.2 + r.nextDouble() * 0.6),
      s.width,
      s.height * (0.4 + r.nextDouble() * 0.2),
    );
  }
  final double l = s.height * (0.16 + r.nextDouble() * 0.08);
  c.drawPath(p, _trait(l + 3));
  c.drawPath(p, _trait(l)..color = const ui.Color(0xFF6FA8B8));
  c.drawPath(p, _trait(l * 0.3)..color = const ui.Color(0x55FFFFFF));
}

void _puits(ui.Canvas c, math.Random r, ui.Size s) {
  final ui.Rect margelle = ui.Rect.fromCenter(
    center: ui.Offset(s.width / 2, s.height * 0.72),
    width: s.width * 0.6,
    height: s.height * 0.3,
  );
  c.drawOval(margelle, _plein(const ui.Color(0xFFBFA27E)));
  c.drawOval(margelle, _trait(1.4));
  c.drawOval(
    margelle.deflate(s.width * 0.08),
    _plein(const ui.Color(0xFF3E5E6A)),
  );
  c.drawLine(
    ui.Offset(s.width * 0.25, s.height * 0.7),
    ui.Offset(s.width * 0.25, s.height * 0.2),
    _trait(2),
  );
  c.drawLine(
    ui.Offset(s.width * 0.75, s.height * 0.7),
    ui.Offset(s.width * 0.75, s.height * 0.2),
    _trait(2),
  );
  c.drawLine(
    ui.Offset(s.width * 0.2, s.height * 0.22),
    ui.Offset(s.width * 0.8, s.height * 0.22),
    _trait(2),
  );
}

void _phare(ui.Canvas c, math.Random r, ui.Size s) {
  final double bas = s.height * 0.92;
  final ui.Path tour = ui.Path()
    ..moveTo(s.width * 0.36, bas)
    ..lineTo(s.width * 0.42, s.height * 0.25)
    ..lineTo(s.width * 0.58, s.height * 0.25)
    ..lineTo(s.width * 0.64, bas)
    ..close();
  c.drawPath(tour, _plein(const ui.Color(0xFFF1ECE0)));
  for (int k = 0; k < 3; k++) {
    final double y = s.height * (0.4 + k * 0.17);
    c.drawRect(
      ui.Rect.fromLTWH(s.width * 0.38, y, s.width * 0.24, s.height * 0.07),
      _plein(_varier(r, const ui.Color(0xFFB0573C))),
    );
  }
  c.drawPath(tour, _trait(1.4));
  c.drawCircle(
    ui.Offset(s.width * 0.5, s.height * 0.18),
    s.width * 0.08,
    _plein(const ui.Color(0xFFF2C14E)),
  );
  c.drawCircle(
    ui.Offset(s.width * 0.5, s.height * 0.18),
    s.width * 0.08,
    _trait(1.2),
  );
}

void _pont(ui.Canvas c, math.Random r, ui.Size s) {
  final ui.Path tablier = ui.Path()
    ..moveTo(0, s.height * 0.5)
    ..quadraticBezierTo(s.width / 2, s.height * 0.3, s.width, s.height * 0.5)
    ..lineTo(s.width, s.height * 0.62)
    ..quadraticBezierTo(s.width / 2, s.height * 0.42, 0, s.height * 0.62)
    ..close();
  c.drawPath(tablier, _plein(_varier(r, const ui.Color(0xFFC9B79A))));
  c.drawPath(tablier, _trait(1.4));
  for (int i = 0; i < 3; i++) {
    final double x = s.width * (0.15 + i * 0.3);
    c.drawArc(
      ui.Rect.fromLTWH(x, s.height * 0.52, s.width * 0.2, s.height * 0.3),
      math.pi,
      math.pi,
      false,
      _trait(1.2),
    );
  }
}

void _tente(ui.Canvas c, math.Random r, ui.Size s) {
  final ui.Path t = ui.Path()
    ..moveTo(s.width * 0.1, s.height * 0.85)
    ..quadraticBezierTo(
      s.width * 0.3,
      s.height * 0.35,
      s.width * 0.5,
      s.height * 0.3,
    )
    ..quadraticBezierTo(
      s.width * 0.7,
      s.height * 0.35,
      s.width * 0.9,
      s.height * 0.85,
    )
    ..close();
  c.drawPath(t, _plein(_varier(r, const ui.Color(0xFFD9C3A0))));
  c.drawPath(t, _trait(1.4));
  c.drawLine(
    ui.Offset(s.width * 0.5, s.height * 0.3),
    ui.Offset(s.width * 0.5, s.height * 0.85),
    _trait(1),
  );
}

void _oasis(ui.Canvas c, math.Random r, ui.Size s) {
  c.drawOval(
    ui.Rect.fromCenter(
      center: ui.Offset(s.width / 2, s.height * 0.78),
      width: s.width * 0.7,
      height: s.height * 0.22,
    ),
    _plein(const ui.Color(0xFF6FA8B8)),
  );
  c.drawOval(
    ui.Rect.fromCenter(
      center: ui.Offset(s.width / 2, s.height * 0.78),
      width: s.width * 0.7,
      height: s.height * 0.22,
    ),
    _trait(1.2),
  );
  for (final double x in <double>[0.1, 0.45]) {
    c.save();
    c.translate(s.width * x, s.height * 0.05);
    _palmier(c, r, ui.Size(s.width * 0.45, s.height * 0.75));
    c.restore();
  }
}

// --- Catalogue -------------------------------------------------------------

List<_Tampon> _catalogue() {
  final List<_Tampon> t = <_Tampon>[];
  void serie(
    String id,
    String nom,
    String categorie,
    int n,
    ui.Size taille,
    Dessin d,
  ) {
    for (int i = 1; i <= n; i++) {
      t.add(_Tampon('$id-$i', nom, categorie, taille, d));
    }
  }

  const ui.Size carre = ui.Size(96, 96);
  const ui.Size large = ui.Size(160, 96);
  serie('montagne', 'Montagne', 'montagnes', 10, carre, _montagne);
  serie(
    'montagne-enneigee',
    'Montagne enneigée',
    'montagnes',
    8,
    carre,
    (ui.Canvas c, math.Random r, ui.Size s) => _montagne(c, r, s, neige: true),
  );
  serie('chaine', 'Chaîne de montagnes', 'montagnes', 8, large, _chaine);
  serie(
    'chaine-enneigee',
    'Chaîne enneigée',
    'montagnes',
    4,
    large,
    (ui.Canvas c, math.Random r, ui.Size s) => _chaine(c, r, s, neige: true),
  );
  serie('colline', 'Collines', 'collines', 10, const ui.Size(96, 64), _colline);
  serie('feuillu', 'Arbre', 'arbres', 12, const ui.Size(64, 80), _feuillu);
  serie('conifere', 'Conifère', 'arbres', 10, const ui.Size(56, 80), _conifere);
  serie('palmier', 'Palmier', 'arbres', 6, const ui.Size(64, 80), _palmier);
  serie('foret', 'Bosquet', 'forets', 8, const ui.Size(128, 96), _foret);
  serie(
    'foret-coniferes',
    'Forêt de conifères',
    'forets',
    6,
    const ui.Size(128, 96),
    (ui.Canvas c, math.Random r, ui.Size s) => _foret(c, r, s, coniferes: true),
  );
  serie('ville', 'Ville', 'villes', 8, const ui.Size(112, 96), _ville);
  serie(
    'village',
    'Village',
    'villes',
    8,
    const ui.Size(96, 72),
    (ui.Canvas c, math.Random r, ui.Size s) =>
        _ville(c, r, s, maisons: 3 + r.nextInt(2)),
  );
  serie('chateau', 'Château', 'chateaux', 8, const ui.Size(112, 112), _chateau);
  serie(
    'tour',
    'Tour',
    'chateaux',
    4,
    const ui.Size(48, 96),
    (ui.Canvas c, math.Random r, ui.Size s) => _tour(
      c,
      r,
      ui.Offset(s.width / 2, s.height * 0.95),
      s.width * 0.5,
      s.height * 0.75,
    ),
  );
  serie('ruine', 'Ruines', 'ruines', 8, const ui.Size(96, 72), _ruine);
  serie('navire', 'Navire', 'navires', 5, const ui.Size(96, 96), _navire);
  serie(
    'galion',
    'Galion',
    'navires',
    4,
    const ui.Size(128, 112),
    (ui.Canvas c, math.Random r, ui.Size s) => _navire(c, r, s, mats: 3),
  );
  serie('rocher', 'Rochers', 'rochers', 6, const ui.Size(64, 56), _rocher);
  // Sahel et savane.
  serie('baobab', 'Baobab', 'sahel', 10, const ui.Size(80, 96), _baobab);
  serie('acacia', 'Acacia', 'sahel', 8, const ui.Size(80, 72), _acacia);
  serie(
    'case',
    'Case',
    'sahel',
    6,
    const ui.Size(64, 64),
    (ui.Canvas c, math.Random r, ui.Size s) =>
        _case(c, r, ui.Offset(s.width / 2, s.height * 0.92), s.width * 0.7),
  );
  serie(
    'concession',
    'Concession (cases)',
    'sahel',
    6,
    const ui.Size(128, 96),
    (ui.Canvas c, math.Random r, ui.Size s) {
      c.drawOval(
        ui.Rect.fromLTWH(
          s.width * 0.05,
          s.height * 0.45,
          s.width * 0.9,
          s.height * 0.5,
        ),
        _trait(),
      );
      for (int i = 0; i < 4; i++) {
        _case(
          c,
          r,
          ui.Offset(
            s.width * (0.2 + i * 0.2),
            s.height * (0.7 + (i.isEven ? 0 : 0.15)),
          ),
          s.width * 0.2,
        );
      }
    },
  );
  serie(
    'grenier',
    'Grenier',
    'sahel',
    6,
    const ui.Size(56, 72),
    (ui.Canvas c, math.Random r, ui.Size s) =>
        _grenier(c, r, ui.Offset(s.width / 2, s.height * 0.95), s.width * 0.8),
  );
  serie(
    'mosquee',
    'Mosquée en banco',
    'sahel',
    6,
    const ui.Size(128, 112),
    _mosquee,
  );
  serie('falaise', 'Falaise', 'sahel', 6, const ui.Size(160, 80), _falaise);
  serie('fleuve', 'Fleuve', 'sahel', 6, const ui.Size(160, 64), _fleuve);
  serie(
    'fleuve-coude',
    'Fleuve (coude)',
    'sahel',
    2,
    const ui.Size(96, 96),
    (ui.Canvas c, math.Random r, ui.Size s) => _fleuve(c, r, s, coude: true),
  );
  serie('oasis', 'Oasis', 'sahel', 4, const ui.Size(96, 80), _oasis);
  serie('tente', 'Tente', 'sahel', 4, const ui.Size(64, 56), _tente);
  serie('puits', 'Puits', 'divers', 3, const ui.Size(48, 56), _puits);
  serie('phare', 'Phare', 'divers', 3, const ui.Size(48, 96), _phare);
  serie('pont', 'Pont', 'divers', 4, const ui.Size(112, 56), _pont);
  return t;
}

void main() {
  test('génère le pack de tampons de départ', () async {
    final List<_Tampon> catalogue = _catalogue();
    final Directory images = Directory('$_dossier/images');
    if (images.existsSync()) images.deleteSync(recursive: true);
    images.createSync(recursive: true);
    final List<Map<String, Object?>> manifest = <Map<String, Object?>>[];
    for (int i = 0; i < catalogue.length; i++) {
      final _Tampon t = catalogue[i];
      final ui.PictureRecorder rec = ui.PictureRecorder();
      final ui.Canvas c = ui.Canvas(rec)..scale(_rendu);
      t.dessin(c, math.Random(1000 + i), t.taille);
      final ui.Image img = await rec.endRecording().toImage(
        (t.taille.width * _rendu).round(),
        (t.taille.height * _rendu).round(),
      );
      final List<int> png = (await img.toByteData(
        format: ui.ImageByteFormat.png,
      ))!.buffer.asUint8List();
      img.dispose();
      File('${images.path}/${t.id}.png').writeAsBytesSync(png);
      manifest.add(<String, Object?>{
        'id': t.id,
        'nom': t.nom,
        'categorie': t.categorie,
        'fichier': 'images/${t.id}.png',
        'largeur': t.taille.width.round(),
        'hauteur': t.taille.height.round(),
      });
    }
    final Map<String, Object?> contenu = <String, Object?>{
      'format': 1,
      'id': 'depart',
      'nom': 'Pack de départ',
      'auteur': 'Projet Univers',
      'licence': 'CC0 1.0 — dessins originaux, domaine public',
      'tampons': manifest,
    };
    const JsonEncoder json = JsonEncoder.withIndent('  ');
    File('$_dossier/manifest.json')
        .writeAsStringSync('${json.convert(contenu)}\n');
    // ignore: avoid_print — compte rendu du script.
    print('${catalogue.length} tampons écrits dans $_dossier');
    expect(catalogue.length, greaterThanOrEqualTo(150));
  });
}
