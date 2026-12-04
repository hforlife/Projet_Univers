// Benchmark du lot V3-1 : mesure chaque objectif de la section 3 de
// docs/versions/Version 3.md sur un univers de 10 000 fiches, 30 000 liens
// et 50 toiles, dans l'appli réelle en mode profile.
//
//   tool/benchmark.sh                      # tout, rapport + comparaison
//
// ou, à la main :
//
//   dart run integration_test/perf/generateur_univers.dart /tmp/u10k
//   flutter drive -d linux --profile \
//     --driver=test_driver/perf_driver.dart \
//     --target=integration_test/perf/benchmark_test.dart \
//     --dart-define=COFFRE=/tmp/u10k
//
// Sans COFFRE, l'univers est généré sur place (Android). Les mesures sont
// renvoyées au pilote (binding.reportData), qui écrit le rapport JSON et
// le compare au précédent.
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/app/projet_univers_app.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/routing/routeur_provider.dart';
import 'package:projet_univers/features/cartes/application/cartes_providers.dart';
import 'package:projet_univers/features/cartes/data/carte_repository.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/cartes/presentation/visionneuse_carte.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/espace/domain/section_espace.dart';
import 'package:projet_univers/features/espace/presentation/coque_espace.dart';
import 'package:projet_univers/features/graphe/application/graphe_providers.dart';
import 'package:projet_univers/features/graphe/presentation/graphe_vue.dart';
import 'package:projet_univers/features/recherche/data/recherche_repository.dart';
import 'package:projet_univers/features/toiles/presentation/editeur_toile_vue.dart';
import 'package:re_editor/re_editor.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'generateur_univers.dart';
import 'mesure_images.dart';

const String coffreFourni = String.fromEnvironment('COFFRE');

/// Nombre de fiches de l'univers généré sur place (sans COFFRE).
const int fichesSurPlace = int.fromEnvironment('FICHES', defaultValue: 10000);

/// Objectif « Graphe global » : 5 000 nœuds affichés.
const int noeudsGraphe = 5000;

/// Recherches mesurées (mots fréquents, rares, préfixes, absents).
const List<String> recherches = <String>[
  'royaume',
  'roi',
  'griot forgeron',
  'épopée',
  'ka',
  'b',
  'mémoire ancêtre',
  'xyzintrouvable',
  'trahison prophétie',
  'Kama 42',
];

