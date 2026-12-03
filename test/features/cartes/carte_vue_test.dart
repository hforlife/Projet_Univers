import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/features/calendriers/application/epoque_courante.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/cartes/application/cartes_providers.dart';
import 'package:projet_univers/features/cartes/data/carte_repository.dart';
import 'package:projet_univers/features/cartes/domain/camera_carte.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/cartes/presentation/cartes_vue.dart';
import 'package:projet_univers/features/cartes/presentation/dialogues_carte.dart';
import 'package:projet_univers/features/cartes/presentation/mini_carte.dart';
import 'package:projet_univers/features/cartes/presentation/peintre_carte.dart';
import 'package:projet_univers/features/cartes/presentation/visionneuse_carte.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';

const InfosTuiles _tuiles = InfosTuiles(
  dossier: 'tuiles',
  largeur: 2000,
  hauteur: 1000,
);

Carte _monde({String? sousCarte}) => Carte(
  titre: 'Monde',
  chemin: 'Cartes/Monde.carte',
  tuiles: _tuiles,
  reperes: <Repere>[
    Repere(
      id: 'r1',
      position: const Offset(1000, 500),
      ficheId: 'niani',
      libelle: 'Niani',
      icone: IconeRepere.ville,
      sousCarte: sousCarte,
    ),
  ],
  zones: const <Trace>[
    Trace(
      id: 'z1',
      points: <Offset>[Offset(100, 100), Offset(400, 100), Offset(400, 400)],
      libelle: 'Désert',
    ),
  ],
  trajets: const <Trace>[
    Trace(
      id: 't1',
      points: <Offset>[Offset(1500, 100), Offset(1900, 100)],
      duree: '3 jours',
    ),
  ],
);

const Carte _alabasta = Carte(
  titre: 'Alabasta',
  chemin: 'Cartes/Alabasta.carte',
  parent: 'Cartes/Monde.carte',
  tuiles: _tuiles,
);

const ResumeFiche _niani = ResumeFiche(
  id: 'niani',
  type: 'lieu',
  titre: 'Niani',
  chemin: 'Lieux/Niani.md',
);

Widget _app(Widget enfant, {required String racine, List<Carte>? cartes}) =>
    ProviderScope(
      overrides: [
        carteRepositoryProvider.overrideWithValue(CarteRepository(racine)),
        cartesProvider.overrideWith(
          (Ref ref) async => cartes ?? <Carte>[_monde(), _alabasta],
        ),
        fichesIndexeesProvider.overrideWith(
          (Ref ref) => Stream<List<ResumeFiche>>.value(<ResumeFiche>[_niani]),
        ),
        entiteServiceProvider.overrideWithValue(null),
      ],
      child: MaterialApp(
        locale: const Locale('fr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<Object?>>[
          ...GlobalMaterialLocalizations.delegates,
          ...AppLocalizations.localizationsDelegates,
        ],
        home: Scaffold(body: enfant),
      ),
    );

