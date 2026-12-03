import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/routing/routeur_provider.dart';
import 'package:projet_univers/features/coffres/data/coffres_recents_repository.dart';
import 'package:projet_univers/features/coffres/domain/genre_univers.dart';
import 'package:projet_univers/features/coffres/presentation/assistant_creation_screen.dart';

import '../../helpers/plateforme_factice.dart';
import '../../helpers/pump_app.dart';

void main() {
  group('Accueil', () {
    testWidgets('sans coffre récent, affiche une invitation', (
      WidgetTester tester,
    ) async {
      await monterApp(tester);
      expect(find.text('Univers récents'), findsOneWidget);
      expect(
        find.text('Aucun univers récent. Crée ton premier univers !'),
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

    testWidgets("« Créer mon univers » ouvre l'assistant", (
      WidgetTester tester,
    ) async {
      await monterApp(tester);
      await tester.tap(find.text('Créer mon univers'));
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

    testWidgets('étape 1 : refuse un nom vide', (WidgetTester tester) async {
      await ouvrirAssistant(tester);
      expect(find.text('Étape 1 sur 3'), findsOneWidget);
      await tester.tap(find.byKey(ClesAssistant.suivant));
      await tester.pumpAndSettle();
      expect(find.text('Donne un nom à ton univers.'), findsOneWidget);
      expect(find.text('Étape 1 sur 3'), findsOneWidget);
    });

    testWidgets('trois étapes : nom, genre, premier personnage', (
      WidgetTester tester,
    ) async {
      await ouvrirAssistant(tester);
      await tester.enterText(find.byKey(ClesAssistant.nom), 'Kaabu');
      await tester.tap(find.byKey(ClesAssistant.suivant));
      await tester.pumpAndSettle();

      expect(find.text('Étape 2 sur 3'), findsOneWidget);
      expect(find.text("Quel genre d'histoire ?"), findsOneWidget);
      await tester.tap(find.byKey(ClesAssistant.genre(GenreUnivers.mythes)));
      await tester.pump();
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(ClesAssistant.genre(GenreUnivers.mythes)),
            )
            .selected,
        isTrue,
      );
      await tester.tap(find.byKey(ClesAssistant.suivant));
      await tester.pumpAndSettle();

      expect(find.text('Étape 3 sur 3'), findsOneWidget);
      expect(find.byKey(ClesAssistant.personnage), findsOneWidget);
      expect(find.byKey(ClesAssistant.creer), findsOneWidget);
      expect(find.text('Créer mon univers'), findsOneWidget);

      // Retour : le nom saisi est conservé.
      await tester.tap(find.byKey(ClesAssistant.retour));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ClesAssistant.retour));
      await tester.pumpAndSettle();
      expect(find.text('Kaabu'), findsOneWidget);
    });

    testWidgets('« Plus d’options » : modèles et dossier final', (
      WidgetTester tester,
    ) async {
      await ouvrirAssistant(tester);
      // Mode Simple : options repliées.
      expect(find.text('Mon univers'), findsNothing);
      await tester.tap(find.text("Plus d'options"));
      await tester.pumpAndSettle();
      expect(find.text('Vide'), findsOneWidget);
      expect(find.text('Mon univers'), findsOneWidget);
      expect(find.text('Univers existant'), findsOneWidget);

      await tester.enterText(find.byKey(ClesAssistant.nom), 'Kaabu: Empire');
      await tester.pump();
      expect(
        find.text("L'univers sera créé dans : /coffres-test/Kaabu- Empire"),
        findsOneWidget,
      );
      expect(find.text('Emplacement'), findsOneWidget);
    });

    testWidgets("sur Android, l'emplacement n'est pas proposé", (
      WidgetTester tester,
    ) async {
      await ouvrirAssistant(tester, android: true);
      await tester.tap(find.text("Plus d'options"));
      await tester.pumpAndSettle();
      expect(find.text('Emplacement'), findsNothing);
    });
  });
}
