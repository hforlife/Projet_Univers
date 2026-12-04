import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/features/cartes/domain/camera_carte.dart';
import 'package:projet_univers/features/cartes/editeur/data/packs_tampons.dart';
import 'package:projet_univers/features/cartes/editeur/domain/dessin_carte.dart';
import 'package:projet_univers/features/cartes/editeur/domain/masques_terrain.dart';

/// Terrain d'une tuile prêt pour le GPU : poids en trois images RVB
/// (l'alpha reste à 255 : `decodeImageFromPixels` le prémultiplierait).
class _MasquesGpu {
  new(this.images, this.version);
  final List<ui.Image> images;
  final int version;

  void dispose() {
    for (final ui.Image i in images) {
      i.dispose();
    }
  }
}

/// Tuile de terrain « cuite » : le mélange du shader rendu une fois dans
/// une image, redessinée telle quelle à chaque image.
class _TuileCuite {
  new(this.image, this.cle);
  final ui.Image image;
  final Object cle;
}

/// Rendu d'une carte dessinée : terrain (shader), tampons, textes,
/// effets. Garde les images en mémoire et prévient ([notifyListeners])
/// quand une image attendue arrive.
class RenduDessin extends ChangeNotifier {
  new({required this.masques, this._packs = const <PackTampons>[]}) {
    _indexer();
  }

  final MasquesTerrain masques;
  List<PackTampons> _packs;

  /// Résolution d'une tuile cuite (pixels) ; une tuile couvre
  /// [MasquesTerrain.cote] × facteur pixels de la carte.
  static const int resolutionCuisson = 512;

  // --- Shader --------------------------------------------------------------

  static ui.FragmentProgram? _programme;
  static Future<void>? _chargement;
  static bool _sansShader = false;

  /// Charge le shader du terrain (une fois pour toute l'appli).
  static Future<void> preparer() async {
    // Déjà prêt : ne pas réattendre l'ancien futur (il appartient à la zone
    // qui l'a créé).
    if (pret) return;
    await (_chargement ??= _charger());
  }

  static Future<void> _charger() async {
    try {
      _programme = await ui.FragmentProgram.fromAsset('shaders/terrain.frag');
    } on Object {
      // Plateforme sans shaders : mélange calculé sur le processeur.
      _sansShader = true;
    }
  }

  static bool get pret => _programme != null || _sansShader;

  // --- État ----------------------------------------------------------------

  final Map<int, _MasquesGpu> _masquesGpu = <int, _MasquesGpu>{};
  final Set<int> _envoisEnCours = <int>{};
  final Map<int, _TuileCuite> _cuites = <int, _TuileCuite>{};
  final Map<int, Object> _cuissonsEnCours = <int, Object>{};
  _MasquesGpu? _fondGpu;
  bool _fondEnCours = false;
  bool _ferme = false;

  final Map<String, (PackTampons, AssetTampon)> _assets =
      <String, (PackTampons, AssetTampon)>{};
  final Map<String, ui.Image> _imagesTampons = <String, ui.Image>{};
  final Set<String> _tamponsEnCours = <String>{};
  final Set<String> _tamponsAbsents = <String>{};

  final LinkedHashMap<Object, TextPainter> _textes =
      LinkedHashMap<Object, TextPainter>();

  List<PackTampons> get packs => _packs;

  set packs(List<PackTampons> p) {
    _packs = p;
    _indexer();
    notifyListeners();
  }

  void _indexer() {
    _assets.clear();
    for (final PackTampons p in _packs) {
      for (final AssetTampon t in p.tampons) {
        _assets[p.cle(t)] = (p, t);
      }
    }
  }

  AssetTampon? asset(String cle) => _assets[cle]?.$2;

  /// Image d'un tampon ; `null` pendant son chargement.
  ui.Image? imageTampon(String cle) {
    final ui.Image? i = _imagesTampons[cle];
    if (i != null ||
        _tamponsEnCours.contains(cle) ||
        _tamponsAbsents.contains(cle)) {
      return i;
    }
    final (PackTampons, AssetTampon)? a = _assets[cle];
    if (a == null) return null;
    _tamponsEnCours.add(cle);
    unawaited(() async {
      try {
        final ui.Codec codec = await ui.instantiateImageCodec(
          await a.$1.lire(a.$2.fichier),
        );
        final ui.FrameInfo f = await codec.getNextFrame();
        codec.dispose();
        if (_ferme) {
          f.image.dispose();
          return;
        }
        _imagesTampons[cle] = f.image;
        _tamponsEnCours.remove(cle);
        notifyListeners();
      } on Object {
        // Image illisible : le tampon reste vide.
        _tamponsEnCours.remove(cle);
        _tamponsAbsents.add(cle);
      }
    }());
    return null;
  }