void main() {
  late Directory racine;
  setUp(() => racine = Directory.systemTemp.createTempSync('cartes_vue_'));
  tearDown(() => racine.deleteSync(recursive: true));

  group('élément sous le pointeur', () {
    const CameraCarte camera = CameraCarte(echelle: 0.5);
    final Carte c = _monde();

    test('repère, trajet, zone, puis rien', () {
      expect(elementSous(c, camera, const Offset(502, 249)), 'r1');
      expect(elementSous(c, camera, const Offset(850, 52)), 't1');
      expect(elementSous(c, camera, const Offset(180, 100)), 'z1');
      expect(elementSous(c, camera, const Offset(700, 400)), isNull);
    });
  });

  group('fond selon l’époque', () {
    const CatalogueCalendriers cat = CatalogueCalendriers.defaut;
    final Carte c = _monde().copier(
      versions: const <VersionCarte>[
        VersionCarte(id: 'a', epoque: 1200, tuiles: _tuiles, libelle: '1200'),
        VersionCarte(id: 'b', epoque: 1300, tuiles: _tuiles, libelle: '1300'),
      ],
    );

    test('la version la plus récente commencée avant la fin', () {
      final int d1200 = debutEpoque(1200, cat)!;
      final int d1300 = debutEpoque(1300, cat)!;
      expect(versionPour(c, null, cat), isNull);
      expect(versionPour(c, d1200 - 1, cat), isNull);
      expect(versionPour(c, d1200 + 10, cat)?.id, 'a');
      expect(versionPour(c, d1300 + 10, cat)?.id, 'b');
    });
  });

  testWidgets('clic sur un repère : aperçu, puis ouverture de la fiche', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? ouverte;
    String? sousCarte;
    await tester.pumpWidget(
      _app(
        VisionneuseCarte(
          carte: _monde(sousCarte: 'Cartes/Alabasta.carte'),
          surFiche: (String c) => ouverte = c,
          surSousCarte: (String c) => sousCarte = c,
        ),
        racine: racine.path,
      ),
    );
    await tester.pump();
    // Carte cadrée : le repère (centre de l'image) est au centre de la vue.
    final Offset centre = tester.getCenter(find.byKey(ClesCarte.vue));
    await tester.tapAt(centre);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(ClesCarte.carteApercu), findsOneWidget);
    expect(find.text('Niani'), findsOneWidget);
    await tester.tap(find.byKey(ClesCarte.ouvrirFiche));
    expect(ouverte, 'Lieux/Niani.md');
    await tester.tap(find.byKey(ClesCarte.ouvrirSousCarte));
    expect(sousCarte, 'Cartes/Alabasta.carte');

    // Double-clic : la fiche s'ouvre directement.
    ouverte = null;
    await tester.tapAt(centre);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(centre);
    await tester.pump(const Duration(milliseconds: 400));
    expect(ouverte, 'Lieux/Niani.md');
  });

  testWidgets('tracer une zone, puis l’annuler', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(VisionneuseCarte(carte: _monde()), racine: racine.path),
    );
    await tester.pump();
    await tester.tap(find.byKey(ClesCarte.outil(OutilCarte.zone)));
    await tester.pump();
    final Offset c = tester.getCenter(find.byKey(ClesCarte.vue));
    for (final Offset o in <Offset>[
      const Offset(-200, 150),
      const Offset(-100, 150),
      const Offset(-150, 250),
    ]) {
      await tester.tapAt(c + o);
      await tester.pump(const Duration(milliseconds: 400));
    }
    await tester.tap(find.byKey(ClesCarte.terminer));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(ClesDialoguesCarte.libelle), 'Oasis');
    await tester.tap(find.byKey(ClesDialoguesCarte.valider));
    await tester.pumpAndSettle();
    // La nouvelle zone est choisie : son aperçu s'affiche.
    expect(find.byKey(ClesCarte.carteApercu), findsOneWidget);
    expect(find.text('Oasis'), findsOneWidget);

    await tester.tap(find.byKey(ClesCarte.annuler));
    await tester.pump();
    expect(find.text('Oasis'), findsNothing);
    // Laisse passer l'enregistrement différé.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
  });

  testWidgets('section Cartes : liste, fil d’Ariane, retour', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const CartesVue(), racine: racine.path));
    await tester.pumpAndSettle();
    expect(find.byKey(ClesCartes.carte('Cartes/Monde.carte')), findsOneWidget);
    expect(
      find.byKey(ClesCartes.carte('Cartes/Alabasta.carte')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(ClesCartes.carte('Cartes/Alabasta.carte')));
    await tester.pumpAndSettle();
    // Monde › Alabasta
    expect(find.byKey(ClesCartes.ariane('Cartes/Monde.carte')), findsOneWidget);
    expect(
      find.byKey(ClesCartes.ariane('Cartes/Alabasta.carte')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(ClesCartes.ariane('Cartes/Monde.carte')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(ClesCartes.ariane('Cartes/Alabasta.carte')),
      findsNothing,
    );
    await tester.tap(find.byKey(ClesCartes.toutes));
    await tester.pumpAndSettle();
    expect(find.byKey(ClesCartes.importer), findsOneWidget);
  });

  testWidgets('section Cartes vide : invitation à importer', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(const CartesVue(), racine: racine.path, cartes: const <Carte>[]),
    );
    await tester.pumpAndSettle();
    expect(find.text('Aucune carte pour l’instant'), findsOneWidget);
    expect(find.byKey(ClesCartes.importer), findsOneWidget);
  });

  testWidgets('mini-carte : seulement pour un lieu placé sur une carte', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const Column(
          children: <Widget>[
            MiniCarte(ficheId: 'niani'),
            MiniCarte(ficheId: 'ailleurs'),
          ],
        ),
        racine: racine.path,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(ClesMiniCarte.bloc), findsOneWidget);
    expect(
      find.byKey(ClesMiniCarte.carte('Cartes/Monde.carte')),
      findsOneWidget,
    );
  });

  test('époque commune : choisir puis effacer', () {
    final ProviderContainer c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(epoqueCouranteProvider.notifier).choisir((10, 20));
    expect(c.read(epoqueCouranteProvider), (10, 20));
    c.read(epoqueCouranteProvider.notifier).choisir(null);
    expect(c.read(epoqueCouranteProvider), isNull);
  });
}
