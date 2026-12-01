import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/calendriers/domain/date_univers.dart';
import 'package:projet_univers/features/chronologie/domain/couloirs.dart';
import 'package:projet_univers/features/chronologie/presentation/frise_vue.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/coffres/domain/coffre.dart';
import 'package:projet_univers/features/coffres/domain/config_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/plateforme_factice.dart';

const Calendrier kalaba = Calendrier(
  code: 'kalaba',
  nom: 'Kalaba',
  mois: <MoisCalendrier>[
    MoisCalendrier('Lunemort', 180),
    MoisCalendrier('Soleilhaut', 180),
  ],
  eres: <Ere>[Ere(code: 'ae', nom: 'Après l’Éclipse', abreviation: 'AE')],
);

class ControleurFactice extends CoffreOuvertControleur {
  new(this.ouvert);
  final CoffreOuvert ouvert;

  @override
  CoffreOuvert? build() => ouvert;
}

void main() {
  late Directory dossier;
  late IndexCoffre index;
  late EntiteService service;
  final RegistreTypes registre = RegistreTypes.natif();

  setUp(() {
    dossier = Directory.systemTemp.createTempSync('frise_');
    index = IndexCoffre.memoire();
    service = EntiteService(
      depot: EntiteRepository(dossier.path),
      indexeur: IndexeurFiches(
        index,
        registre,
        calendriers: CatalogueCalendriers.depuisConfig(<Object?>[
          kalaba.versJson(),
        ]),
      ),
    );
  });
  tearDown(() async {
    await index.close();
    dossier.deleteSync(recursive: true);
  });

  Future<void> laisserTravailler(WidgetTester tester, {int fois = 6}) async {
    for (int i = 0; i < fois; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Les flux Drift fermés laissent un minuteur nul : on le laisse passer.
  Future<void> demonter(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  final PlateformeFactice plateforme = PlateformeFactice(
    dossierParDefaut: Directory.systemTemp.path,
  );

  Future<void> monter(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final CoffreOuvert ouvert = CoffreOuvert(
      coffre: Coffre(
        racine: dossier.path,
        config: ConfigCoffre(
          nom: 'Kalaba',
          calendriers: <Object?>[kalaba.versJson()],
        ),
      ),
      index: index,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          plateformeCoffresProvider.overrideWithValue(plateforme),
          coffreOuvertControleurProvider.overrideWith(
            () => ControleurFactice(ouvert),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('fr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: <LocalizationsDelegate<Object?>>[
            ...GlobalMaterialLocalizations.delegates,
            ...AppLocalizations.localizationsDelegates,
          ],
          home: Scaffold(body: FriseVue()),
        ),
      ),
    );
    await laisserTravailler(tester);
  }

  Future<Entite> evenement(String titre, DateUnivers debut) async =>
      (await service.creer(
        type: registre.type('evenement')!,
        titre: titre,
        champs: <String, Object?>{'date_debut': debut.versYaml()},
      )).valeurOuNull!;

  testWidgets('glisser un événement change sa date dans le fichier .md', (
    WidgetTester tester,
  ) async {
    late Entite bataille;
    await tester.runAsync(() async {
      bataille = await evenement(
        'Bataille de Kirina',
        const DateUnivers(annee: 1235),
      );
      await evenement(
        'Éclipse',
        const DateUnivers(calendrier: 'kalaba', annee: 900),
      );
      await evenement('Fondation', const DateUnivers(annee: 1100));
    });
    await monter(tester);

    final FriseVueState etat = tester.state<FriseVueState>(
      find.byType(FriseVue),
    );
    // Les trois, de deux calendriers, sont sur la frise.
    final List<String> titres = <String>[
      for (final (Rect, ElementFrise) z in etat.placement.zones) z.$2.titre,
    ];
    expect(
      titres,
      containsAll(<String>['Bataille de Kirina', 'Éclipse', 'Fondation']),
    );

    final Offset origine = tester.getTopLeft(find.byKey(ClesFrise.canevas));
    final Rect zone = etat.placement.zones
        .firstWhere(
          ((Rect, ElementFrise) z) => z.$2.titre == 'Bataille de Kirina',
        )
        .$1
        .shift(origine);
    final double joursParPixel = etat.camera.joursParPixel;
    // Glisser d'environ 30 ans vers la droite.
    final double dx = 30 * 365.25 / joursParPixel;
    final TestGesture g = await tester.startGesture(
      zone.center,
      kind: PointerDeviceKind.mouse,
    );
    for (int i = 1; i <= 5; i++) {
      await g.moveTo(zone.center + Offset(dx * i / 5, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(find.text('Changer la date ?'), findsOneWidget);
    expect(find.textContaining('1235 → 126'), findsOneWidget);
    await tester.tap(find.byKey(ClesFrise.confirmer));
    await laisserTravailler(tester, fois: 25);

    // Le fichier .md a la nouvelle date, à la même précision (l'année).
    final String texte =
        await tester.runAsync(
          () => File(p.join(dossier.path, bataille.chemin)).readAsString(),
        ) ??
        '';
    expect(texte, contains(RegExp('annee: 126[45]')));
    expect(texte, isNot(contains('mois:')));
    expect(find.textContaining('modifiée'), findsOneWidget);
    await demonter(tester);
  });

  testWidgets('double-clic sur la frise : nouvel événement daté', (
    WidgetTester tester,
  ) async {
    await tester.runAsync(() async {
      await evenement('Début', const DateUnivers(annee: 1000));
      await evenement('Fin', const DateUnivers(annee: 2000));
    });
    await monter(tester);
    final Offset ici =
        tester.getCenter(find.byKey(ClesFrise.canevas)) + const Offset(0, 150);
    await tester.tapAt(ici);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(ici);
    await tester.pumpAndSettle();
    expect(find.text('Nouvel événement'), findsOneWidget);
    await tester.enterText(find.byKey(ClesFrise.titreNouveau), 'Couronnement');
    await tester.tap(find.byKey(ClesFrise.creer));
    await laisserTravailler(tester, fois: 25);

    final File f = File(p.join(dossier.path, 'Evenements', 'Couronnement.md'));
    expect(await tester.runAsync(f.exists), isTrue);
    final String texte = await tester.runAsync(f.readAsString) ?? '';
    expect(texte, contains('date_debut:'));
    expect(texte, contains(RegExp(r'annee: 1[45]\d\d')));
    await demonter(tester);
  });

  testWidgets('exporter la frise en SVG', (WidgetTester tester) async {
    await tester.runAsync(() async {
      await evenement('Bataille de Kirina', const DateUnivers(annee: 1235));
      await evenement('Fondation', const DateUnivers(annee: 1100));
    });
    final String sortie = p.join(dossier.path, 'frise.svg');
    plateforme.destinationImage = sortie;
    await monter(tester);
    await tester.tap(find.byKey(ClesFrise.exporter));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SVG'));
    await tester.tap(find.byKey(const Key('export.valider')));
    await laisserTravailler(tester, fois: 10);
    final String svg =
        await tester.runAsync(() => File(sortie).readAsString()) ?? '';
    expect(svg, startsWith('<?xml'));
    expect(svg, contains('Bataille de Kirina'));
    expect(svg, contains('Fondation'));
    expect(find.textContaining('Exporté'), findsOneWidget);
    await demonter(tester);
  });
}
