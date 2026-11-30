// Mesure RÉELLE des images par seconde de l'éditeur de toile (lot V2-2 :
// 1 000 éléments à 30 images/s ou plus), dans l'appli de bureau, GPU
// compris :
//
//   flutter drive -d linux --profile \
//     --driver=test_driver/integration_test.dart \
//     --target=integration_test/toile_images_test.dart
//
// La vue d'ensemble est déplacée en continu, toute la toile est glissée,
// puis la vue détaillée la plus chargée (zoom 32 %) est parcourue.
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/theme_app.dart';
import 'package:projet_univers/features/toiles/application/editeur_toile.dart';
import 'package:projet_univers/features/toiles/domain/camera_toile.dart';
import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';
import 'package:projet_univers/features/toiles/presentation/editeur_toile_vue.dart';

/// 1 000 éléments : 40 groupes de 24 cartes, flèches entre voisines.
Toile grandeToile() {
  final List<ElementToile> e = <ElementToile>[];
  final List<ConnexionToile> c = <ConnexionToile>[];
  for (int g = 0; g < 40; g++) {
    final int gx = (g % 8) * 2200;
    final int gy = (g ~/ 8) * 1500;
    e.add(
      ElementGroupe(
        id: 'g$g',
        x: gx - 40,
        y: gy - 40,
        largeur: 2000,
        hauteur: 1300,
        libelle: 'Groupe $g',
        couleur: CouleurToile('${1 + g % 6}'),
      ),
    );
    for (int i = 0; i < 24; i++) {
      final String id = 'n${g}_$i';
      e.add(
        ElementTexte(
          id: id,
          x: gx + (i % 6) * 320,
          y: gy + (i ~/ 6) * 300,
          largeur: 260,
          hauteur: 200,
          texte: '# Carte $g-$i\nUn paragraphe de texte pour la carte.',
        ),
      );
      if (i > 0) {
        c.add(ConnexionToile(id: 'e$id', de: 'n${g}_${i - 1}', vers: id));
      }
    }
  }
  return Toile(elements: e, connexions: c);
}

void main() {
  final IntegrationTestWidgetsFlutterBinding binding =
      IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('toile de 1 000 éléments : images par seconde réelles', (
    WidgetTester tester,
  ) async {
    final EditeurToile editeur = EditeurToile(
      toile: grandeToile(),
      enregistrer: (Toile t) async => Succes<Toile>(t),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeApp.sombre,
        locale: const Locale('fr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<Object?>>[
          ...GlobalMaterialLocalizations.delegates,
          ...AppLocalizations.localizationsDelegates,
        ],
        home: Scaffold(body: EditeurToileVue(editeur: editeur)),
      ),
    );
    await tester.pumpAndSettle();

    final List<FrameTiming> images = <FrameTiming>[];
    void collecter(List<FrameTiming> t) => images.addAll(t);
    SchedulerBinding.instance.addTimingsCallback(collecter);

    final Offset centre = tester.getCenter(
      find.byKey(ClesEditeurToile.canevas),
    );
    final Stopwatch chrono = Stopwatch()..start();
    int k = 0;
    final TestPointer souris = TestPointer(1, PointerDeviceKind.mouse);
    // 4 s : déplacements et zooms de la vue.
    while (chrono.elapsed < const Duration(seconds: 4)) {
      await tester.sendEventToBinding(souris.hover(centre));
      await tester.sendEventToBinding(
        souris.scroll(Offset(math.cos(k / 5) * 40, math.sin(k / 5) * 40)),
      );
      await tester.pump(const Duration(milliseconds: 16));
      k++;
    }
    // 3 s : toute la toile sélectionnée et glissée.
    editeur
      ..toutSelectionner()
      ..commencerGlissement();
    while (chrono.elapsed < const Duration(seconds: 7)) {
      editeur.glisser(Offset(k * 3.0, 0));
      await tester.pump(const Duration(milliseconds: 16));
      k++;
    }
    editeur
      ..finirGlissement()
      ..deselectionner();
    // 3 s : vue détaillée la plus chargée (zoom 32 %, ~200 cartes
    // complètes à l'écran), déplacée en continu.
    final EditeurToileVueState vue = tester.state<EditeurToileVueState>(
      find.byType(EditeurToileVue),
    );
    vue.camera.value = CameraToile(
      echelle: 0.32,
      decalage: -const Offset(2000, 1200) * 0.32,
    );
    while (chrono.elapsed < const Duration(seconds: 10)) {
      await tester.sendEventToBinding(
        souris.scroll(Offset(math.cos(k / 7) * 30, math.sin(k / 7) * 20)),
      );
      await tester.pump(const Duration(milliseconds: 16));
      k++;
    }
    SchedulerBinding.instance.removeTimingsCallback(collecter);

    double q(List<double> l, double p) =>
        l.isEmpty ? 0 : l[(l.length * p).floor().clamp(0, l.length - 1)];
    final List<double> builds = <double>[
      for (final FrameTiming t in images) t.buildDuration.inMicroseconds / 1000,
    ]..sort();
    final List<double> rasters = <double>[
      for (final FrameTiming t in images)
        t.rasterDuration.inMicroseconds / 1000,
    ]..sort();
    final Map<String, Object> rapport = <String, Object>{
      'images': images.length,
      'interface_ms_mediane': q(builds, 0.5).toStringAsFixed(1),
      'gpu_ms_mediane': q(rasters, 0.5).toStringAsFixed(1),
      'interface_ms_90pc': q(builds, 0.9).toStringAsFixed(1),
      'gpu_ms_90pc': q(rasters, 0.9).toStringAsFixed(1),
      'images_par_seconde_possibles':
          (1000 / math.max(q(builds, 0.5), q(rasters, 0.5))).floor(),
    };
    binding.reportData = <String, Object>{'toile_1000': rapport};
    // ignore: avoid_print — rapport de mesure.
    print('MESURE toile 1 000 éléments (appli réelle) : $rapport');
    expect(math.max(q(builds, 0.5), q(rasters, 0.5)), lessThan(1000 / 30));
    await tester.pumpWidget(const SizedBox());
    editeur.dispose();
  });
}
