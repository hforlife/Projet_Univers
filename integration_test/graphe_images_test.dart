// Mesure RÉELLE des images par seconde du graphe (lot 5 : 2 000 nœuds à
// 30 images/s ou plus), dans l'appli de bureau, GPU compris :
//
//   flutter drive -d linux --profile \
//     --driver=test_driver/integration_test.dart \
//     --target=integration_test/graphe_images_test.dart
//
// Le graphe de 2 000 nœuds tourne avec le VRAI moteur (isolate) pendant
// que la vue est zoomée et déplacée en continu.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/core/theme/theme_app.dart';
import 'package:projet_univers/features/graphe/application/graphe_providers.dart';
import 'package:projet_univers/features/graphe/domain/graphe_donnees.dart';
import 'package:projet_univers/features/graphe/presentation/graphe_vue.dart';
import 'package:shared_preferences/shared_preferences.dart';

GrapheDonnees grapheAleatoire(int n, {int parNoeud = 3}) {
  final math.Random r = math.Random(7);
  const List<String> types = <String>[
    'personnage',
    'lieu',
    'faction',
    'evenement',
    'pouvoir',
    'objet',
    'espece',
    'note',
  ];
  return GrapheDonnees.construire(
    noeuds: <NoeudGraphe>[
      for (int i = 0; i < n; i++)
        NoeudGraphe(
          id: 'n$i',
          titre: 'Fiche $i',
          type: types[i % types.length],
          chemin: 'Notes/Fiche $i.md',
        ),
    ],
    liens: <(String, String)>[
      for (int i = 0; i < n * parNoeud; i++)
        ('n${r.nextInt(n)}', 'n${r.nextInt(n)}'),
    ],
    relations: <(String, String, String)>[
      for (int i = 0; i < (parNoeud == 0 ? 0 : n ~/ 4); i++)
        ('n${r.nextInt(n)}', 'n${r.nextInt(n)}', 'allie_de'),
    ],
  );
}

void main() {
  final IntegrationTestWidgetsFlutterBinding binding =
      IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('graphe de 2 000 nœuds : images par seconde réelles', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    // --dart-define=NOEUDS=… pour comparer (0 : coût de l'écran seul).
    const int nombre = int.fromEnvironment('NOEUDS', defaultValue: 2000);
    const int aretes = int.fromEnvironment('ARETES', defaultValue: 3);
    final GrapheDonnees g = grapheAleatoire(
      nombre,
      // Réglable par --dart-define=ARETES=… : la valeur n'est pas fixe.
      // ignore: avoid_redundant_argument_values
      parNoeud: aretes,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          grapheCoffreProvider.overrideWith((Ref ref) async => g),
        ],
        child: MaterialApp(
          theme: ThemeApp.sombre,
          locale: const Locale('fr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<Object?>>[
            ...GlobalMaterialLocalizations.delegates,
            ...AppLocalizations.localizationsDelegates,
          ],
          home: const Scaffold(body: GrapheVue()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Laisser la simulation démarrer (positions envoyées par l'isolate).
    await Future<void>.delayed(const Duration(seconds: 2));
    await tester.pump();

    final List<FrameTiming> images = <FrameTiming>[];
    void collecter(List<FrameTiming> t) => images.addAll(t);
    SchedulerBinding.instance.addTimingsCallback(collecter);

    // 6 s de manipulation continue : zoom à la molette et déplacements,
    // pendant que la simulation continue de bouger les nœuds.
    final Offset centre = tester.getCenter(find.byKey(ClesGraphe.canevas));
    final Stopwatch chrono = Stopwatch()..start();
    int k = 0;
    while (chrono.elapsed < const Duration(seconds: 6)) {
      final TestPointer souris = TestPointer(1, PointerDeviceKind.mouse);
      // La molette agit là où se trouve la souris.
      await tester.sendEventToBinding(souris.hover(centre));
      await tester.sendEventToBinding(
        souris.scroll(Offset(0, k.isEven ? -40 : 40)),
      );
      await tester.dragFrom(
        centre,
        Offset(math.cos(k / 3) * 30, math.sin(k / 3) * 30),
      );
      await tester.pump(const Duration(milliseconds: 16));
      k++;
    }
    SchedulerBinding.instance.removeTimingsCallback(collecter);

    final List<double> totales = <double>[
      for (final FrameTiming t in images) t.totalSpan.inMicroseconds / 1000,
    ]..sort();
    final List<double> rasters = <double>[
      for (final FrameTiming t in images)
        t.rasterDuration.inMicroseconds / 1000,
    ]..sort();
    final List<double> builds = <double>[
      for (final FrameTiming t in images) t.buildDuration.inMicroseconds / 1000,
    ]..sort();
    double q(List<double> l, double p) =>
        l.isEmpty ? 0 : l[(l.length * p).floor().clamp(0, l.length - 1)];
    final double secondes = chrono.elapsedMilliseconds / 1000;
    final Map<String, Object> rapport = <String, Object>{
      'images': images.length,
      'images_par_seconde_mesurees': (images.length / secondes).toStringAsFixed(
        1,
      ),
      'interface_ms_mediane': q(builds, 0.5).toStringAsFixed(1),
      'gpu_ms_mediane': q(rasters, 0.5).toStringAsFixed(1),
      'image_ms_mediane': q(totales, 0.5).toStringAsFixed(1),
      'image_ms_90pc': q(totales, 0.9).toStringAsFixed(1),
      'images_par_seconde_possibles': q(totales, 0.5) == 0
          ? 0
          : (1000 / math.max(q(builds, 0.5), q(rasters, 0.5))).floor(),
    };
    binding.reportData = <String, Object>{'graphe_2000': rapport};
    // ignore: avoid_print — rapport de mesure.
    print('MESURE graphe 2 000 nœuds (appli réelle) : $rapport');
    expect(images, isNotEmpty);
    // Une image tient dans 33 ms (30 images/s) : thread d'interface et GPU
    // travaillent en parallèle, le plus lent des deux fixe la cadence.
    expect(math.max(q(builds, 0.5), q(rasters, 0.5)), lessThan(1000 / 30));
  });
}
