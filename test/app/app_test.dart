import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/type_entite.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/routing/routeur_provider.dart';
import 'package:projet_univers/features/accueil/presentation/accueil_screen.dart';
import 'package:projet_univers/features/espace/presentation/espace_screen.dart';
import 'package:projet_univers/features/parametres/data/preferences_repository.dart';
import 'package:projet_univers/features/parametres/presentation/parametres_screen.dart';

import '../helpers/pump_app.dart';

void main() {
  group('Démarrage', () {
    testWidgets("affiche l'accueil traduit en français, thème sombre", (
      WidgetTester tester,
    ) async {
      await monterApp(tester);

      expect(find.byType(AccueilScreen), findsOneWidget);
      expect(find.text('Projet Univers'), findsOneWidget);
      expect(find.text('Créer mon univers'), findsOneWidget);
      expect(find.text('Ouvrir un univers'), findsOneWidget);
      expect(find.text('Système de pouvoir'), findsOneWidget);
      for (final TypeEntite type in TypeEntite.values) {
        expect(find.byKey(ValueKey<TypeEntite>(type)), findsOneWidget);
      }

      final MaterialApp app = materialApp(tester);
      expect(app.themeMode, ThemeMode.dark);
      expect(app.locale, const Locale('fr'));
      final BuildContext contexte = tester.element(find.byType(AccueilScreen));
      expect(Theme.of(contexte).brightness, Brightness.dark);
      expect(Localizations.localeOf(contexte), const Locale('fr'));
    });

    testWidgets('les boutons de coffre sont actifs', (
      WidgetTester tester,
    ) async {
      await monterApp(tester);
      for (final String libelle in <String>[
        'Créer mon univers',
        'Ouvrir un univers',
        'Importer un univers (.zip)',
      ]) {
        final ButtonStyleButton bouton = tester.widget<ButtonStyleButton>(
          find.ancestor(
            of: find.text(libelle),
            matching: find.byWidgetPredicate(
              (Widget w) => w is ButtonStyleButton,
            ),
          ),
        );
        expect(bouton.onPressed, isNotNull, reason: libelle);
      }
    });

    testWidgets('respecte les préférences enregistrées', (
      WidgetTester tester,
    ) async {
      await monterApp(
        tester,
        preferencesInitiales: <String, Object>{
          ClesPreferences.modeTheme: 'clair',
          ClesPreferences.langue: 'en',
        },
      );
      final MaterialApp app = materialApp(tester);
      expect(app.themeMode, ThemeMode.light);
      expect(app.locale, const Locale('en'));
    });
  });

  group('Navigation', () {
    testWidgets("ouvre les paramètres depuis l'accueil puis revient", (
      WidgetTester tester,
    ) async {
      await monterApp(tester);
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      expect(find.byType(ParametresScreen), findsOneWidget);

      // pageBack() cherche l'infobulle anglaise « Back » : on tape le bouton.
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(AccueilScreen), findsOneWidget);
    });

    testWidgets("ouvre l'espace de travail vide", (WidgetTester tester) async {
      final ProviderContainer conteneur = await monterApp(tester);
      conteneur.read(routeurProvider).go(RouteApp.espace.chemin);
      await tester.pumpAndSettle();
      expect(find.byType(EspaceScreen), findsOneWidget);
      expect(find.text('Aucun univers ouvert'), findsOneWidget);
    });

    testWidgets('une route inconnue affiche « Page introuvable »', (
      WidgetTester tester,
    ) async {
      final ProviderContainer conteneur = await monterApp(tester);
      conteneur.read(routeurProvider).go('/nulle-part');
      await tester.pumpAndSettle();
      expect(find.text('Page introuvable'), findsWidgets);

      await tester.tap(find.text("Retour à l'accueil"));
      await tester.pumpAndSettle();
      expect(find.byType(AccueilScreen), findsOneWidget);
    });

    test('les routes sont déclarées', () {
      expect(RouteApp.values.map((RouteApp r) => r.chemin), <String>[
        '/',
        '/espace',
        '/coffres/nouveau',
        '/fiche',
        '/manuscrit',
        '/lire',
        '/graphe',
        '/toile',
        '/carte',
        '/carte/editer',
        '/sauvegardes',
        '/corbeille',
        '/guide',
        '/parametres',
      ]);
    });
  });

  group('Paramètres', () {
    Future<ProviderContainer> ouvrirParametres(WidgetTester tester) async {
      final ProviderContainer conteneur = await monterApp(tester);
      final GoRouter routeur = conteneur.read(routeurProvider);
      unawaited(routeur.push(RouteApp.parametres.chemin));
      await tester.pumpAndSettle();
      return conteneur;
    }

    testWidgets('passer en thème clair change le thème de toute l’appli', (
      WidgetTester tester,
    ) async {
      await ouvrirParametres(tester);
      await tester.tap(find.text('Clair'));
      await tester.pumpAndSettle();
      expect(materialApp(tester).themeMode, ThemeMode.light);
      final BuildContext contexte = tester.element(
        find.byType(ParametresScreen),
      );
      expect(Theme.of(contexte).brightness, Brightness.light);
    });

    testWidgets("passer en anglais change la locale de l'appli", (
      WidgetTester tester,
    ) async {
      await ouvrirParametres(tester);
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      final BuildContext contexte = tester.element(
        find.byType(ParametresScreen),
      );
      expect(Localizations.localeOf(contexte), const Locale('en'));
      // EN encore vide : les textes restent en français.
      expect(find.text('Paramètres'), findsWidgets);
    });
  });
}
