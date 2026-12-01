// Critère du lot V2-6 : 1 000 événements sur 5 000 ans, zoom et
// déplacement fluides (30 images/s ou plus, soit 33 ms par image au
// plus). On mesure le coût d'une image complète sur le thread
// d'interface (enregistrement des commandes de dessin), comme pour le
// graphe et la toile.
@Tags(<String>['mesure'])
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/chronologie/domain/camera_frise.dart';
import 'package:projet_univers/features/chronologie/domain/couloirs.dart';
import 'package:projet_univers/features/chronologie/presentation/peintre_frise.dart';

/// 1 000 éléments sur 5 000 ans : 70 % de jours précis, 30 % de
/// périodes (de quelques jours à un siècle), 20 personnages.
List<ElementFrise> elements() {
  final math.Random r = math.Random(4);
  const int debut = -2000 * 365;
  const int etendue = 5000 * 365;
  return <ElementFrise>[
    for (int i = 0; i < 1000; i++)
      () {
        final int d = debut + r.nextInt(etendue);
        final int duree = r.nextDouble() < 0.7
            ? 0
            : r.nextInt(r.nextBool() ? 400 : 36500);
        return ElementFrise(
          entiteId: 'e$i',
          champ: 'periode',
          titre: 'Événement numéro $i',
          type: 'evenement',
          chemin: 'Evenements/e$i.md',
          debut: d,
          fin: d + duree,
          champs: <String, Object?>{
            'participants': <Object?>[
              '[[P${r.nextInt(20)}]]',
              '[[P${r.nextInt(20)}]]',
            ],
          },
        );
      }(),
  ];
}

void main() {
  test('1 000 événements sur 5 000 ans : moins de 33 ms par image', () {
    final List<ElementFrise> e = elements();
    const CatalogueCalendriers catalogue = CatalogueCalendriers.defaut;
    final List<Couloir> unique = Couloirs.calculer(
      e,
      ModeCouloirs.unique,
      resoudre: (_) => null,
    );
    final List<Couloir> parPersonnage = Couloirs.calculer(
      e,
      ModeCouloirs.personnages,
      resoudre: (String n) => (id: n, titre: n, type: 'personnage'),
    );
    const Size taille = Size(1600, 900);
    final CacheTextesFrise cache = CacheTextesFrise();
    const TextStyle style = TextStyle(fontSize: 11);

    double mesurer(List<Couloir> couloirs, CameraFrise Function(int i) camera) {
      final List<double> durees = <double>[];
      for (int i = 0; i < 60; i++) {
        final Stopwatch sw = Stopwatch()..start();
        final ui.PictureRecorder rec = ui.PictureRecorder();
        PeintreFrise(
          couloirs: couloirs,
          camera: camera(i),
          calendrier: Calendrier.gregorien,
          catalogue: catalogue,
          couleurDe: (_) => const Color(0xFFF28A4B),
          couleurCouloir: (_) => const Color(0xFFAB8DFA),
          palette: PaletteUnivers.sombre,
          style: style,
          cache: cache,
          placement: PlacementFrise(),
        ).paint(Canvas(rec), taille);
        rec.endRecording().dispose();
        sw.stop();
        // Les premières images remplissent le cache des textes.
        if (i >= 5) durees.add(sw.elapsedMicroseconds / 1000);
      }
      durees.sort();
      return durees[durees.length ~/ 2];
    }

    final CameraFrise tout = CameraFrise.cadrer(
      -2000 * 365,
      3000 * 365,
      taille.width - 170,
    );
    final Map<String, double> resultats = <String, double>{
      // Tout visible, déplacement continu.
      'vue d’ensemble, déplacement': mesurer(
        unique,
        (int i) => tout.deplacer(i * 7.0),
      ),
      // Zoom continu jusqu'au siècle.
      'zoom continu': mesurer(
        unique,
        (int i) => tout.zoomer(math.pow(1.08, i).toDouble(), 700),
      ),
      // 20 couloirs + Autres (seuls les visibles sont dessinés).
      'par personnage, déplacement': mesurer(
        parPersonnage,
        (int i) => tout.zoomer(4, 700).deplacer(i * 9.0),
      ),
      // Zoom au mois : étiquettes et graduations nombreuses.
      'zoom au mois': mesurer(
        unique,
        (int i) =>
            CameraFrise(origine: 1000 * 365 + i * 3.0, joursParPixel: 0.5),
      ),
    };
    for (final MapEntry<String, double> r in resultats.entries) {
      // ignore: avoid_print — rapport de mesure.
      print(
        'MESURE frise — ${r.key} : médiane ${r.value.toStringAsFixed(1)} ms',
      );
      expect(r.value, lessThan(1000 / 30), reason: r.key);
    }
    cache.vider();
  });
}
