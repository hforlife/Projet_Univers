@Tags(<String>['mesure'])
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/features/cartes/data/carte_repository.dart';
import 'package:projet_univers/features/cartes/domain/camera_carte.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/cartes/editeur/application/controleur_editeur.dart';
import 'package:projet_univers/features/cartes/editeur/data/packs_tampons.dart';
import 'package:projet_univers/features/cartes/editeur/data/stockage_dessin.dart';
import 'package:projet_univers/features/cartes/editeur/domain/dessin_carte.dart';
import 'package:projet_univers/features/cartes/editeur/presentation/rendu_dessin.dart';

import 'rendu_dessin_test.dart' show chargerPolicesCarte, packDepart;

/// Critère de réception du lot 5 : peindre sur une carte 8K reste à
/// 60 images/s.
///
/// Une image dure au plus 16,7 ms sur le thread d'interface. Pendant un
/// trait de pinceau, chaque image fait : le pinceau sur les masques, la
/// copie et l'empaquetage de la tuile touchée pour le GPU, l'enregistrement
/// de la cuisson de la tuile (shader) et l'enregistrement de toute la vue
/// (terrain cuit, 200 tampons, textes, effets). La rastérisation se fait
/// sur un autre thread et n'est pas comptée ici.
void main() {
  test('carte 8192 × 4608 : un trait de pinceau à 60 images/s', () async {
    await chargerPolicesCarte();
    await RenduDessin.preparer();
    final Directory racine = Directory.systemTemp.createTempSync('dessin8k_');
    addTearDown(() => racine.deleteSync(recursive: true));
    final CarteRepository depot = CarteRepository(racine.path);

    final Stopwatch creation = Stopwatch()..start();
    final Carte carte = (await StockageDessin.creer(
      depot,
      titre: 'Monde',
      dessin: DessinCarte(
        largeur: DessinCarte.tailles.last.$1,
        hauteur: DessinCarte.tailles.last.$2,
        effets: const EffetsCarte(
          vieillissement: 0.3,
          grille: GrilleCarte.hexagonale,
          rose: Offset(7600, 600),
          echelle: Offset(600, 4300),
        ),
      ),
      depart: DepartCarte.continent,
      graine: 3,
    )).valeurOuNull!;
    creation.stop();
    // ignore: avoid_print — mesure affichée dans le rapport de test.
    print(
      'MESURE création 8K (continent généré) : '
      '${(creation.elapsedMilliseconds / 1000).toStringAsFixed(1)} s',
    );

    final PackTampons pack = packDepart();
    final ControleurEditeur c = await ControleurEditeur.ouvrir(
      depot,
      carte,
      packs: <PackTampons>[pack],
    );
    addTearDown(c.dispose);
    final math.Random hasard = math.Random(5);
    c.modifierDessin(
      c.dessin.copier(
        tampons: <TamponPose>[
          for (int i = 0; i < 200; i++)
            TamponPose(
              id: 't$i',
              calque: 'tampons',
              asset: pack.cle(pack.tampons[i % pack.tampons.length]),
              position: Offset(
                hasard.nextDouble() * 8192,
                hasard.nextDouble() * 4608,
              ),
            ),
        ],
        textes: <TexteCarte>[
          const TexteCarte(
            id: 'titre',
            calque: 'textes',
            texte: 'Monde',
            points: <Offset>[
              Offset(3000, 800),
              Offset(3800, 500),
              Offset(4600, 500),
              Offset(5400, 800),
            ],
            police: PoliceCarte.titre,
            taille: 160,
          ),
        ],
      ),
    );
    c
      ..terrain = TerrainCarte.foret
      ..taille = 160;

    const Size ecran = Size(1600, 1000);

    int image(CameraCarte camera, {Offset? pinceau}) {
      final Stopwatch s = Stopwatch()..start();
      if (pinceau != null) c.continuerTrait(pinceau);
      final ui.PictureRecorder r = ui.PictureRecorder();
      c.rendu.peindre(Canvas(r), c.dessin, camera, ecran);
      final ui.Picture pic = r.endRecording();
      s.stop();
      pic.dispose();
      return s.elapsedMicroseconds;
    }

    Future<void> preparer(CameraCarte camera) async {
      await c.rendu.attendreImages(c.dessin);
      for (int k = 0; k < 400 && !c.rendu.toutCuit(c.dessin); k++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      image(camera);
    }

    Future<void> mesurer(String cas, CameraCarte camera, Offset depart) async {
      await preparer(camera);
      final List<int> durees = <int>[];
      Offset p = depart;
      c.debutTrait(p);
      for (int k = 0; k < 120; k++) {
        // Trait continu : 20 px de carte par image, en zigzag.
        p += Offset(20, k.isEven ? 6 : -6);
        durees.add(image(camera, pinceau: p));
        // Laisse finir les envois GPU et les cuissons de l'image.
        await Future<void>.delayed(Duration.zero);
      }
      c.finTrait();
      durees.sort();
      final double mediane = durees[durees.length ~/ 2] / 1000;
      final double p90 = durees[(durees.length * 0.9).floor()] / 1000;
      // ignore: avoid_print — mesure affichée dans le rapport de test.
      print(
        'MESURE peinture 8K, $cas : médiane '
        '${mediane.toStringAsFixed(2)} ms, '
        '90 % sous ${p90.toStringAsFixed(2)} ms, '
        'pire ${(durees.last / 1000).toStringAsFixed(2)} ms',
      );
      expect(mediane, lessThan(1000 / 60), reason: cas);
      expect(p90, lessThan(1000 / 60), reason: cas);
    }

    final CameraCarte cadree = CameraCarte.cadrer(c.dessin.taille, ecran);
    await mesurer('vue d’ensemble', cadree, const Offset(2000, 2000));
    await mesurer(
      'zoom 100 %',
      cadree.centrerSur(const Offset(4096, 2304), ecran, e: 1),
      const Offset(3300, 2300),
    );
    expect(c.peutAnnuler, isTrue);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
