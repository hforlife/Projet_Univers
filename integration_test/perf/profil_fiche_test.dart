// Profil de l'ouverture d'une fiche (mode profile) : chronologie avec le
// détail des widgets construits, écrite dans build/perf/profil_fiche.json.
//
//   flutter drive -d linux --profile \
//     --driver=test_driver/profil_driver.dart \
//     --target=integration_test/perf/profil_fiche_test.dart \
//     --dart-define=COFFRE=build/perf/univers [--dart-define=SCENARIO=graphe]
import 'dart:async';
import 'dart:developer' as dev;
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:projet_univers/app/projet_univers_app.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/routing/routeur_provider.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/espace/domain/section_espace.dart';
import 'package:projet_univers/features/espace/presentation/coque_espace.dart';
import 'package:projet_univers/features/graphe/presentation/graphe_vue.dart';
import 'package:re_editor/re_editor.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'generateur_univers.dart';

const String coffre = String.fromEnvironment('COFFRE');
const String scenario = String.fromEnvironment('SCENARIO');

void main() {
  final IntegrationTestWidgetsFlutterBinding binding =
      IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('profil : ouverture de fiches', (WidgetTester tester) async {
    final UniversGenere univers = genererUnivers(
      Directory(coffre),
      ecrire: false,
    );
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final ProviderContainer c = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(c.dispose);
    tester.view
      ..physicalSize = const Size(1600, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const ProjetUniversApp()),
    );
    await tester.pumpAndSettle();
    await c.read(coffreOuvertControleurProvider.notifier).ouvrir(coffre);
    await c.read(synchronisationFichesProvider.future);
    c.read(routeurProvider).go(RouteApp.espace.chemin);
    for (int i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }

    if (scenario == 'graphe') {
      // Graphe global : mêmes gestes que le benchmark (survol, molette,
      // glisser), 3 s tracées.
      await tester.tap(
        find.byKey(ClesCoque.section(SectionEspace.graphe)).first,
      );
      while (find.byKey(ClesGraphe.canevas).evaluate().isEmpty) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      for (int i = 0; i < 180; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final Offset centre = tester.getCenter(find.byKey(ClesGraphe.canevas));
      await binding.traceAction(() async {
        final Stopwatch t = Stopwatch()..start();
        int k = 0;
        while (t.elapsed < const Duration(seconds: 3)) {
          final TestPointer souris = TestPointer(1, PointerDeviceKind.mouse);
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
      }, streams: const <String>['Dart', 'Embedder']);
      return;
    }

    final math.Random hasard = math.Random(3);
    final List<double> durees = <double>[];
    debugProfileBuildsEnabled = true;
    debugProfileLayoutsEnabled = true;
    await binding.traceAction(() async {
      for (int i = 0; i < 4; i++) {
        final String chemin =
            univers.chemins[hasard.nextInt(univers.chemins.length)];
        dev.Timeline.instantSync('PUSH');
        final Stopwatch t = Stopwatch()..start();
        unawaited(
          c
              .read(routeurProvider)
              .push(
                Uri(
                  path: RouteApp.fiche.chemin,
                  queryParameters: <String, String>{
                    RouteApp.parametreChemin: chemin,
                  },
                ).toString(),
              ),
        );
        while (find.byType(CodeEditor).evaluate().isEmpty) {
          await tester.pump(const Duration(milliseconds: 4));
        }
        durees.add(t.elapsedMicroseconds / 1000);
        dev.Timeline.instantSync('TROUVE');
        for (int k = 0; k < 30; k++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        c.read(routeurProvider).pop();
        while (find.byType(CodeEditor).evaluate().isNotEmpty) {
          await tester.pump(const Duration(milliseconds: 4));
        }
        for (int k = 0; k < 10; k++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
      }
    });
    debugProfileBuildsEnabled = false;
    debugProfileLayoutsEnabled = false;
    // ignore: avoid_print — profil.
    print('OUVERTURES ${durees.map((double d) => d.round()).toList()}');
    debugPrint('fin');
  }, timeout: const Timeout(Duration(minutes: 10)));
}
