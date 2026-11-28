@Tags(<String>['mesure'])
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/features/graphe/application/moteur_graphe.dart';
import 'package:projet_univers/features/graphe/domain/camera_graphe.dart';
import 'package:projet_univers/features/graphe/domain/graphe_donnees.dart';
import 'package:projet_univers/features/graphe/domain/simulation_forces.dart';
import 'package:projet_univers/features/graphe/presentation/peintre_graphe.dart';

import 'graphe_domaine_test.dart' show grapheAleatoire;

/// Critère de réception du lot 5 : 2 000 nœuds à 30 images/s ou plus.
///
/// Une image dure au plus 33 ms. La simulation tourne dans un isolate
/// (voir graphe_domaine_test.dart) : le thread d'interface ne fait que
/// DESSINER. On mesure ici le coût d'une image complète sur ce thread
/// (enregistrement des commandes de dessin) et, à titre indicatif, sa
/// rastérisation logicielle — un vrai PC la confie au GPU.
void main() {
  test('dessin de 2 000 nœuds : moins de 33 ms par image', () async {
    final GrapheDonnees g = grapheAleatoire(2000);
    final SimulationForces s = SimulationForces(
      n: g.noeuds.length,
      aretes: aretesAPlat(g),
    )..avancer(300);
    final ValueNotifier<Float32List?> positions = ValueNotifier<Float32List?>(
      s.positionsF32(),
    );
    final CacheEtiquettes cache = CacheEtiquettes();
    const Size taille = Size(1600, 1000);

    // Tout le graphe à l'écran (cas le plus coûteux).
    double minX = double.infinity;
    double minY = double.infinity;
    double maxX = -double.infinity;
    double maxY = -double.infinity;
    for (int i = 0; i < 2000; i++) {
      final double x = s.positions[2 * i];
      final double y = s.positions[2 * i + 1];
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
    final CameraGraphe toutVisible = CameraGraphe.cadrer(
      Rect.fromLTRB(minX, minY, maxX, maxY),
      taille,
    );
    // Second cas : zoom où les étiquettes s'affichent (plus de texte, une
    // partie du graphe hors écran).
    final CameraGraphe avecEtiquettes = CameraGraphe(
      echelle: PeintreGraphe.seuilEtiquettes,
      decalage: Offset(taille.width / 2, taille.height / 2),
    );
    CameraGraphe camera = toutVisible;
    final StatistiquesDessin stats = StatistiquesDessin();

    PeintreGraphe peintre(int? survol) => PeintreGraphe(
      graphe: g,
      positions: positions,
      camera: camera,
      couleursTypes: const <String, Color>{
        'personnage': Color(0xFFF2A541),
        'lieu': Color(0xFF5BC489),
        'faction': Color(0xFFEF6F6C),
        'note': Color(0xFFA7ADB7),
      },
      couleurDefaut: const Color(0xFFA7ADB7),
      couleursAretes: const <String, Color>{},
      couleurLien: const Color(0x88FFFFFF),
      couleurSelection: const Color(0xFFFFFFFF),
      styleEtiquette: const TextStyle(fontSize: 11, color: Color(0xFFFFFFFF)),
      cache: cache,
      survol: survol,
      statistiques: stats,
    );

    (int, int) image(int? survol) {
      final Stopwatch dessin = Stopwatch()..start();
      final ui.PictureRecorder r = ui.PictureRecorder();
      peintre(survol).paint(Canvas(r), taille);
      final ui.Picture picture = r.endRecording();
      dessin.stop();
      picture.dispose();
      return (dessin.elapsedMicroseconds, stats.noeuds);
    }

    void mesurer(String cas, CameraGraphe c, {int? attendus}) {
      camera = c;
      // Préchauffage (compilation JIT, cache des étiquettes).
      for (int k = 0; k < 5; k++) {
        image(null);
      }
      final List<int> durees = <int>[];
      for (int k = 0; k < 40; k++) {
        // Image sur deux avec un survol (focus, voisins, estompage).
        durees.add(image(k.isEven ? null : k * 37 % 2000).$1);
      }
      durees.sort();
      final double mediane = durees[durees.length ~/ 2] / 1000;
      final double p90 = durees[(durees.length * 0.9).floor()] / 1000;
      // ignore: avoid_print — mesure affichée dans le rapport de test.
      print(
        'MESURE $cas — 2 000 nœuds / ${g.aretes.length} arêtes '
        '(${stats.noeuds} visibles, ${stats.etiquettes} étiquettes) : '
        'médiane ${mediane.toStringAsFixed(1)} ms, '
        '90 % sous ${p90.toStringAsFixed(1)} ms, '
        'pire ${(durees.last / 1000).toStringAsFixed(1)} ms '
        '(≈ ${(1000 / mediane).floor()} images/s)',
      );
      if (attendus != null) expect(stats.noeuds, attendus);
      expect(mediane, lessThan(1000 / 30), reason: cas);
      expect(p90, lessThan(1000 / 30), reason: cas);
    }

    mesurer('graphe entier', toutVisible, attendus: 2000);
    mesurer('zoom avec étiquettes', avecEtiquettes);
    camera = toutVisible;

    // Rastérisation logicielle d'une image complète, pour information.
    final ui.PictureRecorder r = ui.PictureRecorder();
    peintre(null).paint(Canvas(r), taille);
    final ui.Picture picture = r.endRecording();
    final Stopwatch raster = Stopwatch()..start();
    final ui.Image img = await picture.toImage(1600, 1000);
    raster.stop();
    // ignore: avoid_print — mesure affichée dans le rapport de test.
    print(
      'MESURE rastérisation logicielle (sans GPU) : '
      '${raster.elapsedMilliseconds} ms',
    );
    img.dispose();
    picture.dispose();
    cache.dispose();
  });

  test('culling : zoomé sur une zone, seuls les visibles sont dessinés', () {
    final GrapheDonnees g = grapheAleatoire(2000);
    final SimulationForces s = SimulationForces(n: 2000, aretes: aretesAPlat(g))
      ..avancer(300);
    final StatistiquesDessin stats = StatistiquesDessin();
    final ui.PictureRecorder r = ui.PictureRecorder();
    PeintreGraphe(
      graphe: g,
      positions: ValueNotifier<Float32List?>(s.positionsF32()),
      camera: const CameraGraphe(echelle: 4, decalage: Offset(400, 300)),
      couleursTypes: const <String, Color>{},
      couleurDefaut: const Color(0xFF888888),
      couleursAretes: const <String, Color>{},
      couleurLien: const Color(0xFF444444),
      couleurSelection: const Color(0xFFFFFFFF),
      styleEtiquette: const TextStyle(fontSize: 11),
      cache: CacheEtiquettes(),
      statistiques: stats,
    ).paint(Canvas(r), const Size(800, 600));
    r.endRecording().dispose();
    expect(stats.noeuds, greaterThan(0));
    expect(stats.noeuds, lessThan(2000));
    expect(stats.aretes, lessThan(g.aretes.length));
  });

  test('MESURE : pas de simulation sur 2 000 nœuds', () {
    final GrapheDonnees g = grapheAleatoire(2000);
    final SimulationForces s = SimulationForces(
      n: g.noeuds.length,
      aretes: aretesAPlat(g),
    )..avancer(10); // préchauffage
    final Stopwatch chrono = Stopwatch()..start();
    s.avancer(50);
    final double ms = chrono.elapsedMicroseconds / 1000 / 50;
    // ignore: avoid_print — mesure affichée dans le rapport de test.
    print(
      'MESURE simulation 2 000 nœuds / ${g.aretes.length} arêtes : '
      '${ms.toStringAsFixed(2)} ms par pas (JIT de test)',
    );
    // Elle tourne dans un isolate : ce temps ne pèse pas sur l'image,
    // mais il doit rester raisonnable pour une mise en place rapide.
    expect(ms, lessThan(50));
  });
}
