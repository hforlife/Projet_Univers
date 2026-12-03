import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/cartes/domain/camera_carte.dart';
import 'package:projet_univers/features/cartes/editeur/domain/dessin_carte.dart';
import 'package:projet_univers/features/cartes/editeur/presentation/rendu_dessin.dart';

/// Largeurs d'export proposées (8K au plus).
const List<int> largeursExport = <int>[2048, 4096, 8192];

/// Hauteur d'une bande rendue d'un coup (pixels de l'image exportée).
const int _bande = 1024;

/// Exporte [dessin] en PNG de [largeur] pixels dans [destination].
///
/// Le rendu se fait par bandes (le GPU, puis une pause entre deux
/// bandes : l'interface reste fluide) ; la compression PNG tourne dans
/// un isolat. [progression] reçoit une valeur de 0 à 1.
Future<Result<void>> exporterPng({
  required RenduDessin rendu,
  required DessinCarte dessin,
  required String destination,
  required int largeur,
  void Function(double)? progression,
}) async {
  try {
    final Uint8List pixels = await rendreRgba(
      rendu: rendu,
      dessin: dessin,
      largeur: largeur,
      progression: (double p) => progression?.call(p * 0.7),
    );
    final int hauteur = (dessin.hauteur * largeur / dessin.largeur).round();
    final TransferableTypedData envoi = TransferableTypedData.fromList(
      <TypedData>[pixels],
    );
    final Uint8List png = await Isolate.run(() {
      final ByteBuffer b = envoi.materialize();
      return img.encodePng(
        img.Image.fromBytes(
          width: largeur,
          height: hauteur,
          bytes: b,
          numChannels: 4,
        ),
        level: 4,
      );
    }, debugName: 'export PNG');
    progression?.call(0.95);
    await EcritureAtomique.ecrireOctets(destination, png);
    progression?.call(1);
    return const Succes<void>(null);
  } on Object catch (erreur, pile) {
    return Echec<void>(
      EchecFichier(
        message: 'Export de la carte impossible.',
        chemin: destination,
        cause: erreur,
        pileAppels: pile,
      ),
    );
  }
}

/// Pixels RVBA (non prémultipliés) de la carte entière à [largeur].
Future<Uint8List> rendreRgba({
  required RenduDessin rendu,
  required DessinCarte dessin,
  required int largeur,
  void Function(double)? progression,
}) async {
  await RenduDessin.preparer();
  await rendu.attendreImages(dessin);
  final double s = largeur / dessin.largeur;
  final int hauteur = (dessin.hauteur * s).round();
  final Uint8List sortie = Uint8List(largeur * hauteur * 4);
  for (int y0 = 0; y0 < hauteur; y0 += _bande) {
    final int h = (hauteur - y0).clamp(1, _bande);
    final ui.PictureRecorder rec = ui.PictureRecorder();
    rendu.peindre(
      ui.Canvas(rec),
      dessin,
      CameraCarte(echelle: s, decalage: ui.Offset(0, -y0.toDouble())),
      ui.Size(largeur.toDouble(), h.toDouble()),
      direct: true,
    );
    final ui.Picture pic = rec.endRecording();
    final ui.Image image = await pic.toImage(largeur, h);
    pic.dispose();
    final ByteData? octets = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    image.dispose();
    if (octets != null) {
      sortie.setRange(
        y0 * largeur * 4,
        (y0 + h) * largeur * 4,
        octets.buffer.asUint8List(octets.offsetInBytes, octets.lengthInBytes),
      );
    }
    progression?.call((y0 + h) / hauteur);
  }
  return sortie;
}