void main() {
  final IntegrationTestWidgetsFlutterBinding binding =
      IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('benchmark V3 : univers de 10 000 fiches', (
    WidgetTester tester,
  ) async {
    final Map<String, Object> mesures = <String, Object>{};
    void noter(String cle, Object valeur) {
      mesures[cle] = valeur;
      // ignore: avoid_print — journal du benchmark.
      print('MESURE $cle : $valeur');
    }

    // --- Univers ---------------------------------------------------------
    final String racine = coffreFourni.isNotEmpty
        ? coffreFourni
        : Directory.systemTemp.createTempSync('univers_perf_').path;
    // Univers fourni : celui du générateur, aux réglages par défaut.
    final ParametresUnivers parametres = coffreFourni.isNotEmpty
        ? const ParametresUnivers()
        : const ParametresUnivers(
            // Réglable par --dart-define=FICHES=… : pas une valeur fixe.
            // ignore: avoid_redundant_argument_values
            fiches: fichesSurPlace,
          );
    final UniversGenere univers = genererUnivers(
      Directory(racine),
      p: parametres,
      ecrire: coffreFourni.isEmpty,
    );
    noter('univers_fiches', univers.chemins.length);
    noter('univers_toiles', univers.toiles.length);
    // Index effacé : la première ouverture indexe tout (mesure stable).
    for (final String f in <String>['', '-wal', '-shm']) {
      final File fichier = File('$racine/.univers/index.sqlite$f');
      if (fichier.existsSync()) fichier.deleteSync();
    }

    SharedPreferences.setMockInitialValues(<String, Object>{
      ReglagesGrapheControleur.clePlafond: noeudsGraphe,
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final ProviderContainer c = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(c.dispose);
    // Fenêtre de bureau fixe (1600 × 1000) : l'explorateur n'apparaît
    // qu'au-delà de EspaceScreen.largeurExplorateur, et les mesures
    // d'images dépendent de la surface dessinée.
    tester.view
      ..physicalSize = const Size(1600, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const ProjetUniversApp()),
    );
    await tester.pumpAndSettle();
    noter('memoire_accueil_mo', _mo(ProcessInfo.currentRss));

    // --- 1. Première ouverture : indexation complète ----------------------
    final CoffreOuvertControleur coffres = c.read(
      coffreOuvertControleurProvider.notifier,
    );
    Stopwatch chrono = Stopwatch()..start();
    Result<CoffreOuvert> r = await coffres.ouvrir(racine);
    expect(r.failureOuNull, isNull, reason: '${r.failureOuNull}');
    await c.read(synchronisationFichesProvider.future);
    noter('ouverture_premiere_ms', chrono.elapsedMilliseconds);
    await coffres.fermer();
    await _attendre(tester, const Duration(milliseconds: 500));

    // --- 2. Réouverture : l'index seul, jusqu'aux premières cartes ---------
    chrono = Stopwatch()..start();
    r = await coffres.ouvrir(racine);
    expect(r.failureOuNull, isNull);
    c.read(routeurProvider).go(RouteApp.espace.chemin);
    final Finder carte = find.byWidgetPredicate(
      (Widget w) => '${w.key}'.contains('fiches.carte.'),
    );
    await _pomperJusqua(tester, () => carte.evaluate().isNotEmpty);
    noter('ouverture_index_ms', chrono.elapsedMilliseconds);
    await c.read(synchronisationFichesProvider.future);
    noter('synchro_reouverture_ms', chrono.elapsedMilliseconds);
    await _attendre(tester, const Duration(seconds: 1));

    // --- 3. Défilement : grille des fiches, puis explorateur ---------------
    final Finder grille = find
        .ancestor(of: carte.first, matching: find.byType(Scrollable))
        .first;
    noter(
      'defilement_grille',
      (await mesurerImages(() => _defiler(tester, grille))).versJson(),
    );
    // Ancré sur le panneau : les lignes défilées sortent de l'arbre.
    final Finder explorateur = find
        .descendant(
          of: find.byType(PanneauExplorateur),
          matching: find.byType(Scrollable),
        )
        .first;
    noter(
      'defilement_explorateur',
      (await mesurerImages(() => _defiler(tester, explorateur))).versJson(),
    );

    // --- 4. Recherche (index, sans l'interface) ---------------------------
    final CoffreOuvert ouvert = c.read(coffreOuvertControleurProvider)!;
    final RechercheRepository recherche = RechercheRepository(ouvert.index);
    await recherche.rechercher('chauffe'); // Premier appel : préparation.
    final List<double> durees = <double>[];
    for (int tour = 0; tour < 3; tour++) {
      for (final String q in recherches) {
        final Stopwatch t = Stopwatch()..start();
        await recherche.rechercher(q);
        durees.add(t.elapsedMicroseconds / 1000);
      }
    }
    durees.sort();
    noter('recherche_ms_mediane', _arrondi(centile(durees, 0.5)));
    noter('recherche_ms_max', _arrondi(durees.last));

    // --- 5. Ouverture d'une fiche (20 fiches au hasard) --------------------
    final math.Random hasard = math.Random(3);
    final List<double> ouvertures = <double>[];
    for (int i = 0; i < 20; i++) {
      final String chemin =
          univers.chemins[hasard.nextInt(univers.chemins.length)];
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
      await _pomperJusqua(
        tester,
        () => find.byType(CodeEditor).evaluate().isNotEmpty,
      );
      ouvertures.add(t.elapsedMicroseconds / 1000);
      if (i < 19) {
        c.read(routeurProvider).pop();
        await _pomperJusqua(
          tester,
          () => find.byType(CodeEditor).evaluate().isEmpty,
        );
      }
    }
    ouvertures.sort();
    noter('ouverture_fiche_ms_mediane', _arrondi(centile(ouvertures, 0.5)));
    noter('ouverture_fiche_ms_90pc', _arrondi(centile(ouvertures, 0.9)));

    // --- 6. Saisie : 120 frappes dans le texte de la dernière fiche --------
    final CodeLineEditingController texte = tester
        .widget<CodeEditor>(find.byType(CodeEditor))
        .controller!;
    final StatsImages saisie = await mesurerImages(() async {
      for (int i = 0; i < 120; i++) {
        texte.replaceSelection(i % 12 == 11 ? ' ' : 'a');
        await tester.pump(const Duration(milliseconds: 33));
      }
      // Laisser partir la sauvegarde automatique (2 s) pendant la mesure.
      await _attendre(tester, const Duration(milliseconds: 2600));
    });
    noter('saisie', saisie.versJson());
    c.read(routeurProvider).pop();
    await _attendre(tester, const Duration(milliseconds: 500));

    // --- 7. Graphe global (5 000 nœuds) ------------------------------------
    await tester.tap(find.byKey(ClesCoque.section(SectionEspace.graphe)).first);
    await _pomperJusqua(
      tester,
      () => find.byKey(ClesGraphe.canevas).evaluate().isNotEmpty,
    );
    // Laisser la simulation démarrer (positions envoyées par l'isolate).
    await _attendre(tester, const Duration(seconds: 3));
    noter(
      'graphe',
      (await mesurerImages(
        () => _manipuler(tester, find.byKey(ClesGraphe.canevas)),
      )).versJson(),
    );
    noter('memoire_apres_graphe_mo', _mo(ProcessInfo.currentRss));

    // --- 8. Grande toile (2 000 éléments) ----------------------------------
    unawaited(
      c
          .read(routeurProvider)
          .push(
            Uri(
              path: RouteApp.toile.chemin,
              queryParameters: <String, String>{
                RouteApp.parametreChemin: univers.toiles.first,
              },
            ).toString(),
          ),
    );
    final Stopwatch tToile = Stopwatch()..start();
    await _pomperJusqua(
      tester,
      () => find.byKey(ClesEditeurToile.canevas).evaluate().isNotEmpty,
    );
    noter('ouverture_toile_ms', tToile.elapsedMilliseconds);
    await _attendre(tester, const Duration(seconds: 2));
    noter(
      'toile',
      (await mesurerImages(
        () => _manipuler(tester, find.byKey(ClesEditeurToile.canevas)),
      )).versJson(),
    );
    c.read(routeurProvider).pop();
    await _attendre(tester, const Duration(seconds: 1));

    // --- 9. Carte 8K (8192 × 4608) ouverte ---------------------------------
    // Objectif mémoire de la section 3 : univers et carte 8K ouverte.
    const String carte8k = 'Cartes/Monde 8K.carte';
    if (!File(p.join(racine, carte8k, 'carte.json')).existsSync()) {
      final String png = p.join(Directory.systemTemp.path, 'monde_8k.png');
      await compute(_ecrireImage8k, png);
      final Result<Carte> r = await CarteRepository(racine)
          .importer(image: png, titre: 'Monde 8K');
      expect(r.failureOuNull, isNull);
      File(png).deleteSync();
    }
    // Comme l'appli après un import : la liste des cartes est relue.
    c.invalidate(cartesProvider);
    unawaited(
      c
          .read(routeurProvider)
          .push(
            Uri(
              path: RouteApp.carte.chemin,
              queryParameters: <String, String>{
                RouteApp.parametreChemin: carte8k,
              },
            ).toString(),
          ),
    );
    await _pomperJusqua(
      tester,
      () => find.byKey(ClesCarte.vue).evaluate().isNotEmpty,
    );
    await _attendre(tester, const Duration(seconds: 2));
    noter(
      'carte_8k',
      (await mesurerImages(() => _manipuler(tester, find.byKey(ClesCarte.vue))))
          .versJson(),
    );
    await _attendre(tester, const Duration(seconds: 2));

    // --- 10. Mémoire (carte 8K ouverte) ------------------------------------
    noter('memoire_max_mo', _mo(ProcessInfo.maxRss));
    if (_memoirePropre() case final int propre) {
      noter('memoire_propre_mo', _mo(propre));
    }
    c.read(routeurProvider).pop();

    binding.reportData = <String, Object>{'mesures': mesures};
    await coffres.fermer();
  }, timeout: const Timeout(Duration(minutes: 20)));
}

int _mo(int octets) => (octets / 1048576).round();

double _arrondi(double v) => double.parse(v.toStringAsFixed(1));

/// Laisse passer [d] en dessinant les images (temps réel).
Future<void> _attendre(WidgetTester tester, Duration d) async {
  final Stopwatch t = Stopwatch()..start();
  while (t.elapsed < d) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Dessine des images jusqu'à ce que [condition] soit vraie (60 s au plus).
Future<void> _pomperJusqua(
  WidgetTester tester,
  bool Function() condition,
) async {
  final Stopwatch t = Stopwatch()..start();
  while (!condition()) {
    if (t.elapsed > const Duration(seconds: 60)) {
      throw TimeoutException('Condition jamais atteinte', t.elapsed);
    }
    await tester.pump(const Duration(milliseconds: 4));
  }
}

/// 5 s de défilement : lancers vers le bas puis vers le haut.
Future<void> _defiler(WidgetTester tester, Finder zone) async {
  final Stopwatch t = Stopwatch()..start();
  int k = 0;
  while (t.elapsed < const Duration(seconds: 5)) {
    await tester.fling(
      zone,
      Offset(0, k.isEven ? -600 : 600) * (k % 4 < 2 ? 1 : -1),
      2500,
    );
    await _attendre(tester, const Duration(milliseconds: 400));
    k++;
  }
}

/// 6 s de zoom à la molette et de déplacements sur [zone].
Future<void> _manipuler(WidgetTester tester, Finder zone) async {
  final Offset centre = tester.getCenter(zone);
  final Stopwatch t = Stopwatch()..start();
  int k = 0;
  while (t.elapsed < const Duration(seconds: 6)) {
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
}

/// Image 8192 × 4608 : relief bruité et bandes (comme une vraie carte,
/// des tuiles qui ne se compressent pas toutes en aplats).
void _ecrireImage8k(String chemin) {
  final img.Image image = img.Image(width: 8192, height: 4608);
  final math.Random hasard = math.Random(8);
  for (int y = 0; y < 4608; y += 8) {
    for (int x = 0; x < 8192; x += 8) {
      final int v = 90 + hasard.nextInt(60) + (x ~/ 512) * 4;
      img.fillRect(
        image,
        x1: x,
        y1: y,
        x2: x + 7,
        y2: y + 7,
        color: img.ColorRgb8(v, 120 + (y ~/ 512) * 6, 200 - v ~/ 2),
      );
    }
  }
  File(chemin).writeAsBytesSync(img.encodePng(image, level: 1));
}

/// RssAnon + RssShmem en octets (Linux, Android), sinon `null`.
int? _memoirePropre() {
  try {
    int total = 0;
    for (final String l in File('/proc/self/status').readAsLinesSync()) {
      if (l.startsWith('RssAnon:') || l.startsWith('RssShmem:')) {
        total += int.parse(l.split(RegExp(r'\s+'))[1]) * 1024;
      }
    }
    return total;
  } on FileSystemException {
    return null;
  }
}
