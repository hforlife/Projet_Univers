@Tags(<String>['mesure'])
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/features/cartes/data/decoupage_tuiles.dart';
import 'package:projet_univers/features/cartes/domain/camera_carte.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/cartes/presentation/peintre_carte.dart';

/// Critère de réception du lot 4 : une carte 8K (8192 × 4608) importée
/// s'affiche et se déplace à 60 images/s.
///
/// Une image dure au plus 16,7 ms. Les tuiles se décodent hors de
/// l'image (chargement asynchrone) ; on mesure le coût d'une image sur le
/// thread d'interface pendant un déplacement, avec 300 repères, 20 zones
/// et 20 trajets.
void main() {
  test('carte 8192 × 4608 : import, puis déplacement à 60 images/s', () async {
    final Directory dossier = Directory.systemTemp.createTempSync('carte8k_');
    addTearDown(() => dossier.deleteSync(recursive: true));

    // Image de test : bandes de couleur et un quadrillage (compressible).
    final img.Image source = img.Image(width: 8192, height: 4608);
    for (int b = 0; b < 16; b++) {
      img.fillRect(
        source,
        x1: b * 512,
        y1: 0,
        x2: b * 512 + 511,
        y2: 4607,
        color: img.ColorRgb8(40 + b * 12, 120, 200 - b * 10),
      );
    }
    for (int y = 0; y < 4608; y += 256) {
      img.drawLine(
        source,
        x1: 0,
        y1: y,
        x2: 8191,
        y2: y,
        color: img.ColorRgb8(0, 0, 0),
      );
    }
    final String fichier = p.join(dossier.path, 'monde.png');
    File(fichier).writeAsBytesSync(img.encodePng(source, level: 1));

    final Stopwatch import = Stopwatch()..start();
    final InfosTuiles tuiles = await decouperEnTuiles(
      image: fichier,
      dossierCarte: dossier.path,
      apercu: p.join(dossier.path, 'apercu.png'),
    );
    import.stop();
    // ignore: avoid_print — mesure affichée dans le rapport de test.
    print(
      'MESURE import 8K (découpage en ${tuiles.niveaux} niveaux, dans un '
      'isolat) : ${(import.elapsedMilliseconds / 1000).toStringAsFixed(1)} s',
    );
    expect(tuiles.niveaux, 5);

    final math.Random hasard = math.Random(4);
    Offset point() =>
        Offset(hasard.nextDouble() * 8192, hasard.nextDouble() * 4608);
    final Carte carte = Carte(
      titre: 'Monde',
      chemin: 'Cartes/Monde.carte',
      tuiles: tuiles,
      reperes: <Repere>[
        for (int i = 0; i < 300; i++)
          Repere(
            id: 'r$i',
            position: point(),
            libelle: 'Lieu $i',
            icone: IconeRepere.values[i % IconeRepere.values.length],
          ),
      ],
      zones: <Trace>[
        for (int i = 0; i < 20; i++)
          Trace(
            id: 'z$i',
            points: <Offset>[point(), point(), point(), point()],
          ),
      ],
      trajets: <Trace>[
        for (int i = 0; i < 20; i++)
          Trace(
            id: 't$i',
            points: <Offset>[point(), point(), point()],
            duree: '$i jours',
          ),
      ],
    );

    const Size ecran = Size(1600, 1000);
    final CacheTuiles cache = CacheTuiles(dossier.path);
    addTearDown(cache.dispose);
    const CouleursCarte couleurs = (
      fond: Color(0xFF101010),
      repere: Color(0xFF3366CC),
      repereSelection: Color(0xFFCC6633),
      texte: Color(0xFFFFFFFF),
      contourTexte: Color(0xFF000000),
      brouillon: Color(0xFF999999),
    );

    int image(CameraCarte camera) {
      final Stopwatch s = Stopwatch()..start();
      final ui.PictureRecorder r = ui.PictureRecorder();
      PeintreCarte(
        carte: carte,
        tuiles: tuiles,
        camera: camera,
        cache: cache,
        couleurs: couleurs,
      ).paint(Canvas(r), ecran);
      final ui.Picture pic = r.endRecording();
      s.stop();
      pic.dispose();
      return s.elapsedMicroseconds;
    }

    Future<void> charger(CameraCarte camera) async {
      // Demande les tuiles visibles, puis attend leur décodage.
      for (int essai = 0; essai < 200; essai++) {
        final int avant = cache.taille;
        image(camera);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        if (essai > 5 && cache.taille == avant) return;
      }
    }

    Future<void> mesurer(String cas, CameraCarte depart) async {
      CameraCarte camera = depart;
      await charger(camera);
      final List<int> durees = <int>[];
      for (int k = 0; k < 90; k++) {
        // Déplacement continu : 12 px par image (≈ 720 px/s).
        camera = camera.deplacer(const Offset(-12, -5));
        if (k % 15 == 0) await charger(camera);
        durees.add(image(camera));
      }
      durees.sort();
      final double mediane = durees[durees.length ~/ 2] / 1000;
      final double p90 = durees[(durees.length * 0.9).floor()] / 1000;
      // ignore: avoid_print — mesure affichée dans le rapport de test.
      print(
        'MESURE carte 8K, $cas : médiane ${mediane.toStringAsFixed(2)} ms, '
        '90 % sous ${p90.toStringAsFixed(2)} ms, '
        'pire ${(durees.last / 1000).toStringAsFixed(2)} ms '
        '(${cache.taille} tuiles en mémoire)',
      );
      expect(mediane, lessThan(1000 / 60), reason: cas);
      expect(p90, lessThan(1000 / 60), reason: cas);
    }

    final CameraCarte cadree = CameraCarte.cadrer(carte.taille, ecran);
    await mesurer('vue d’ensemble', cadree);
    await mesurer(
      'zoom 100 %',
      cadree.centrerSur(const Offset(4096, 2304), ecran, e: 1),
    );
  }, timeout: const Timeout(Duration(minutes: 5)));
}
