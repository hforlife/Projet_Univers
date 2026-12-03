import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/routing/routeur_provider.dart';
import 'package:projet_univers/features/aide/domain/sujet_aide.dart';
import 'package:projet_univers/features/aide/presentation/aide.dart';
import 'package:projet_univers/features/calendriers/presentation/chronologie_vue.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/coffres/domain/coffre.dart';
import 'package:projet_univers/features/coffres/domain/config_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/data/serialiseur_fiche.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/espace/application/onglets_controleur.dart';
import 'package:projet_univers/features/espace/domain/section_espace.dart';
import 'package:projet_univers/features/espace/presentation/coque_espace.dart';
import 'package:projet_univers/features/espace/presentation/espace_screen.dart';
import 'package:projet_univers/features/espace/presentation/explorateur_vue.dart';
import 'package:projet_univers/features/espace/presentation/vue_fiches.dart';
import 'package:projet_univers/features/recherche/application/recherche_providers.dart';
import 'package:projet_univers/features/recherche/presentation/recherche_vue.dart';
import 'package:projet_univers/features/tags/presentation/arbre_tags_vue.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/pump_app.dart';

const List<ResumeFiche> fiches = <ResumeFiche>[
  ResumeFiche(
    id: 'A',
    type: 'personnage',
    titre: 'Soundiata',
    chemin: 'Personnages/Soundiata.md',
    tags: <String>['arc/guerre'],
  ),
  ResumeFiche(id: 'B', type: 'lieu', titre: 'Niani', chemin: 'Lieux/Niani.md'),
];

/// Service qui enregistre les déplacements demandés, sans fichier.
class ServiceFactice extends EntiteService {
  new(IndexCoffre index)
    : super(
        depot: const EntiteRepository('/coffre'),
        indexeur: IndexeurFiches(index, RegistreTypes.natif()),
      );

  final List<(String, String)> deplacements = <(String, String)>[];

  /// Une vraie fiche lue (avec sa version d'origine) : l'écran ne la
  /// croit pas modifiée et n'essaie pas de l'enregistrer en se fermant.
  @override
  Future<Result<Entite>> lire(String chemin) async => SerialiseurFiche.lire(
    '---\nid: A\ntype: personnage\ntitre: Soundiata\n---\nTexte.\n',
    chemin: chemin,
  );

  @override
  Future<Result<Entite>> deplacer(Entite entite, String dossier) async {
    deplacements.add((entite.chemin!, dossier));
    final String nom = entite.chemin!.split('/').last;
    return Succes<Entite>(entite.avecChemin('$dossier/$nom'));
  }
}

/// Coffre « ouvert » sans fichier sur le disque.
class ControleurFactice extends CoffreOuvertControleur {
  new(this.ouvert);
  final CoffreOuvert ouvert;

  @override
  CoffreOuvert? build() => ouvert;
}

