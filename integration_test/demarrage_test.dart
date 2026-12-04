// Test de démarrage de l'appli RÉELLE (vrais fichiers, vraie base SQLite,
// vrai moteur de rendu) : à lancer sur chaque plateforme.
//
//   flutter test integration_test/demarrage_test.dart -d linux
//   flutter test integration_test/demarrage_test.dart -d windows
//   flutter test integration_test/demarrage_test.dart -d macos
//   flutter test integration_test/demarrage_test.dart -d <émulateur>
//
// Parcours : accueil → création d'un coffre → fiches → nouvelle fiche
// (ouverte) → graphe → toiles → chronologie → manuscrit → paramètres.
// Le test échoue à la moindre exception (Flutter ou Dart).
import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart' show Scrollable;
import 'package:path/path.dart' as p;
import 'package:projet_univers/app/projet_univers_app.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/routing/routeur_provider.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/domain/modele_depart.dart';
import 'package:projet_univers/features/coffres/presentation/actions_coffres.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/espace/application/onglets_controleur.dart';
import 'package:projet_univers/features/espace/domain/section_espace.dart';
import 'package:projet_univers/features/espace/presentation/coque_espace.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('démarrage et parcours des écrans principaux', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final Directory dossier = Directory.systemTemp.createTempSync('univers_');
    addTearDown(() {
      try {
        dossier.deleteSync(recursive: true);
      } on FileSystemException {
        // Fichiers encore ouverts (Windows) : le système nettoiera.
      }
    });

    final ProviderContainer c = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const ProjetUniversApp()),
    );
    await tester.pumpAndSettle();

    // ignore: avoid_print — repères d'étape dans le journal du test.
    void etape(String e) => print('ÉTAPE $e');
    etape('accueil');
    // Accueil.
    expect(find.text('Créer mon univers'), findsOneWidget);

    etape('création du coffre');
    // Création d'un coffre (comme l'assistant), puis l'espace.
    final Result<CoffreOuvert> r = await c
        .read(coffreOuvertControleurProvider.notifier)
        .creer((
          dossierParent: dossier.path,
          nom: 'Univers de test',
          description: 'Créé par le test de démarrage.',
          modele: ModeleDepart.monUnivers,
          imageCouverture: null,
          genre: null,
        ));
    expect(r.failureOuNull, isNull, reason: '${r.failureOuNull}');
    await c.read(synchronisationFichesProvider.future);
    c.read(routeurProvider).go(RouteApp.espace.chemin);
    await attendre(tester);
    expect(find.text('Univers de test'), findsWidgets);

    etape('fiche');
    // Une fiche créée sur le disque, puis ouverte.
    final EntiteService service = c.read(entiteServiceProvider)!;
    final Entite fiche = (await service.creer(
      type: c.read(registreTypesProvider).type('personnage')!,
      titre: 'Awa Kanté',
    )).valeurOuNull!;
    expect(
      File(p.join(dossier.path, 'Univers de test', fiche.chemin)).existsSync(),
      isTrue,
    );
    await attendre(tester);
    if (tester.view.physicalSize.width / tester.view.devicePixelRatio >= 840) {
      c.read(ongletsProvider.notifier).ouvrir(fiche.chemin!);
    } else {
      unawaited(
        c
            .read(routeurProvider)
            .push(
              Uri(
                path: RouteApp.fiche.chemin,
                queryParameters: <String, String>{
                  RouteApp.parametreChemin: fiche.chemin!,
                },
              ).toString(),
            ),
      );
    }
    await attendre(tester);
    expect(find.text('Awa Kanté'), findsWidgets);
    if (c.read(routeurProvider).state.uri.path != RouteApp.espace.chemin) {
      c.read(routeurProvider).go(RouteApp.espace.chemin);
      await attendre(tester);
    } else {
      c.read(ongletsProvider.notifier).afficherSection();
      await attendre(tester);
    }

    // Chaque section du rail (ou de la barre du bas).
    for (final SectionEspace s in RailEspace.principales) {
      etape('section ${s.name}');
      await tester.tap(find.byKey(ClesCoque.section(s)).first);
      await attendre(tester);
      expect(tester.takeException(), isNull, reason: s.name);
    }

    etape('paramètres');
    // Paramètres.
    unawaited(c.read(routeurProvider).push(RouteApp.parametres.chemin));
    await attendre(tester);
    // Sur un téléphone, la section est plus bas : on fait défiler.
    await tester.scrollUntilVisible(
      find.text('Calendriers'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Calendriers'), findsOneWidget);

    // Fermeture DEPUIS les Paramètres : l'espace, masqué, a mis ses flux
    // en pause (voir FluxSansPause) ; la fermeture doit aboutir.
    etape('fermeture du coffre');
    await c
        .read(coffreOuvertControleurProvider.notifier)
        .fermer()
        .timeout(const Duration(seconds: 30));
    await attendre(tester);

    // Coffre d'exemple livré dans l'appli (ressource du paquet).
    etape("coffre d'exemple");
    final ByteData octets = await rootBundle.load(
      ActionsCoffres.archiveExemple,
    );
    final File zip = File(p.join(dossier.path, 'exemple.zip'))
      ..writeAsBytesSync(octets.buffer.asUint8List());
    final Result<CoffreOuvert> exemple = await c
        .read(coffreOuvertControleurProvider.notifier)
        .importerZip(zip: zip.path, dossierParent: dossier.path);
    expect(exemple.failureOuNull, isNull, reason: '${exemple.failureOuNull}');
    await c.read(synchronisationFichesProvider.future);
    c.read(routeurProvider).go(RouteApp.espace.chemin);
    await attendre(tester);
    expect(find.text('Les Terres de Kalaba'), findsWidgets);
    await c
        .read(coffreOuvertControleurProvider.notifier)
        .fermer()
        .timeout(const Duration(seconds: 30));
    await attendre(tester);
    etape('fin');
  });
}

/// Laisse travailler l'appli (fichiers, base, isolats) sans exiger le
/// repos complet : le graphe s'anime en continu.
Future<void> attendre(WidgetTester tester) async {
  for (int i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
