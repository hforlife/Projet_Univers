import 'dart:io';
import 'dart:isolate';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:projet_univers/features/cartes/domain/carte.dart';

/// Découpe une image (PNG, JPG, WebP) en pyramide de tuiles PNG de
/// [taille] px, dans un isolat : `<dossier>/<niveau>/<x>_<y>.png`, et
/// écrit une miniature [apercu] (320 px de large au plus).
///
/// Renvoie les infos des tuiles (relatives au dossier de la carte :
/// [nomDossier]) ; lève [FormatException] si l'image est illisible.
Future<InfosTuiles> decouperEnTuiles({
  required String image,
  required String dossierCarte,
  String nomDossier = 'tuiles',
  String? apercu,
  int taille = InfosTuiles.tailleParDefaut,
}) => Isolate.run(
  () => decouperEnTuilesSync(
    image: image,
    dossierCarte: dossierCarte,
    nomDossier: nomDossier,
    apercu: apercu,
    taille: taille,
  ),
  debugName: 'découpage de carte',
);

/// Version synchrone (dans l'isolat, ou pour les tests).
InfosTuiles decouperEnTuilesSync({
  required String image,
  required String dossierCarte,
  String nomDossier = 'tuiles',
  String? apercu,
  int taille = InfosTuiles.tailleParDefaut,
}) {
  final img.Image? source = img.decodeImage(File(image).readAsBytesSync());
  if (source == null) {
    throw const FormatException('Image illisible (PNG, JPG ou WebP).');
  }
  final InfosTuiles infos = InfosTuiles(
    dossier: nomDossier,
    largeur: source.width,
    hauteur: source.height,
    taille: taille,
  );
  img.Image niveau = source;
  for (int z = 0; z < infos.niveaux; z++) {
    if (z > 0) {
      niveau = img.copyResize(
        niveau,
        width: (niveau.width + 1) ~/ 2,
        height: (niveau.height + 1) ~/ 2,
        interpolation: img.Interpolation.average,
      );
    }
    final Directory d = Directory(p.join(dossierCarte, nomDossier, '$z'))
      ..createSync(recursive: true);
    final (int colonnes, int lignes) = infos.grille(z);
    for (int y = 0; y < lignes; y++) {
      for (int x = 0; x < colonnes; x++) {
        final int l = (niveau.width - x * taille).clamp(0, taille);
        final int h = (niveau.height - y * taille).clamp(0, taille);
        final img.Image tuile = img.copyCrop(
          niveau,
          x: x * taille,
          y: y * taille,
          width: l,
          height: h,
        );
        File(p.join(d.path, '${x}_$y.png'))
            .writeAsBytesSync(img.encodePng(tuile, level: 1));
      }
    }
  }
  if (apercu != null) {
    // Le dernier niveau tient dans une tuile : on le réduit encore.
    final img.Image petit = niveau.width > 320
        ? img.copyResize(niveau, width: 320)
        : niveau;
    File(apercu).writeAsBytesSync(img.encodePng(petit));
  }
  return infos;
}
