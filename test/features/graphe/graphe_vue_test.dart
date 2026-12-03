import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/features/graphe/application/graphe_providers.dart';
import 'package:projet_univers/features/graphe/application/moteur_graphe.dart';
import 'package:projet_univers/features/graphe/domain/graphe_donnees.dart';
import 'package:projet_univers/features/graphe/presentation/graphe_vue.dart';
import 'package:projet_univers/features/parametres/domain/mode_interface.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Graphe fixe : Soundiata — Mali — Niani — Kirina, et une fiche isolée.
final GrapheDonnees grapheTest = GrapheDonnees.construire(
  noeuds: const <NoeudGraphe>[
    NoeudGraphe(
      id: 'S',
      titre: 'Soundiata',
      type: 'personnage',
      chemin: 'Personnages/Soundiata.md',
    ),
    NoeudGraphe(
      id: 'M',
      titre: 'Mali',
      type: 'faction',
      chemin: 'Factions/Mali.md',
    ),
    NoeudGraphe(
      id: 'N',
      titre: 'Niani',
      type: 'lieu',
      chemin: 'Lieux/Niani.md',
    ),
    NoeudGraphe(
      id: 'K',
      titre: 'Kirina',
      type: 'evenement',
      chemin: 'E/Kirina.md',
    ),
    NoeudGraphe(id: 'X', titre: 'Isolée', type: 'note', chemin: 'Notes/X.md'),
  ],
  liens: const <(String, String)>[('S', 'M'), ('M', 'N'), ('N', 'K')],
  relations: const <(String, String, String)>[('S', 'M', 'membre_de')],
);

void main() {
  late MoteurLocal moteur;

  Future<void> monter(
    WidgetTester tester, {
    Size taille = const Size(900, 800),
    ModeInterface mode = ModeInterface.avance,
  }) async {
    tester.view.physicalSize = taille;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    moteur = MoteurLocal();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          fabriqueMoteurProvider.overrideWithValue(() => moteur),
          grapheCoffreProvider.overrideWith((Ref ref) async => grapheTest),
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
            child: Scaffold(body: GrapheVue(surOuvrir: _ouvrir)),
          ),
        ),
      ),
    );
    // Chargement, démarrage du moteur, quelques lots de simulation.
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> demonter(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('graphe global : résumé, légende, simulation qui avance', (
    WidgetTester tester,
  ) async {
    await monter(tester);
    expect(find.text('5 nœuds · 4 arêtes'), findsOneWidget);
    expect(find.byKey(ClesGraphe.legende), findsOneWidget);
    expect(find.text('Personnage'), findsOneWidget);
    expect(find.text('Liens du texte'), findsOneWidget);
    expect(find.text('Membre de'), findsOneWidget);
    // La simulation a tourné.
    expect(moteur.simulation, isNotNull);
    expect(moteur.simulation!.alpha, lessThan(1));
    await demonter(tester);
  });

  testWidgets('recherche d’un nœud puis vue locale autour de lui', (
    WidgetTester tester,
  ) async {
    await monter(tester);
    await tester.enterText(find.byKey(ClesGraphe.recherche), 'Sound');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Soundiata').last);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(ClesGraphe.carte), findsOneWidget);

    await tester.tap(find.byTooltip('Vue locale ici'));
    for (int i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    // Profondeur 1 : Soundiata et Mali (lien + relation).
    expect(find.text('2 nœuds · 2 arêtes'), findsOneWidget);

    await tester.tap(find.text('Profondeur 1'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Profondeur 3').last);
    for (int i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('4 nœuds · 4 arêtes'), findsOneWidget);

    await tester.tap(find.text('Global'));
    for (int i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('5 nœuds · 4 arêtes'), findsOneWidget);
    await demonter(tester);
  });

  testWidgets('double-clic sur un nœud : ouverture de la fiche', (
    WidgetTester tester,
  ) async {
    _Rappel.journal.clear();
    await monter(tester);
    // Laisser la disposition se stabiliser.
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    // Choisir Soundiata par la recherche centre la vue sur lui.
    await tester.enterText(find.byKey(ClesGraphe.recherche), 'Sound');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Soundiata').last);
    await tester.pump(const Duration(milliseconds: 100));
    // La simulation peut encore bouger un peu : on la fige au repos.
    moteur.simulation!.alpha = 0;
    await tester.enterText(find.byKey(ClesGraphe.recherche), 'Sound');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Soundiata').last);
    await tester.pump(const Duration(milliseconds: 100));

    final Offset centre = tester.getCenter(find.byKey(ClesGraphe.canevas));
    await tester.tapAt(centre);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(centre);
    await tester.pump(const Duration(milliseconds: 400));
    expect(_Rappel.journal, <String>['Personnages/Soundiata.md']);
    await demonter(tester);
  });

  testWidgets('grand écran : filtres, dispositions, fiche et chemin', (
    WidgetTester tester,
  ) async {
    await monter(tester, taille: const Size(1500, 900));
    // Panneau de gauche : types et relations, cochés.
    expect(find.byKey(ClesGraphe.type('personnage')), findsOneWidget);
    expect(find.byKey(ClesGraphe.relation('membre_de')), findsOneWidget);
    expect(find.byKey(ClesGraphe.disposition), findsOneWidget);

    // Décocher les personnages les retire du graphe.
    final String avant = tester
        .widget<Text>(find.textContaining('nœuds'))
        .data!;
    await tester.tap(find.byKey(ClesGraphe.type('personnage')));
    for (int i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(
      tester.widget<Text>(find.textContaining('nœuds')).data,
      isNot(avant),
    );
    await tester.tap(find.byKey(ClesGraphe.type('personnage')));
    for (int i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    // Disposition calculée : radiale.
    await tester.tap(find.text('Radial'));
    await tester.pump();

    // Sélection par la recherche : le panneau de droite s'ouvre.
    await tester.enterText(find.byKey(ClesGraphe.recherche), 'Sound');
    await tester.pump();
    await tester.tap(find.text('Soundiata').last);
    await tester.pump();
    expect(find.byKey(ClesGraphe.carte), findsOneWidget);
    expect(find.text('Ouvrir la fiche'), findsOneWidget);

    // Chemin le plus court vers Kirina.
    await tester.enterText(find.byKey(ClesGraphe.chemin), 'Kir');
    await tester.pump();
    await tester.tap(find.text('Kirina').last);
    await tester.pump();
    expect(find.byKey(ClesGraphe.cheminTrouve), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Mode Simple : ni dispositions, ni halos, ni réglages', (
    WidgetTester tester,
  ) async {
    await monter(
      tester,
      taille: const Size(1500, 900),
      mode: ModeInterface.simple,
    );
    expect(find.byKey(ClesGraphe.type('personnage')), findsOneWidget);
    expect(find.byKey(ClesGraphe.disposition), findsNothing);
    expect(find.byKey(ClesGraphe.halos), findsNothing);
    expect(find.byKey(ClesGraphe.taille), findsNothing);
    expect(find.byKey(ClesGraphe.orphelines), findsOneWidget);
    expect(find.byTooltip('Réglages du graphe'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

void Function(BuildContext, NoeudGraphe) get _ouvrir => _Rappel.ouvrir;

/// Enregistre les fiches ouvertes (le test les consulte).
abstract final class _Rappel {
  static final List<String> journal = <String>[];
  static void ouvrir(BuildContext _, NoeudGraphe n) => journal.add(n.chemin);
}