  @override
  void dispose() {
    _ferme = true;
    for (final _MasquesGpu m in _masquesGpu.values) {
      m.dispose();
    }
    _fondGpu?.dispose();
    for (final _TuileCuite t in _cuites.values) {
      t.image.dispose();
    }
    for (final ui.Image i in _imagesTampons.values) {
      i.dispose();
    }
    for (final TextPainter t in _textes.values) {
      t.dispose();
    }
    super.dispose();
  }

  // --- Terrain -----------------------------------------------------------

  static Future<ui.Image> _image(Uint8List pixels, int cote) {
    final Completer<ui.Image> c = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      cote,
      cote,
      ui.PixelFormat.rgba8888,
      c.complete,
    );
    return c.future;
  }

  /// Poids d'une tuile → trois images RVB, empaquetées tout de suite
  /// (lecture synchrone de [d]) puis envoyées au GPU.
  static Future<List<ui.Image>> _versGpu(DonneesTuile d) {
    const int n = MasquesTerrain.cote * MasquesTerrain.cote;
    // Un pixel RVBA = un entier 32 bits (petit-boutiste : R en bas).
    Uint32List mots(Uint8List o) => o.offsetInBytes % 4 == 0
        ? o.buffer.asUint32List(o.offsetInBytes, n)
        : Uint8List.fromList(o).buffer.asUint32List(0, n);
    final Uint32List a = mots(d.a);
    final Uint32List b = mots(d.b);
    final Uint32List s0 = Uint32List(n);
    final Uint32List s1 = Uint32List(n);
    final Uint32List s2 = Uint32List(n);
    const int opaque = 0xFF000000;
    for (int p = 0; p < n; p++) {
      final int x = a[p];
      final int y = b[p];
      s0[p] = (x & 0x00FFFFFF) | opaque; // eau, terre, sable
      s1[p] = (x >>> 24) | ((y & 0xFFFF) << 8) | opaque; // herbe, forêt, désert
      s2[p] = ((y >>> 16) & 0xFFFF) | opaque; // neige, roche
    }
    return Future.wait(<Future<ui.Image>>[
      for (final Uint32List s in <Uint32List>[s0, s1, s2])
        _image(s.buffer.asUint8List(), MasquesTerrain.cote),
    ]);
  }

  /// Masques GPU de la tuile [i] (les derniers envoyés), et envoi de la
  /// version courante si elle a changé. Un seul envoi à la fois par
  /// tuile : pendant un trait, le suivant part à la fin de celui-ci.
  _MasquesGpu? _masques(int i) {
    if (!masques.estPeinte(i)) return _fond();
    final int v = masques.versions[i];
    final _MasquesGpu? actuel = _masquesGpu[i];
    if (actuel?.version != v && _envoisEnCours.add(i)) {
      final Future<List<ui.Image>> envoi = _versGpu(masques.tuile(i));
      unawaited(() async {
        final List<ui.Image> imgs = await envoi;
        _envoisEnCours.remove(i);
        if (_ferme) {
          for (final ui.Image x in imgs) {
            x.dispose();
          }
          return;
        }
        _masquesGpu.remove(i)?.dispose();
        _masquesGpu[i] = _MasquesGpu(imgs, v);
        notifyListeners();
      }());
    }
    return actuel;
  }

  _MasquesGpu? _fond() {
    if (_fondGpu != null || _fondEnCours) return _fondGpu;
    _fondEnCours = true;
    unawaited(() async {
      final List<ui.Image> imgs = await _versGpu(
        MasquesTerrain.tuileUnie(masques.fond),
      );
      if (_ferme) {
        for (final ui.Image x in imgs) {
          x.dispose();
        }
        return;
      }
      _fondGpu = _MasquesGpu(imgs, 0);
      notifyListeners();
    }());
    return null;
  }

  /// Peint la tuile [i] avec le shader dans [cible] (repère des
  /// fragments = repère du canevas : image cuite ou bande d'export).
  void _peindreTuileShader(
    Canvas canvas,
    int i,
    _MasquesGpu m,
    Rect cible,
    DessinCarte d,
  ) {
    final ui.FragmentProgram? prog = _programme;
    final Rect zone = masques.rectTuile(i);
    if (prog == null) {
      _peindreTuileProcesseur(canvas, i, cible, d);
      return;
    }
    final ui.FragmentShader s = prog.fragmentShader();
    int k = 0;
    void f(double v) => s.setFloat(k++, v);
    void couleur(Color c) {
      f(c.r);
      f(c.g);
      f(c.b);
    }

    f(cible.left);
    f(cible.top);
    f(cible.width);
    f(cible.height);
    f(zone.left);
    f(zone.top);
    f(zone.width);
    f(zone.height);
    f(d.largeur.toDouble());
    f(d.hauteur.toDouble());
    d.style.terrains.forEach(couleur);
    couleur(d.style.papier);
    couleur(d.style.encre);
    f(d.effets.contourCote ? 1 : 0);
    f(d.effets.vieillissement);
    f(1 / MasquesTerrain.cote);
    for (int n = 0; n < 3; n++) {
      s.setImageSampler(n, m.images[n], filterQuality: FilterQuality.low);
    }
    canvas.drawRect(cible, Paint()..shader = s);
    s.dispose();
  }

  /// Sans shader : couleur moyenne des terrains, pixel par pixel de
  /// masque (aperçu simple, utilisé seulement si le GPU refuse le shader).
  void _peindreTuileProcesseur(
    Canvas canvas,
    int i,
    Rect cible,
    DessinCarte d,
  ) {
    final Rect zone = masques.rectTuile(i);
    final double pas = masques.facteur * 16.0;
    final Paint p = Paint();
    for (double y = zone.top; y < zone.bottom; y += pas) {
      for (double x = zone.left; x < zone.right; x += pas) {
        double r = 0;
        double v = 0;
        double b = 0;
        for (final TerrainCarte t in TerrainCarte.values) {
          final double w =
              masques.poids(t, Offset(x + pas / 2, y + pas / 2)) / 255;
          final Color c = d.style.terrains[t.index];
          r += c.r * w;
          v += c.g * w;
          b += c.b * w;
        }
        p.color = Color.from(alpha: 1, red: r, green: v, blue: b);
        final double sx = cible.width / zone.width;
        final double sy = cible.height / zone.height;
        canvas.drawRect(
          Rect.fromLTWH(
            cible.left + (x - zone.left) * sx,
            cible.top + (y - zone.top) * sy,
            pas * sx + 0.5,
            pas * sy + 0.5,
          ),
          p,
        );
      }
    }
  }

  /// Image cuite de la tuile [i] ; relance la cuisson si les masques ou
  /// le style ont changé (l'ancienne image reste affichée en attendant).
  ui.Image? _cuite(int i, DessinCarte d) {
    final _MasquesGpu? m = _masques(i);
    final _TuileCuite? actuelle = _cuites[i];
    if (m == null || !pret) return actuelle?.image;
    final Object cle = (
      identityHashCode(m),
      d.style,
      d.effets.contourCote,
      d.effets.vieillissement,
    );
    // Une seule cuisson à la fois par tuile : pendant un trait, la suivante
    // part à la fin de celle-ci avec les derniers masques.
    if (actuelle?.cle != cle && !_cuissonsEnCours.containsKey(i)) {
      _cuissonsEnCours[i] = cle;
      const double r = resolutionCuisson + 0.0;
      final ui.PictureRecorder rec = ui.PictureRecorder();
      _peindreTuileShader(
        Canvas(rec),
        i,
        m,
        const Rect.fromLTWH(0, 0, r, r),
        d,
      );
      final ui.Picture pic = rec.endRecording();
      unawaited(() async {
        // Hors du dessin de l'image en cours.
        await Future<void>.delayed(Duration.zero);
        final ui.Image img = await pic.toImage(
          resolutionCuisson,
          resolutionCuisson,
        );
        pic.dispose();
        _cuissonsEnCours.remove(i);
        if (_ferme) {
          img.dispose();
          return;
        }
        _cuites.remove(i)?.image.dispose();
        _cuites[i] = _TuileCuite(img, cle);
        notifyListeners();
      }());
    }
    return actuelle?.image;
  }

  /// Tuiles de terrain qui touchent [zone] (pixels de la carte).
  Iterable<int> tuilesDans(Rect zone) sync* {
    final double c = (MasquesTerrain.cote * masques.facteur).toDouble();
    final int x0 = (zone.left / c).floor().clamp(0, masques.colonnes - 1);
    final int x1 = (zone.right / c).floor().clamp(0, masques.colonnes - 1);
    final int y0 = (zone.top / c).floor().clamp(0, masques.lignes - 1);
    final int y1 = (zone.bottom / c).floor().clamp(0, masques.lignes - 1);
    for (int y = y0; y <= y1; y++) {
      for (int x = x0; x <= x1; x++) {
        yield y * masques.colonnes + x;
      }
    }
  }

  /// Toutes les tuiles sont-elles cuites (export, tests) ?
  bool toutCuit(DessinCarte d) {
    bool ok = true;
    for (int i = 0; i < masques.nombreTuiles; i++) {
      final _TuileCuite? t = _cuites[i];
      _cuite(i, d);
      if (t == null || _cuissonsEnCours.containsKey(i)) ok = false;
    }
    return ok;
  }

  // --- Dessin d'ensemble -------------------------------------------------

  /// Peint la carte vue par [camera] sur [taille] (repère de l'écran).
  ///
  /// [direct] : le terrain est peint avec le shader au lieu des tuiles
  /// cuites ; le repère des fragments doit alors être celui du canevas
  /// (export dans une image).
  void peindre(
    Canvas canvas,
    DessinCarte d,
    CameraCarte camera,
    Size taille, {
    bool direct = false,
    String? selection,
    Set<String> calquesMasques = const <String>{},
  }) {
    final Rect visible = camera
        .visible(taille)
        .intersect(Offset.zero & d.taille);
    if (visible.isEmpty) return;
    canvas
      ..save()
      ..translate(camera.decalage.dx, camera.decalage.dy)
      ..scale(camera.echelle);
    for (final CalqueCarte c in d.calques) {
      if (!c.visible || calquesMasques.contains(c.id)) continue;
      final bool calque = c.opacite < 1;
      if (calque) {
        canvas.saveLayer(
          visible,
          Paint()
            ..color = Color.from(alpha: c.opacite, red: 0, green: 0, blue: 0),
        );
      }
      switch (c.type) {
        case TypeCalque.terrain:
          _peindreTerrain(canvas, d, camera, visible, direct: direct);
        case TypeCalque.tampons:
          _peindreTampons(canvas, d, c.id, visible, selection);
        case TypeCalque.textes:
          for (final TexteCarte t in d.textes) {
            if (t.calque == c.id) {
              peindreTexte(canvas, t, d.style, selection: t.id == selection);
            }
          }
        case TypeCalque.effets:
          _peindreEffets(canvas, d, visible);
        case TypeCalque.reperes:
          break; // Peints par la visionneuse, au-dessus de tout.
      }
      if (calque) canvas.restore();
    }
    canvas.restore();
  }

  void _peindreTerrain(
    Canvas canvas,
    DessinCarte d,
    CameraCarte camera,
    Rect visible, {
    required bool direct,
  }) {
    final Rect carte = Offset.zero & d.taille;
    canvas
      ..save()
      ..clipRect(carte);
    final Paint p = Paint()..filterQuality = FilterQuality.medium;
    for (final int i in tuilesDans(visible)) {
      final Rect zone = masques.rectTuile(i);
      if (direct) {
        final _MasquesGpu? m = masques.estPeinte(i) ? _masquesGpu[i] : _fondGpu;
        if (m == null) continue;
        // Repère des fragments : celui du canevas, avant la caméra.
        final Rect cible = Rect.fromLTRB(
          zone.left * camera.echelle + camera.decalage.dx,
          zone.top * camera.echelle + camera.decalage.dy,
          zone.right * camera.echelle + camera.decalage.dx,
          zone.bottom * camera.echelle + camera.decalage.dy,
        );
        canvas
          ..save()
          ..scale(1 / camera.echelle)
          ..translate(-camera.decalage.dx, -camera.decalage.dy);
        _peindreTuileShader(canvas, i, m, cible, d);
        canvas.restore();
        continue;
      }
      final ui.Image? img = _cuite(i, d);
      if (img == null) {
        canvas.drawRect(zone, Paint()..color = d.style.terrains[0]);
        continue;
      }
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        zone,
        p,
      );
    }
    canvas.restore();
  }

  /// Attend les masques de toutes les tuiles et les images des tampons
  /// de [d] (export) ; abandonne après [delai].
  Future<void> attendreImages(
    DessinCarte d, {
    Duration delai = const Duration(seconds: 20),
  }) async {
    final Stopwatch chrono = Stopwatch()..start();
    while (chrono.elapsed < delai) {
      bool ok = masquesPrets();
      for (final String cle in <String>{
        for (final TamponPose t in d.tampons) t.asset,
      }) {
        if (_assets.containsKey(cle) &&
            imageTampon(cle) == null &&
            !_tamponsAbsents.contains(cle)) {
          ok = false;
        }
      }
      if (ok) return;
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
  }

  /// Les images GPU de toutes les tuiles sont-elles envoyées (export) ?
  bool masquesPrets() {
    bool ok = true;
    if (_fond() == null) ok = false;
    for (int i = 0; i < masques.nombreTuiles; i++) {
      if (!masques.estPeinte(i)) continue;
      final _MasquesGpu? m = _masques(i);
      if (m == null || m.version != masques.versions[i]) ok = false;
    }
    return ok;
  }

  void _peindreTampons(
    Canvas canvas,
    DessinCarte d,
    String calque,
    Rect visible,
    String? selection,
  ) {
    final Paint p = Paint()..filterQuality = FilterQuality.medium;
    final Paint ombre = Paint()
      ..colorFilter = const ColorFilter.mode(Color(0x66000000), BlendMode.srcIn)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    for (final TamponPose t in d.tampons) {
      if (t.calque != calque) continue;
      final AssetTampon? a = asset(t.asset);
      final double l = (a?.largeur ?? 48) * t.echelle;
      final double h = (a?.hauteur ?? 48) * t.echelle;
      final double r = math.max(l, h);
      if (!visible.inflate(r).contains(t.position)) continue;
      final ui.Image? img = imageTampon(t.asset);
      canvas
        ..save()
        ..translate(t.position.dx, t.position.dy)
        ..rotate(t.rotation)
        ..scale(t.miroir ? -1 : 1, 1);
      final Rect dst = Rect.fromCenter(
        center: Offset.zero,
        width: l,
        height: h,
      );
      if (img != null) {
        final Rect src = Rect.fromLTWH(
          0,
          0,
          img.width.toDouble(),
          img.height.toDouble(),
        );
        if (d.effets.ombres) {
          canvas.drawImageRect(
            img,
            src,
            dst.shift(Offset(l * 0.04, h * 0.05)),
            ombre,
          );
        }
        canvas.drawImageRect(img, src, dst, p);
      }
      if (t.id == selection) {
        canvas.drawRect(
          dst.inflate(4),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = const Color(0xFF2F80ED),
        );
      }
      canvas.restore();
    }
  }

  // --- Textes ------------------------------------------------------------

  TextPainter _glyphe(
    String g,
    TexteCarte t,
    Color couleur, {
    bool halo = false,
  }) {
    final Object cle = (g, t.police, t.taille, couleur, halo);
    final TextPainter? deja = _textes.remove(cle);
    if (deja != null) return _textes[cle] = deja;
    final TextStyle base = TextStyle(
      fontFamily: t.police.famille,
      fontSize: t.taille,
      fontWeight: t.police == PoliceCarte.titre ? FontWeight.w700 : null,
      fontStyle: t.police == PoliceCarte.carte ? FontStyle.italic : null,
    );
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: g,
        style: halo
            ? base.copyWith(
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = t.taille * 0.14
                  ..strokeJoin = StrokeJoin.round
                  ..color = couleur,
              )
            : base.copyWith(color: couleur),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    _textes[cle] = tp;
    while (_textes.length > 4000) {
      _textes.remove(_textes.keys.first)?.dispose();
    }
    return tp;
  }

  /// Texte posé le long de son chemin, lettre par lettre.
  void peindreTexte(
    Canvas canvas,
    TexteCarte t,
    StyleCarte style, {
    bool selection = false,
  }) {
    final TexteCarte sens = t.points.last.dx < t.points.first.dx
        ? t.copier(points: t.points.reversed.toList())
        : t;
    final ui.PathMetric? m = sens.chemin.computeMetrics().firstOrNull;
    if (m == null) return;
    final String texte = t.police == PoliceCarte.titre
        ? t.texte.toUpperCase()
        : t.texte;
    final List<String> lettres = texte.characters.toList();
    final Color encre = t.couleur ?? style.encre;
    final Color halo = style.papier.withValues(alpha: 0.85);
    final double espace = t.police == PoliceCarte.titre ? t.taille * 0.12 : 0;
    final List<double> largeurs = <double>[
      for (final String l in lettres) _glyphe(l, t, encre).width + espace,
    ];
    final double total = largeurs.fold(0, (double s, double l) => s + l);
    // Centré ; un texte plus long que son chemin le prolonge aux deux
    // bouts, dans le sens de la courbe (au lieu d'empiler les lettres).
    double pos = (m.length - total) / 2;
    for (int i = 0; i < lettres.length; i++) {
      final double milieu = pos + largeurs[i] / 2;
      final ui.Tangent? tg = m.getTangentForOffset(milieu.clamp(0, m.length));
      pos += largeurs[i];
      if (tg == null || lettres[i].trim().isEmpty) continue;
      final double depasse = milieu < 0
          ? milieu
          : math.max(0, milieu - m.length);
      final Offset position = tg.position + tg.vector * depasse;
      final TextPainter plein = _glyphe(lettres[i], t, encre);
      final Offset o = Offset(-plein.width / 2, -plein.height * 0.72);
      canvas
        ..save()
        ..translate(position.dx, position.dy)
        ..rotate(-tg.angle);
      if (t.ombre) {
        _glyphe(
          lettres[i],
          t,
          const Color(0x59000000),
        ).paint(canvas, o + Offset(t.taille * 0.06, t.taille * 0.06));
      }
      if (t.contour) _glyphe(lettres[i], t, halo, halo: true).paint(canvas, o);
      plein.paint(canvas, o);
      canvas.restore();
    }
    if (selection) {
      final Paint trait = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF2F80ED);
      canvas.drawPath(t.chemin, trait);
      for (final Offset p in t.points) {
        canvas.drawCircle(p, 6, Paint()..color = const Color(0xFF2F80ED));
      }
    }
  }

  // --- Effets ------------------------------------------------------------

  void _peindreEffets(Canvas canvas, DessinCarte d, Rect visible) {
    final EffetsCarte e = d.effets;
    final Color encre = d.style.encre;
    if (e.grille != GrilleCarte.aucune) {
      final Paint trait = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, e.pasGrille / 160)
        ..color = encre.withValues(alpha: 0.28);
      final Rect z = visible.intersect(Offset.zero & d.taille);
      if (e.grille == GrilleCarte.carree) {
        final double pas = e.pasGrille;
        for (double x = (z.left / pas).floor() * pas; x <= z.right; x += pas) {
          canvas.drawLine(Offset(x, z.top), Offset(x, z.bottom), trait);
        }
        for (double y = (z.top / pas).floor() * pas; y <= z.bottom; y += pas) {
          canvas.drawLine(Offset(z.left, y), Offset(z.right, y), trait);
        }
      } else {
        canvas.drawPath(grilleHexagonale(z, e.pasGrille), trait);
      }
    }
    if (e.rose case final Offset r) {
      peindreRose(canvas, r, math.min(d.largeur, d.hauteur) * 0.07, d.style);
    }
    if (e.echelle case final Offset o) {
      _peindreEchelle(canvas, o, d);
    }
  }

  /// Hexagones à sommet plat de largeur [pas], qui couvrent [zone].
  static Path grilleHexagonale(Rect zone, double pas) {
    final double r = pas / 2;
    final double h = math.sqrt(3) * r;
    final Path p = Path();
    final int c0 = (zone.left / (1.5 * r)).floor() - 1;
    final int c1 = (zone.right / (1.5 * r)).ceil() + 1;
    for (int c = c0; c <= c1; c++) {
      final double cx = c * 1.5 * r;
      final double dy = c.isOdd ? h / 2 : 0;
      final int l0 = ((zone.top - dy) / h).floor() - 1;
      final int l1 = ((zone.bottom - dy) / h).ceil() + 1;
      for (int l = l0; l <= l1; l++) {
        final double cy = l * h + dy;
        // Trois côtés par hexagone : les autres sont tracés par les voisins.
        p
          ..moveTo(cx + r, cy)
          ..lineTo(cx + r / 2, cy + h / 2)
          ..lineTo(cx - r / 2, cy + h / 2)
          ..lineTo(cx - r, cy);
      }
    }
    return p;
  }

  /// Rose des vents à huit branches.
  void peindreRose(Canvas canvas, Offset c, double rayon, StyleCarte style) {
    final Paint plein = Paint()..color = style.encre;
    final Paint clair = Paint()..color = style.papier;
    final Paint trait = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = rayon * 0.02
      ..color = style.encre;
    canvas.drawCircle(c, rayon * 0.72, trait);
    for (int i = 0; i < 8; i++) {
      final double a = i * math.pi / 4 - math.pi / 2;
      final double l = rayon * (i.isEven ? 1 : 0.6);
      final double w = rayon * (i.isEven ? 0.14 : 0.1);
      final Offset bout = c + Offset(math.cos(a), math.sin(a)) * l;
      final Offset g =
          c + Offset(math.cos(a - math.pi / 2), math.sin(a - math.pi / 2)) * w;
      final Offset dr =
          c + Offset(math.cos(a + math.pi / 2), math.sin(a + math.pi / 2)) * w;
      canvas
        ..drawPath(Path()..addPolygon(<Offset>[c, g, bout], true), plein)
        ..drawPath(Path()..addPolygon(<Offset>[c, dr, bout], true), clair)
        ..drawPath(Path()..addPolygon(<Offset>[g, bout, dr, c], true), trait);
    }
    final TextPainter n = TextPainter(
      text: TextSpan(
        text: 'N',
        style: TextStyle(
          fontFamily: PoliceCarte.titre.famille,
          fontWeight: FontWeight.w700,
          fontSize: rayon * 0.3,
          color: style.encre,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    n.paint(canvas, c + Offset(-n.width / 2, -rayon - n.height * 1.05));
    n.dispose();
  }

  void _peindreEchelle(Canvas canvas, Offset o, DessinCarte d) {
    final double l = d.largeur * 0.04;
    final double h = l * 0.12;
    for (int i = 0; i < 4; i++) {
      final Rect r = Rect.fromLTWH(o.dx + i * l, o.dy, l, h);
      canvas
        ..drawRect(
          r,
          Paint()..color = i.isEven ? d.style.encre : d.style.papier,
        )
        ..drawRect(
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = h * 0.12
            ..color = d.style.encre,
        );
    }
    final TextPainter t = TextPainter(
      text: TextSpan(
        text: d.effets.libelleEchelle,
        style: TextStyle(
          fontFamily: PoliceCarte.carte.famille,
          fontStyle: FontStyle.italic,
          fontSize: h * 2.2,
          color: d.style.encre,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    t.paint(canvas, o + Offset(l * 2 - t.width / 2, h * 1.4));
    t.dispose();
  }

  // --- Sélection ---------------------------------------------------------

  /// Tampon du calque [calque] sous [point] (pixels de la carte), le plus
  /// haut d'abord.
  TamponPose? tamponSous(DessinCarte d, Offset point, {String? calque}) {
    for (final TamponPose t in d.tampons.reversed) {
      if (calque != null && t.calque != calque) continue;
      final AssetTampon? a = asset(t.asset);
      final double l = (a?.largeur ?? 48) * t.echelle;
      final double h = (a?.hauteur ?? 48) * t.echelle;
      // Point ramené dans le repère du tampon.
      final Offset v = point - t.position;
      final double c = math.cos(-t.rotation);
      final double s = math.sin(-t.rotation);
      final Offset local = Offset(v.dx * c - v.dy * s, v.dx * s + v.dy * c);
      if (local.dx.abs() <= l / 2 && local.dy.abs() <= h / 2) return t;
    }
    return null;
  }

  /// Texte proche de [point] (moins de [marge] pixels de la carte).
  TexteCarte? texteSous(
    DessinCarte d,
    Offset point, {
    String? calque,
    double marge = 0,
  }) {
    for (final TexteCarte t in d.textes.reversed) {
      if (calque != null && t.calque != calque) continue;
      final ui.PathMetric? m = t.chemin.computeMetrics().firstOrNull;
      if (m == null) continue;
      final double seuil = t.taille * 0.7 + marge;
      for (double s = 0; s <= m.length; s += math.max(4, t.taille / 4)) {
        final ui.Tangent? tg = m.getTangentForOffset(s);
        if (tg != null && (tg.position - point).distance <= seuil) return t;
      }
    }
    return null;
  }
}
