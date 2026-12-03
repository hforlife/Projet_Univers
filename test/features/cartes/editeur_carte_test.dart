import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/features/aide/application/aide_providers.dart';
import 'package:projet_univers/features/aide/domain/sujet_aide.dart';
import 'package:projet_univers/features/cartes/application/cartes_providers.dart';
import 'package:projet_univers/features/cartes/data/carte_repository.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/cartes/editeur/application/controleur_editeur.dart';
import 'package:projet_univers/features/cartes/editeur/application/editeur_providers.dart';
import 'package:projet_univers/features/cartes/editeur/data/packs_tampons.dart';
import 'package:projet_univers/features/cartes/editeur/data/stockage_dessin.dart';
import 'package:projet_univers/features/cartes/editeur/domain/dessin_carte.dart';
import 'package:projet_univers/features/cartes/editeur/presentation/editeur_carte_screen.dart';
import 'package:projet_univers/features/cartes/editeur/presentation/panneaux_editeur.dart';
import 'package:projet_univers/features/cartes/presentation/dialogues_carte.dart';
import 'package:projet_univers/features/parametres/domain/mode_interface.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'rendu_dessin_test.dart' show packDepart;

void main() {
  late Directory racine;
  late CarteRepository depot;
  late Carte carte;

  setUp(() async {
    racine = Directory.systemTemp.createTempSync('editeur_ecran_');
    depot = CarteRepository(racine.path);
    carte = (await StockageDessin.creer(
      depot,
      titre: 'Kora',
      dessin: const DessinCarte(largeur: 2048, hauteur: 1152),
      depart: DepartCarte.vide,
    )).valeurOuNull!;
  });
  tearDown(() => racine.deleteSync(recursive: true));

  Future<void> monter(WidgetTester tester, ModeInterface mode) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(<String, Object>{
      BullesVues.cle: <String>[SujetAide.editeurCarte.name],
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final PackTampons pack = packDepart();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          carteRepositoryProvider.overrideWithValue(depot),
          cartesProvider.overrideWith((Ref ref) async => <Carte>[carte]),
          packsTamponsProvider.overrideWith(
            (Ref ref) async => <PackTampons>[pack],
          ),
        ],
        child: MaterialApp(
          locale: const Locale('fr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<Object?>>[
            ...GlobalMaterialLocalizations.delegates,
            ...AppLocalizations.localizationsDelegates,
          ],
          home: PorteeModeInterface(
            mode: mode,
            child: EditeurCarteScreen(chemin: carte.chemin),
          ),
        ),
      ),
    );
    // Chargement : lecture disque, masques, shader.
    for (
      int i = 0;
      i < 100 && find.byKey(ClesEditeur.canevas).evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(find.byKey(ClesEditeur.canevas), findsOneWidget);
  }

  Future<void> fermer(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  }

  testWidgets('Mode Simple : 4 outils, 4 terrains, peindre puis annuler', (
    WidgetTester tester,
  ) async {
    await monter(tester, ModeInterface.simple);
    for (final OutilEditeur o in OutilEditeur.values) {
      expect(
        find.byKey(ClesEditeur.outil(o)),
        OutilEditeur.simples.contains(o) ? findsOneWidget : findsNothing,
      );
    }
    for (final TerrainCarte t in TerrainCarte.values) {
      expect(
        find.byKey(ClesPanneauEditeur.terrain(t)),
        TerrainCarte.simples.contains(t) ? findsOneWidget : findsNothing,
      );
    }
    expect(find.byKey(ClesPanneauEditeur.ongletCalques), findsNothing);

    IconButton annuler() =>
        tester.widget<IconButton>(find.byKey(ClesEditeur.annuler));
    expect(annuler().onPressed, isNull);

    await tester.tap(
      find.byKey(ClesPanneauEditeur.terrain(TerrainCarte.herbe)),
    );
    await tester.pump();
    final Offset centre = tester.getCenter(find.byKey(ClesEditeur.canevas));
    final TestGesture g = await tester.startGesture(centre);
    await g.moveBy(const Offset(60, 0));
    await g.moveBy(const Offset(60, 20));
    await g.up();
    await tester.pump();
    expect(annuler().onPressed, isNotNull);

    await tester.tap(find.byKey(ClesEditeur.annuler));
    await tester.pump();
    expect(annuler().onPressed, isNull);
    await fermer(tester);
  });

  testWidgets('tampon puis texte posés sur le canevas', (
    WidgetTester tester,
  ) async {
    await monter(tester, ModeInterface.simple);
    final Offset centre = tester.getCenter(find.byKey(ClesEditeur.canevas));

    await tester.tap(find.byKey(ClesEditeur.outil(OutilEditeur.tampon)));
    await tester.pump();
    await tester.tapAt(centre);
    await tester.pump();

    await tester.tap(find.byKey(ClesEditeur.outil(OutilEditeur.texte)));
    await tester.pump();
    await tester.tapAt(centre + const Offset(0, -120));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(ClesDialoguesCarte.libelle), 'Niani');
    await tester.tap(find.byKey(ClesDialoguesCarte.valider));
    await tester.pumpAndSettle();

    // Fermer l'éditeur enregistre ; on relit le fichier.
    await tester.pumpWidget(const SizedBox());
    Carte? relue;
    for (int i = 0; i < 40; i++) {
      relue = (await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return await depot.lire(carte.chemin);
      }))!.valeurOuNull;
      if (relue?.dessin?.textes.isNotEmpty ?? false) break;
    }
    expect(relue!.dessin!.tampons, hasLength(1));
    expect(relue.dessin!.textes.single.texte, 'Niani');
  });

  testWidgets('Mode Avancé : onglets Calques et Effets', (
    WidgetTester tester,
  ) async {
    await monter(tester, ModeInterface.avance);
    expect(
      find.byKey(ClesEditeur.outil(OutilEditeur.dispersion)),
      findsOneWidget,
    );
    expect(
      find.byKey(ClesPanneauEditeur.terrain(TerrainCarte.neige)),
      findsOneWidget,
    );
    await tester.tap(find.byKey(ClesPanneauEditeur.ongletCalques));
    await tester.pumpAndSettle();
    expect(find.byKey(ClesPanneauEditeur.calque('terrain')), findsOneWidget);
    expect(find.byKey(ClesPanneauEditeur.ajouterCalque), findsOneWidget);
    await tester.tap(find.byKey(ClesPanneauEditeur.ongletEffets));
    await tester.pumpAndSettle();
    expect(find.byKey(ClesPanneauEditeur.grille), findsOneWidget);
    await fermer(tester);
  });
}
