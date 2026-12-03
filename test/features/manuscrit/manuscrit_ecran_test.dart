import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/coffres/domain/coffre.dart';
import 'package:projet_univers/features/coffres/domain/config_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/manuscrit_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/export/domain/document_fiche.dart';
import 'package:projet_univers/features/manuscrit/data/manuscrit_repository.dart';
import 'package:projet_univers/features/manuscrit/domain/statut_chapitre.dart';
import 'package:projet_univers/features/manuscrit/domain/version_chapitre.dart';
import 'package:projet_univers/features/manuscrit/presentation/carte_partage.dart';
import 'package:projet_univers/features/manuscrit/presentation/lecture_screen.dart';
import 'package:projet_univers/features/manuscrit/presentation/libelles_manuscrit.dart';
import 'package:projet_univers/features/manuscrit/presentation/manuscrit_screen.dart';
import 'package:projet_univers/features/manuscrit/presentation/versions_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/plateforme_factice.dart';
import 'livre_exemple.dart';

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
  late ManuscritService manuscrit;
  late PlateformeFactice plateforme;

  setUp(() {
    dossier = Directory.systemTemp.createTempSync('manuscrit_ecran_');
    index = IndexCoffre.memoire();
    service = EntiteService(
      depot: EntiteRepository(dossier.path),
      indexeur: IndexeurFiches(index, RegistreTypes.natif()),
    );
    manuscrit = ManuscritService(service);
    plateforme = PlateformeFactice(dossierParDefaut: dossier.path);
  });
  tearDown(() async {
    await index.close();
    dossier.deleteSync(recursive: true);
  });

  /// Laisse les entrées-sorties réelles avancer.
  Future<void> laisserTravailler(WidgetTester tester, {int fois = 20}) async {
    for (int i = 0; i < fois; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Attend (en temps réel, 6 s au plus) que [condition] soit vraie.
  Future<void> attendre(WidgetTester tester, bool Function() condition) async {
    for (int i = 0; i < 150 && !condition(); i++) {
      await laisserTravailler(tester, fois: 1);
    }
    await laisserTravailler(tester, fois: 4);
  }

  Future<void> demonter(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> monter(WidgetTester tester, Widget ecran) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final CoffreOuvert ouvert = CoffreOuvert(
      coffre: Coffre(
        racine: dossier.path,
        config: const ConfigCoffre(nom: 'Kalaba'),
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
        child: MaterialApp(
          locale: const Locale('fr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<Object?>>[
            ...GlobalMaterialLocalizations.delegates,
            ...AppLocalizations.localizationsDelegates,
          ],
          home: ecran,
        ),
      ),
    );
    await laisserTravailler(tester);
  }

  /// Trois chapitres : « Le départ » (12 mots), « La traversée »,
  /// « Le retour ».
  Future<List<Chapitre>> chapitres() async {
    for (final String t in <String>['Le départ', 'La traversée', 'Le retour']) {
      await manuscrit.creer(t, (await manuscrit.lister()).valeurOuNull!);
    }
    final List<Chapitre> c = (await manuscrit.lister()).valeurOuNull!;
    await service.enregistrer(
      c[0].fiche.avecCorps(
        "L'aube se lève sur [[Ségou]]. Le fleuve brille sous le soleil.",
      ),
    );
    await service.enregistrer(
      c[1].fiche.avecCorps('La pirogue glisse vers le nord.'),
    );
    return (await manuscrit.lister()).valeurOuNull!;
  }

  String lireFichier(String relatif) =>
      File(p.join(dossier.path, relatif)).readAsStringSync();

  testWidgets('statut, objectif, tableau de liège et glisser-déposer', (
    WidgetTester tester,
  ) async {
    late List<Chapitre> c;
    await tester.runAsync(() async => c = await chapitres());
    await monter(tester, const ManuscritScreen());

    expect(find.byKey(ClesManuscrit.bandeau), findsOneWidget);
    expect(find.text('Le départ'), findsOneWidget);
    expect(find.text('Brouillon'), findsNWidgets(3));

    // Statut « Relu » : écrit dans le front-matter.
    await tester.tap(find.byKey(ClesManuscrit.statut(c[0].chemin)));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ClesManuscrit.choixStatut(StatutChapitre.relu)),
    );
    await laisserTravailler(tester);
    expect(lireFichier(c[0].chemin), contains('statut: relu'));
    expect(find.text('Relu'), findsOneWidget);

    // Objectif du chapitre : 500 mots.
    await tester.tap(find.byKey(ClesManuscrit.menu(c[0].chemin)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Objectif de mots…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(ClesManuscrit.champObjectif), '500');
    await tester.tap(find.byKey(ClesManuscrit.enregistrer));
    await laisserTravailler(tester);
    expect(lireFichier(c[0].chemin), contains('objectif: 500'));
    expect(find.text('12 / 500 mots'), findsOneWidget);

    // Tableau de liège : « Le retour » posé sur « Le départ » passe
    // en premier.
    await tester.tap(find.byKey(ClesManuscrit.vueTableau));
    await tester.pumpAndSettle();
    expect(find.byKey(ClesManuscrit.carte(c[2].chemin)), findsOneWidget);
    expect(find.text('La pirogue glisse vers le nord.'), findsOneWidget);
    final TestGesture geste = await tester.startGesture(
      tester.getCenter(find.byKey(ClesManuscrit.carte(c[2].chemin))),
    );
    // Appui long (tactile) : la carte se détache.
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await geste.moveBy(const Offset(-20, 0));
    await tester.pump();
    await geste.moveTo(
      tester.getCenter(find.byKey(ClesManuscrit.carte(c[0].chemin))),
    );
    await tester.pump();
    await geste.up();
    // Les trois chapitres sont réécrits (ordre 1, 2, 3).
    await attendre(tester, () => lireFichier(c[1].chemin).contains('ordre: 3'));
    late List<Chapitre> apres;
    await tester.runAsync(
      () async => apres = (await manuscrit.lister()).valeurOuNull!,
    );
    expect(apres.map((Chapitre x) => x.titre), <String>[
      'Le retour',
      'Le départ',
      'La traversée',
    ]);
    await demonter(tester);
  });

  testWidgets('réglages : objectif du jour et page de titre', (
    WidgetTester tester,
  ) async {
    await tester.runAsync(chapitres);
    await monter(tester, const ManuscritScreen());

    await tester.tap(find.byKey(ClesManuscrit.reglages));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(ClesManuscrit.champObjectifJour), '300');
    await tester.enterText(find.byKey(ClesManuscrit.champAuteur), 'Awa Traoré');
    await tester.tap(find.byKey(ClesManuscrit.enregistrer));
    await laisserTravailler(tester);

    final Map<String, Object?> json = jsonDecode(
      lireFichier(p.join('.univers', ManuscritRepository.fichierManuscrit)),
    ) as Map<String, Object?>;
    final Map<String, Object?> reglages =
        json['reglages']! as Map<String, Object?>;
    expect(reglages['objectifJour'], 300);
    expect(reglages['auteur'], 'Awa Traoré');
    expect(find.text('sur 300 visés'), findsOneWidget);
    await demonter(tester);
  });

  testWidgets('export EPUB : format, destination, fichier écrit', (
    WidgetTester tester,
  ) async {
    await tester.runAsync(chapitres);
    final String destination = p.join(dossier.path, 'Kalaba.epub');
    plateforme.destinationLivre = destination;
    await monter(tester, const ManuscritScreen());

    await tester.tap(find.byKey(ClesManuscrit.exporter));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ClesManuscrit.format('epub')));
    await attendre(tester, () => File(destination).existsSync());
    expect(find.textContaining('Manuscrit exporté'), findsOneWidget);
    final Archive zip = ZipDecoder().decodeBytes(
      File(destination).readAsBytesSync(),
    );
    expect(zip.files.first.name, 'mimetype');
    expect(
      zip.files.where((ArchiveFile f) => f.name.contains('chapitre-')),
      hasLength(3),
    );
    await demonter(tester);
  });

  testWidgets('versions : comparaison mot à mot et restauration', (
    WidgetTester tester,
  ) async {
    late Chapitre depart;
    late VersionChapitre v;
    final ManuscritRepository donnees = ManuscritRepository(dossier.path);
    await tester.runAsync(() async {
      depart = (await chapitres()).first;
      v = (await donnees.creerVersion(
        ManuscritRepository.cleChapitre(depart.fiche),
        'Le soleil se lève sur Ségou.',
        libelle: 'Premier jet',
      )).valeurOuNull!;
    });
    await monter(tester, VersionsScreen(chemin: depart.chemin));

    expect(find.text('Premier jet'), findsOneWidget);
    await tester.tap(find.byKey(ClesVersions.version(v.id)));
    await laisserTravailler(tester);
    final SelectableText comparaison = tester.widget<SelectableText>(
      find.byKey(ClesVersions.comparaison),
    );
    final List<InlineSpan> morceaux = comparaison.textSpan!.children!;
    final Iterable<String> barres = morceaux
        .whereType<TextSpan>()
        .where(
          (TextSpan s) => s.style?.decoration == TextDecoration.lineThrough,
        )
        .map((TextSpan s) => s.text!);
    expect(barres.join(), contains('soleil'));
    expect(find.textContaining('+'), findsWidgets);

    // Restaurer : le texte actuel est gardé, puis remplacé.
    await tester.tap(find.byKey(ClesVersions.menu(v.id)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ClesVersions.restaurer));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restaurer').last);
    await attendre(
      tester,
      () => find.text('Avant la restauration').evaluate().isNotEmpty,
    );
    expect(
      lireFichier(depart.chemin),
      contains('Le soleil se lève sur Ségou.'),
    );
    expect(find.text('Avant la restauration'), findsOneWidget);
    await demonter(tester);
  });

  testWidgets('lecture : livre, chapitre suivant, wiki', (
    WidgetTester tester,
  ) async {
    late List<Chapitre> c;
    await tester.runAsync(() async => c = await chapitres());
    await monter(tester, LectureScreen(chemin: c[0].chemin));

    expect(find.text('CHAPITRE 1'), findsOneWidget);
    expect(
      find.textContaining('fleuve brille', findRichText: true),
      findsOneWidget,
    );
    await tester.tap(find.byKey(ClesLecture.suivant));
    await laisserTravailler(tester);
    expect(find.text('CHAPITRE 2'), findsOneWidget);
    expect(find.textContaining('pirogue', findRichText: true), findsOneWidget);

    // Plus grand, puis wiki (encadré).
    await tester.tap(find.byKey(ClesLecture.plusGrand));
    await tester.pump();
    await tester.tap(find.byKey(ClesLecture.modeWiki));
    await tester.pumpAndSettle();
    expect(find.byKey(ClesLecture.encadre), findsOneWidget);
    await demonter(tester);
  });

  testWidgets('carte à partager : PNG de 1080 × 1350', (
    WidgetTester tester,
  ) async {
    final GlobalKey cle = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: FittedBox(
            child: RepaintBoundary(
              key: cle,
              child: SizedBox.fromSize(
                size: CartePartage.taille,
                child: CarteFichePartage(
                  document: DocumentFiche(
                    titre: 'Soundiata',
                    sousTitre: 'Personnage',
                    corps: '',
                    champs: const <(String, String)>[('Rôle', 'Roi')],
                    tags: const <String>['mandingue'],
                    couverture: pngExemple(),
                  ),
                  extrait: 'Le lion du Manding.',
                  coffre: 'Kalaba',
                ),
              ),
            ),
          ),
        ),
      ),
    );
    late Uint8List png;
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      png = await CartePartage.enPng(cle);
    });
    // En-tête PNG : largeur et hauteur (IHDR).
    final ByteData d = ByteData.sublistView(png);
    expect(png.sublist(1, 4), utf8.encode('PNG'));
    expect(d.getUint32(16), 1080);
    expect(d.getUint32(20), 1350);
  });

  test(
    'le journal suit les chapitres ; un texte réécrit a sa version',
    () async {
      final List<Chapitre> c = await chapitres();
      final ManuscritRepository donnees = ManuscritRepository(dossier.path);
      String cle(int i) => ManuscritRepository.cleChapitre(c[i].fiche);
      await manuscrit.synchroniserJournal(c);
      await service.enregistrer(
        c[2].fiche.avecCorps('Un deux trois quatre cinq.'),
      );
      // Mots écrits aujourd'hui dans l'appli : 12 + 6, puis 5.
      EtatManuscrit etat = (await donnees.lire()).valeurOuNull!;
      expect(etat.journal.motsDuJour(DateTime.now()), 23);
      // Chapitre vide jusque-là : rien à garder.
      expect((await donnees.versions(cle(2))).valeurOuNull, isEmpty);

      await service.enregistrer(c[1].fiche.avecCorps('La pirogue file.'));
      etat = (await donnees.lire()).valeurOuNull!;
      expect(etat.journal.motsDuJour(DateTime.now()), 20);
      final List<VersionChapitre> v = (await donnees.versions(cle(1)))
          .valeurOuNull!;
      expect(v.single.auto, isTrue);
      expect(
        (await donnees.lireVersion(cle(1), v.single.id)).valeurOuNull,
        'La pirogue glisse vers le nord.',
      );
    },
  );
}
