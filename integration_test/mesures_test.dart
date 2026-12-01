// Mesures des exigences non fonctionnelles sur un vrai appareil :
// ouverture d'un coffre de 2 000 fiches, parcours des écrans, mémoire.
//
//   dart run tool/generer_coffre.dart /tmp/c2000 2000
//   flutter drive --profile --driver=test_driver/integration_test.dart \
//     --target=integration_test/mesures_test.dart \
//     --dart-define=COFFRE=/tmp/c2000 -d linux
//
// Sans COFFRE, le coffre est généré sur place (Android).
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:projet_univers/app/projet_univers_app.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/routing/routeur_provider.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/espace/domain/section_espace.dart';
import 'package:projet_univers/features/espace/presentation/coque_espace.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String coffreFourni = String.fromEnvironment('COFFRE');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('mesures : coffre de 2 000 fiches', (WidgetTester tester) async {
    // ignore: avoid_print — résultats dans le journal du test.
    void mesure(String m) => print('MESURE $m');
    String mo(int octets) => '${(octets / 1048576).toStringAsFixed(0)} Mo';

    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String racine = coffreFourni.isNotEmpty
        ? coffreFourni
        : _generer(Directory.systemTemp.createTempSync('c2000_').path);

    final ProviderContainer c = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const ProjetUniversApp()),
    );
    await tester.pumpAndSettle();
    mesure('mémoire à l’accueil : ${mo(ProcessInfo.currentRss)}');

    final Stopwatch chrono = Stopwatch()..start();
    final Result<CoffreOuvert> r = await c
        .read(coffreOuvertControleurProvider.notifier)
        .ouvrir(racine);
    expect(r.failureOuNull, isNull, reason: '${r.failureOuNull}');
    await c.read(synchronisationFichesProvider.future);
    mesure('ouverture + indexation : ${chrono.elapsedMilliseconds} ms');
    c.read(routeurProvider).go(RouteApp.espace.chemin);
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    for (final SectionEspace s in RailEspace.principales) {
      await tester.tap(find.byKey(ClesCoque.section(s)).first);
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      mesure('mémoire après ${s.name} : ${mo(ProcessInfo.currentRss)}');
    }
    mesure('mémoire maximale : ${mo(ProcessInfo.maxRss)}');
    mesure('détail : ${_detailMemoire()}');
    // Exigence : moins de 250 Mo de mémoire propre à l'appli (hors
    // bibliothèques partagées du système, comptées dans RssFile).
    if (_memoirePropre() case final int propre) {
      mesure('mémoire propre : ${mo(propre)}');
      expect(propre, lessThan(250 * 1048576));
    }
    await c.read(coffreOuvertControleurProvider.notifier).fermer();
  });
}

/// Mémoire propre et partagée (Linux, Android : /proc/self/status).
/// RssFile : bibliothèques partagées (GTK, pilotes graphiques…).
String _detailMemoire() {
  try {
    return File('/proc/self/status')
        .readAsLinesSync()
        .where((String l) => l.startsWith('Rss'))
        .map((String l) => l.replaceAll(RegExp(r'\s+'), ' '))
        .join(', ');
  } on FileSystemException {
    return 'indisponible';
  }
}

/// RssAnon + RssShmem en octets, ou `null` hors Linux/Android.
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

/// Petit générateur autonome (plus simple que
/// tool/generer_coffre.dart) pour les appareils sans accès au poste.
String _generer(String dossier) {
  const List<String> types = <String>['personnage', 'lieu', 'faction'];
  for (int i = 0; i < 2000; i++) {
    final String type = types[i % types.length];
    final int a = (i * 7 + 3) % 2000;
    final int b = (i * 13 + 5) % 2000;
    File('$dossier/$type/Fiche $i.md')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(
        '---\ntype: $type\ntitre: Fiche $i\n---\n\n'
        'Liée à [[Fiche $a]] et [[Fiche $b]].\n',
      );
  }
  return dossier;
}
