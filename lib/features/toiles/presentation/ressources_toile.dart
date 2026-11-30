import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Ce qu'une carte de fiche affiche, déjà traduit : titre, type (libellé,
/// couleur, icône), image, et deux champs clés (libellé, valeur).
@immutable
class ApercuCarteFiche {
  const new({
    required this.titre,
    required this.libelleType,
    required this.couleur,
    required this.icone,
    this.image,
    this.champs = const <(String, String)>[],
  });

  final String titre;
  final String libelleType;
  final Color couleur;
  final IconData icone;

  /// Chemin relatif (au coffre) de l'image de la fiche.
  final String? image;
  final List<(String, String)> champs;

  /// Clé de cache : change si l'aperçu change.
  String get cle =>
      '$titre|$libelleType|${couleur.toARGB32()}|${icone.codePoint}|$image|'
      '${champs.map(((String, String) c) => '${c.$1}=${c.$2}').join(';')}';
}

/// Données externes des cartes d'une toile : aperçus des fiches (par
/// chemin, sans tenir compte de la casse) et images décodées à taille
/// réduite, chargées en arrière-plan (le dessin se refait à l'arrivée).
class RessourcesToile extends ChangeNotifier {
  new({required this.absolu});

  /// Chemin absolu d'un fichier du coffre.
  final String Function(String relatif) absolu;

  Map<String, ApercuCarteFiche> _fiches = const <String, ApercuCarteFiche>{};
  final Map<String, ui.Image?> _images = <String, ui.Image?>{};
  final Map<String, ImageStream> _flux = <String, ImageStream>{};
  final Map<String, ImageStreamListener> _ecouteurs =
      <String, ImageStreamListener>{};
  bool _ferme = false;

  /// Largeur de décodage des images (mémoire raisonnable).
  static const int largeurImage = 512;

  /// Remplace les aperçus ; ne redessine que s'ils ont changé.
  void remplacerFiches(Map<String, ApercuCarteFiche> f) {
    final Map<String, ApercuCarteFiche> n = <String, ApercuCarteFiche>{
      for (final MapEntry<String, ApercuCarteFiche> e in f.entries)
        e.key.toLowerCase(): e.value,
    };
    final bool identiques =
        n.length == _fiches.length &&
        n.entries.every(
          (MapEntry<String, ApercuCarteFiche> e) =>
              _fiches[e.key]?.cle == e.value.cle,
        );
    if (identiques) return;
    _fiches = n;
    notifyListeners();
  }

  ApercuCarteFiche? fiche(String chemin) => _fiches[chemin.toLowerCase()];

  /// Image décodée de [relatif], ou `null` tant qu'elle se charge (ou si
  /// elle est illisible).
  ui.Image? image(String relatif) {
    if (_images.containsKey(relatif)) return _images[relatif];
    _images[relatif] = null;
    final File f = File(absolu(relatif));
    if (!f.existsSync()) return null;
    final ImageStream flux = ResizeImage(
      FileImage(f),
      width: largeurImage,
      policy: ResizeImagePolicy.fit,
    ).resolve(ImageConfiguration.empty);
    final ImageStreamListener ecouteur = ImageStreamListener((
      ImageInfo info,
      bool _,
    ) {
      if (_ferme) {
        info.dispose();
        return;
      }
      _images[relatif]?.dispose();
      _images[relatif] = info.image.clone();
      info.dispose();
      notifyListeners();
    }, onError: (Object _, StackTrace? _) {});
    flux.addListener(ecouteur);
    _flux[relatif] = flux;
    _ecouteurs[relatif] = ecouteur;
    return null;
  }

  @override
  void dispose() {
    _ferme = true;
    _flux.forEach((String k, ImageStream s) {
      s.removeListener(_ecouteurs[k]!);
    });
    for (final ui.Image? i in _images.values) {
      i?.dispose();
    }
    super.dispose();
  }
}