void main() {
  late IndexCoffre index;
  late ServiceFactice service;

  setUp(() {
    index = IndexCoffre.memoire();
    service = ServiceFactice(index);
  });
  tearDown(() => index.close());

  List<Object> surcharges({List<ResumeFiche> liste = fiches}) => <Object>[
    entiteServiceProvider.overrideWithValue(service),
    fichesIndexeesProvider.overrideWith(
      (Ref ref) => Stream<List<ResumeFiche>>.value(liste),
    ),
    dossiersCoffreProvider.overrideWithValue(<String>[
      'Lieux',
      'Notes',
      'Personnages',
    ]),
    synchronisationFichesProvider.overrideWith((Ref ref) async => null),
  ];

  group('Explorateur', () {
    Future<void> monter(
      WidgetTester tester, {
      List<ResumeFiche> liste = fiches,
    }) async {
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            ...surcharges(liste: liste).cast(),
          ],
          child: const MaterialApp(
            locale: Locale('fr'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: <LocalizationsDelegate<Object?>>[
              ...GlobalMaterialLocalizations.delegates,
              ...AppLocalizations.localizationsDelegates,
            ],
            home: Scaffold(body: ExplorateurVue()),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('univers sans fiche : état vide et bouton de création', (
      WidgetTester tester,
    ) async {
      await monter(tester, liste: const <ResumeFiche>[]);
      expect(find.byKey(ClesExplorateur.vide), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Nouvelle fiche'),
        findsOneWidget,
      );
    });

    testWidgets('vue par type puis par dossier, filtre', (
      WidgetTester tester,
    ) async {
      await monter(tester);
      // Par défaut : les cartes, et la barre de répartition par type.
      expect(find.byKey(ClesVueFiches.grille), findsOneWidget);
      expect(find.byKey(ClesVueFiches.segment('personnage')), findsOneWidget);
      expect(find.byKey(ClesVueFiches.carte('Lieux/Niani.md')), findsOneWidget);

      // Un clic sur un type filtre ; un second retire le filtre.
      await tester.tap(find.byKey(ClesVueFiches.segment('lieu')));
      await tester.pumpAndSettle();
      expect(find.byKey(ClesVueFiches.carte('Lieux/Niani.md')), findsOneWidget);
      expect(
        find.byKey(ClesVueFiches.carte('Personnages/Soundiata.md')),
        findsNothing,
      );
      await tester.tap(find.byKey(ClesVueFiches.segment('lieu')));
      await tester.pumpAndSettle();

      // Tableau, puis accordéons par type.
      await tester.tap(find.text('Tableau'));
      await tester.pumpAndSettle();
      expect(find.byType(DataTable), findsOneWidget);
      await tester.tap(find.text('Par type').first);
      await tester.pumpAndSettle();
      expect(find.text('Personnage (1)'), findsOneWidget);
      expect(find.text('Lieu (1)'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('explorateur.filtre')),
        'nia',
      );
      await tester.pumpAndSettle();
      expect(find.text('Soundiata'), findsNothing);
      expect(find.text('Niani'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('explorateur.filtre')), '');
      await tester.tap(find.text('Par dossier'));
      await tester.pumpAndSettle();
      expect(find.text("Dossier de l'univers (2)"), findsOneWidget);
      expect(find.text('Notes (0)'), findsOneWidget);
    });

    testWidgets('tableau : cocher des lignes, colonnes du type filtré', (
      WidgetTester tester,
    ) async {
      await monter(tester);
      await tester.tap(find.text('Tableau'));
      await tester.pumpAndSettle();
      expect(find.byKey(ClesExplorateur.barreSelection), findsNothing);

      // Cocher une ligne : la barre de modification groupée apparaît.
      await tester.tap(
        find
            .descendant(
              of: find.byType(DataTable),
              matching: find.byType(Checkbox),
            )
            .at(1),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(ClesExplorateur.barreSelection), findsOneWidget);
      expect(find.text('1 fiche sélectionnée'), findsOneWidget);
      // « Tout sélectionner » (case de l'en-tête).
      await tester.tap(
        find
            .descendant(
              of: find.byType(DataTable),
              matching: find.byType(Checkbox),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('2 fiches sélectionnées'), findsOneWidget);

      // Un seul type : ses champs deviennent des colonnes ; la fiche
      // cachée n'est plus cochée.
      await tester.tap(find.byKey(ClesVueFiches.segment('personnage')));
      await tester.pumpAndSettle();
      expect(find.text('1 fiche sélectionnée'), findsOneWidget);
      expect(
        find.descendant(of: find.byType(DataTable), matching: find.text('Âge')),
        findsOneWidget,
      );
      await tester.tap(find.text('Tout désélectionner'));
      await tester.pumpAndSettle();
      expect(find.byKey(ClesExplorateur.barreSelection), findsNothing);
    });

    testWidgets('glisser une fiche sur un dossier la déplace', (
      WidgetTester tester,
    ) async {
      await monter(tester);
      await tester.tap(find.text('Par dossier'));
      await tester.pumpAndSettle();
      // Ouvre le dossier Personnages pour voir la fiche.
      await tester.tap(find.text('Personnages (1)'));
      await tester.pumpAndSettle();

      final Offset depart = tester.getCenter(find.text('Soundiata'));
      final Offset arrivee = tester.getCenter(find.text('Notes (0)'));
      final TestGesture geste = await tester.startGesture(depart);
      await tester.pump(const Duration(milliseconds: 600)); // appui long
      await geste.moveTo(arrivee, timeStamp: const Duration(milliseconds: 50));
      await tester.pump();
      await geste.moveTo(arrivee + const Offset(1, 1));
      await tester.pump();
      await geste.up();
      await tester.pumpAndSettle();

      expect(service.deplacements, <(String, String)>[
        ('Personnages/Soundiata.md', 'Notes'),
      ]);
    });
  });

  group('Espace de travail', () {
    Future<ProviderContainer> monterEspace(
      WidgetTester tester,
      Size taille,
    ) async {
      tester.view.physicalSize = taille;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final CoffreOuvert ouvert = CoffreOuvert(
        coffre: const Coffre(
          racine: '/coffre',
          config: ConfigCoffre(nom: 'Mandé'),
        ),
        index: index,
      );
      final ProviderContainer c = await monterApp(
        tester,
        overrides: [
          coffreOuvertControleurProvider.overrideWith(
            () => ControleurFactice(ouvert),
          ),
          ...surcharges().cast(),
        ],
      );
      c.read(routeurProvider).go(RouteApp.espace.chemin);
      await tester.pumpAndSettle();
      return c;
    }

    testWidgets('grand écran : rail des sections, palette Ctrl+K', (
      WidgetTester tester,
    ) async {
      await monterEspace(tester, const Size(1400, 900));
      expect(find.byType(BarreHaute), findsOneWidget);
      expect(find.byType(RailEspace), findsOneWidget);
      expect(find.byType(PanneauExplorateur), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(ExplorateurVue), findsOneWidget);

      // Le rail : Fiches, Graphe, Toiles, Chronologie, Manuscrit.
      await tester.tap(
        find.byKey(ClesCoque.section(SectionEspace.chronologie)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ChronologieVue), findsOneWidget);
      expect(find.byType(PanneauExplorateur), findsNothing);

      // Recherche plein texte et tags : dans le menu « ⋮ ».
      await tester.tap(find.byTooltip('Plus d’actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Recherche').last);
      await tester.pumpAndSettle();
      expect(find.byType(RechercheVue), findsOneWidget);

      // Ctrl+K : palette ; « tags » + Entrée lance l'action.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('palette.champ')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('palette.champ')), 'tags');
      await tester.pumpAndSettle();
      // « Tags » est la seule action ; la flèche descend jusqu'à elle.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(ArbreTagsVue), findsOneWidget);
      expect(find.text('arc'), findsOneWidget);

      // Bulle de premier usage des tags, puis F1 : l'aide de la section.
      expect(find.byKey(ClesAide.bulle(SujetAide.tags)), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.f1);
      await tester.pumpAndSettle();
      expect(find.byKey(ClesAide.centre), findsOneWidget);
      expect(
        tester
            .widget<ExpansionTile>(find.byKey(ClesAide.sujet(SujetAide.tags)))
            .initiallyExpanded,
        isTrue,
      );
      await tester.tap(find.byTooltip('Fermer l’aide'));
      await tester.pumpAndSettle();
      // Les flux Drift fermés (chronologie) laissent un minuteur nul.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
    });

    testWidgets('grand écran : une fiche s’ouvre dans un onglet', (
      WidgetTester tester,
    ) async {
      final ProviderContainer c = await monterEspace(
        tester,
        const Size(1400, 900),
      );
      c.read(ongletsProvider.notifier).ouvrir('Personnages/Soundiata.md');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(ClesEspace.barreOnglets), findsOneWidget);
      expect(
        find.byKey(ClesEspace.onglet('Personnages/Soundiata.md')),
        findsOneWidget,
      );

      // Retour à la section par l'onglet de section.
      await tester.tap(find.byKey(const Key('espace.onglet.section')));
      await tester.pump();
      expect(c.read(ongletsProvider).actif, isNull);

      await tester.tap(
        find.byKey(ClesEspace.fermerOnglet('Personnages/Soundiata.md')),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(c.read(ongletsProvider).chemins, isEmpty);
      expect(find.byKey(ClesEspace.barreOnglets), findsNothing);

      // Démontage sans minuteur restant (voir fiche_ecran_test.dart).
      await tester.pump(const Duration(milliseconds: 200));
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('mobile : barre de navigation en bas', (
      WidgetTester tester,
    ) async {
      await monterEspace(tester, const Size(400, 800));
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(RailEspace), findsNothing);
      await tester.tap(find.text('Chronologie'));
      await tester.pumpAndSettle();
      expect(find.byType(ChronologieVue), findsOneWidget);
      await tester.tap(find.byTooltip('Plus d’actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tags').last);
      await tester.pumpAndSettle();
      expect(find.byType(ArbreTagsVue), findsOneWidget);
      // Retour aux fiches par la flèche.
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(ExplorateurVue), findsOneWidget);
    });
  });
}
