import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/routing/routeur_provider.dart';
import 'package:projet_univers/features/coffres/data/coffres_recents_repository.dart';
import 'package:projet_univers/features/coffres/presentation/assistant_creation_screen.dart';

import '../../helpers/plateforme_factice.dart';
import '../../helpers/pump_app.dart';

void main() {
  group('Accueil', () {
    testWidgets('sans coffre récent, affiche une invitation', (
      WidgetTester tester,
    ) async {
      await monterApp(tester);
      expect(find.text('Coffres récents'), findsOneWidget);
      expect(
        find.text('Aucun coffre récent. Crée ton premier univers !'),
        findsOneWidget,
      );
    });

    testWidgets('liste les coffres récents et permet de les oublier', (
      WidgetTester tester,
    ) async {
      await monterApp(
        tester,
        preferencesInitiales: <String, Object>{
          CoffresRecentsRepository.cle:
              '[{"racine":"/introuvable/Kaabu","nom":"Kaabu",'
              '"ouvertLe":"2026-11-27T10:00:00.000Z"}]',
        },
      );
      expect(find.text('Kaabu'), findsOneWidget);
      expect(find.text('Dossier introuvable'), findsOneWidget);

      await tester.ensureVisible(find.byTooltip('Retirer de la liste'));
      await tester.tap(find.byTooltip('Retirer de la liste'));
      await tester.pumpAndSettle();
      expect(find.text('Kaabu'), findsNothing);
    });

    testWidgets("« Créer un coffre » ouvre l'assistant", (
      WidgetTester tester,
    ) async {
      await monterApp(tester);
      await tester.tap(find.text('Créer un coffre'));
      await tester.pumpAndSettle();
      expect(find.byType(AssistantCreationScreen), findsOneWidget);
    });
  });

  group('Assistant de création', () {
    Future<void> ouvrirAssistant(
      WidgetTester tester, {
      bool android = false,
    }) async {
      final ProviderContainer c = await monterApp(
        tester,
        plateforme: PlateformeFactice(
          dossierParDefaut: '/coffres-test',
          android: android,
        ),
      );
      unawaited(c.read(routeurProvider).push(RouteApp.nouveauCoffre.chemin));
      await tester.pumpAndSettle();
    }

    testWidgets('refuse un nom vide', (WidgetTester tester) async {
      await ouvrirAssistant(tester);
      await tester.ensureVisible(find.byKey(ClesAssistant.creer));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ClesAssistant.creer));
      await tester.pumpAndSettle();
      expect(find.text('Donne un nom à ton univers.'), findsOneWidget);
    });

    testWidgets('propose les trois modèles et montre le dossier final', (
      WidgetTester tester,
    ) async {
      await ouvrirAssistant(tester);
      expect(find.text('Vide'), findsOneWidget);
      expect(find.text('Mon univers'), findsOneWidget);
      expect(find.text('Univers existant'), findsOneWidget);

      await tester.enterText(find.byKey(ClesAssistant.nom), 'Kaabu: Empire');
      await tester.pump();
      expect(
        find.text('Le coffre sera créé dans : /coffres-test/Kaabu- Empire'),
        findsOneWidget,
      );
      expect(find.text('Emplacement'), findsOneWidget);
    });

    testWidgets("sur Android, l'emplacement n'est pas proposé", (
      WidgetTester tester,
    ) async {
      await ouvrirAssistant(tester, android: true);
      expect(find.text('Emplacement'), findsNothing);
    });
  });
}
