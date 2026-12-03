import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/features/aide/application/aide_providers.dart';
import 'package:projet_univers/features/aide/domain/sujet_aide.dart';
import 'package:projet_univers/features/aide/presentation/aide.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppLocalizations l10n;
  setUpAll(() async {
    l10n = await AppLocalizations.delegate.load(const Locale('fr'));
  });

  group('SujetAide', () {
    test('chaque sujet a un titre et un texte', () {
      for (final SujetAide s in SujetAide.values) {
        expect(s.titre(l10n), isNotEmpty);
        expect(s.texte(l10n).length, greaterThan(40));
      }
    });

    test('recherche sans casse ni accents, tous les mots', () {
      expect(SujetAide.chronologie.correspond(l10n, 'EVENEMENT'), isTrue);
      expect(SujetAide.graphe.correspond(l10n, 'zoomer faction'), isTrue);
      expect(SujetAide.graphe.correspond(l10n, 'zoomer xyz'), isFalse);
      expect(SujetAide.toiles.correspond(l10n, ''), isTrue);
    });
  });

  Future<ProviderContainer> monter(
    WidgetTester tester,
    Widget enfant, {
    List<String> vues = const <String>[],
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      BullesVues.cle: vues,
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final ProviderContainer c = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          locale: const Locale('fr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<Object?>>[
            ...GlobalMaterialLocalizations.delegates,
            ...AppLocalizations.localizationsDelegates,
          ],
          home: Scaffold(body: enfant),
        ),
      ),
    );
    await tester.pump();
    return c;
  }

  testWidgets('bulle au premier usage, fermée pour de bon par « Compris »', (
    WidgetTester tester,
  ) async {
    final ProviderContainer c = await monter(
      tester,
      const BulleAide(sujet: SujetAide.graphe, child: Text('contenu')),
    );
    expect(find.byKey(ClesAide.bulle(SujetAide.graphe)), findsOneWidget);
    expect(find.text('contenu'), findsOneWidget);
    await tester.tap(find.byKey(ClesAide.compris));
    await tester.pump();
    expect(find.byKey(ClesAide.bulle(SujetAide.graphe)), findsNothing);
    expect(c.read(bullesVuesProvider), contains(SujetAide.graphe));
    final SharedPreferences prefs = c.read(sharedPreferencesProvider);
    expect(prefs.getStringList(BullesVues.cle), <String>['graphe']);
  });

  testWidgets('bulle déjà vue : rien ne s’affiche', (
    WidgetTester tester,
  ) async {
    await monter(
      tester,
      const BulleAide(sujet: SujetAide.graphe, child: Text('contenu')),
      vues: <String>['graphe'],
    );
    expect(find.byKey(ClesAide.bulle(SujetAide.graphe)), findsNothing);
  });

  testWidgets('la bulle garde l’état de l’écran en se fermant', (
    WidgetTester tester,
  ) async {
    await monter(
      tester,
      const BulleAide(sujet: SujetAide.fiche, child: TextField()),
    );
    await tester.enterText(find.byType(TextField), 'brouillon');
    await tester.tap(find.byKey(ClesAide.compris));
    await tester.pump();
    expect(find.text('brouillon'), findsOneWidget);
  });

  testWidgets('centre d’aide : sujet du contexte déplié, recherche', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await monter(
      tester,
      Builder(
        builder: (BuildContext context) => TextButton(
          onPressed: () => ouvrirAide(context, sujet: SujetAide.toiles),
          child: const Text('ouvrir'),
        ),
      ),
    );
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    expect(find.byKey(ClesAide.centre), findsOneWidget);
    expect(find.text(l10n.aideToilesTexte), findsOneWidget);

    await tester.enterText(find.byKey(ClesAide.recherche), 'corbeille');
    await tester.pumpAndSettle();
    expect(find.byKey(ClesAide.sujet(SujetAide.annuler)), findsOneWidget);
    expect(find.byKey(ClesAide.sujet(SujetAide.graphe)), findsNothing);

    await tester.enterText(find.byKey(ClesAide.recherche), 'zzzz');
    await tester.pumpAndSettle();
    expect(find.text(l10n.aideAucun), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(ClesAide.centre), findsNothing);
  });
}
