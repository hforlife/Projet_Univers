// Captures d'écran de l'appli sur le coffre de démonstration One Piece,
// avec les vraies polices, pour relire le design :
//
//   dart run tool/generer_coffres_demo.dart build/demo
//   flutter test test/vitrine --run-skipped --update-goldens
//
// Les images sont écrites dans test/vitrine/captures/ (non versionné).
@Tags(<String>['vitrine'])
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/routing/routeur_provider.dart';
import 'package:projet_univers/features/coffres/application/coffre_service.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/archive_coffre.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/espace/application/onglets_controleur.dart';
import 'package:projet_univers/features/espace/domain/section_espace.dart';
import 'package:projet_univers/features/espace/presentation/coque_espace.dart';
import 'package:projet_univers/features/graphe/application/graphe_providers.dart';
import 'package:projet_univers/features/graphe/application/moteur_graphe.dart';
import 'package:projet_univers/features/parametres/domain/mode_theme.dart';

import '../helpers/pump_app.dart';

const String demo = 'build/demo/Démo - One Piece';

Future<void> chargerPolices() async {
  Future<void> famille(String nom, List<String> fichiers) async {
    final FontLoader l = FontLoader(nom);
    for (final String f in fichiers) {
      l.addFont(
        Future<ByteData>.value(ByteData.sublistView(File(f).readAsBytesSync())),
      );
    }
    await l.load();
  }

  const String a = 'assets/polices';
  await famille('Manrope', <String>[
    for (final String g in <String>[
      'Regular',
      'Medium',
      'SemiBold',
      'Bold',
      'ExtraBold',
    ])
      '$a/Manrope-$g.ttf',
  ]);
  // flutter_tester est dans …/bin/cache/artifacts/engine/<plateforme>/.
  String dossier = p.dirname(Platform.resolvedExecutable);
  String? icones;
  while (icones == null && p.dirname(dossier) != dossier) {
    final String c = p.join(
      dossier,
      'artifacts',
      'material_fonts',
      'MaterialIcons-Regular.otf',
    );
    if (File(c).existsSync()) icones = c;
    dossier = p.dirname(dossier);
  }
  await famille('MaterialIcons', <String>[icones!]);
}

void main() {
  setUpAll(chargerPolices);

  Future<void> capturer(
    WidgetTester tester, {
    required String nom,
    required ModeTheme theme,
    required Size taille,
    required Future<void> Function(ProviderContainer c) scenario,
  }) async {
    tester.view.physicalSize = taille;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ProviderContainer c = await monterApp(
      tester,
      preferencesInitiales: <String, Object>{'interface.theme': theme.name},
      overrides: [
        coffreServiceProvider.overrideWithValue(
          CoffreService(
            depot: const CoffreRepository(),
            archive: const ArchiveCoffre(),
            ouvreurIndex: (File _) => IndexCoffre.memoire(),
          ),
        ),
        fabriqueMoteurProvider.overrideWithValue(MoteurLocal.new),
      ],
    );
    await scenario(c);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('captures/$nom.png'),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  }

  Future<void> ouvrirDemo(WidgetTester tester, ProviderContainer c) async {
    await tester.runAsync(() async {
      await c
          .read(coffreOuvertControleurProvider.notifier)
          .ouvrir(p.absolute(demo));
      await c.read(synchronisationFichesProvider.future);
    });
    await tester.pump();
  }

  Future<void> aller(
    WidgetTester tester,
    ProviderContainer c,
    String chemin,
  ) async {
    c.read(routeurProvider).go(chemin);
    for (int i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  final String fiche = Uri(
    path: RouteApp.fiche.chemin,
    queryParameters: <String, String>{
      RouteApp.parametreChemin: 'Personnages/Monkey D. Luffy.md',
    },
  ).toString();

  for (final ModeTheme t in <ModeTheme>[ModeTheme.sombre, ModeTheme.clair]) {
    testWidgets('accueil ${t.name}', (WidgetTester tester) async {
      await capturer(
        tester,
        nom: 'accueil_${t.name}',
        theme: t,
        taille: const Size(1440, 1000),
        scenario: (ProviderContainer c) async {},
      );
    });

    testWidgets('espace ${t.name}', (WidgetTester tester) async {
      await capturer(
        tester,
        nom: 'espace_${t.name}',
        theme: t,
        taille: const Size(1440, 1000),
        scenario: (ProviderContainer c) async {
          await ouvrirDemo(tester, c);
          await aller(tester, c, RouteApp.espace.chemin);
        },
      );
    });

    testWidgets('fiche ${t.name}', (WidgetTester tester) async {
      await capturer(
        tester,
        nom: 'fiche_${t.name}',
        theme: t,
        taille: const Size(1440, 1000),
        scenario: (ProviderContainer c) async {
          await ouvrirDemo(tester, c);
          await aller(tester, c, RouteApp.espace.chemin);
          // Sur ordinateur, une fiche s'ouvre dans un onglet de l'espace.
          c
              .read(ongletsProvider.notifier)
              .ouvrir('Personnages/Monkey D. Luffy.md');
          for (int i = 0; i < 8; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 80)),
            );
            await tester.pump(const Duration(milliseconds: 100));
          }
        },
      );
    });
  }

  testWidgets('fiche mobile', (WidgetTester tester) async {
    await capturer(
      tester,
      nom: 'fiche_mobile',
      theme: ModeTheme.sombre,
      taille: const Size(412, 900),
      scenario: (ProviderContainer c) async {
        await ouvrirDemo(tester, c);
        await aller(tester, c, fiche);
      },
    );
  });

  testWidgets('toile', (WidgetTester tester) async {
    await capturer(
      tester,
      nom: 'toile_sombre',
      theme: ModeTheme.sombre,
      taille: const Size(1440, 1000),
      scenario: (ProviderContainer c) async {
        await ouvrirDemo(tester, c);
        await aller(
          tester,
          c,
          Uri(
            path: RouteApp.toile.chemin,
            queryParameters: <String, String>{
              RouteApp.parametreChemin: 'Toiles/Équipage.canvas',
            },
          ).toString(),
        );
      },
    );
  });

  testWidgets('graphe', (WidgetTester tester) async {
    await capturer(
      tester,
      nom: 'graphe_sombre',
      theme: ModeTheme.sombre,
      taille: const Size(1440, 1000),
      scenario: (ProviderContainer c) async {
        await ouvrirDemo(tester, c);
        await aller(tester, c, RouteApp.graphe.chemin);
        for (int i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
      },
    );
  });

  testWidgets('chronologie', (WidgetTester tester) async {
    await capturer(
      tester,
      nom: 'chronologie_sombre',
      theme: ModeTheme.sombre,
      taille: const Size(1440, 900),
      scenario: (ProviderContainer c) async {
        // Une copie du coffre de démonstration, avec des événements datés.
        late String copie;
        await tester.runAsync(() async {
          final Directory d = Directory.systemTemp.createTempSync('chrono_');
          copie = p.join(d.path, 'One Piece');
          await Process.run('cp', <String>['-r', demo, copie]);
          await c.read(coffreOuvertControleurProvider.notifier).ouvrir(copie);
          await c.read(synchronisationFichesProvider.future);
          final EntiteService s = c.read(entiteServiceProvider)!;
          final TypeFiche ev = c.read(registreTypesProvider).type('evenement')!;
          final math.Random r = math.Random(3);
          const List<(String, int, int, List<String>)> faits =
              <(String, int, int, List<String>)>[
                ('Siècle oublié', -900, -800, <String>[]),
                ('Royaume ancien', -1000, -900, <String>[]),
                ('Exécution de Roger', 1498, 1498, <String>['Gol D. Roger']),
                ('Départ de Luffy', 1520, 1520, <String>['Monkey D. Luffy']),
                (
                  'Arrivée à Arlong Park',
                  1521,
                  1521,
                  <String>['Monkey D. Luffy', 'Nami', 'Arlong'],
                ),
                (
                  'Guerre au sommet',
                  1522,
                  1522,
                  <String>['Monkey D. Luffy', 'Portgas D. Ace'],
                ),
                (
                  'Entraînement de deux ans',
                  1522,
                  1524,
                  <String>['Monkey D. Luffy', 'Roronoa Zoro'],
                ),
                ('Grande ère de la piraterie', 1498, 1524, <String>[]),
                (
                  'Bataille de Wano',
                  1524,
                  1524,
                  <String>['Monkey D. Luffy', 'Kaido'],
                ),
              ];
          for (final (String t, int a, int b, List<String> qui) in faits) {
            await s.creer(
              type: ev,
              titre: t,
              champs: <String, Object?>{
                'date_debut': <String, Object?>{
                  'annee': a,
                  'mois': 1 + r.nextInt(12),
                },
                if (b != a) 'date_fin': <String, Object?>{'annee': b},
                'participants': <Object?>[for (final String q in qui) '[[$q]]'],
              },
            );
          }
        });
        await tester.pump();
        await aller(tester, c, RouteApp.espace.chemin);
        await tester.tap(
          find.byKey(ClesCoque.section(SectionEspace.chronologie)),
        );
        for (int i = 0; i < 8; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 60)),
          );
          await tester.pump(const Duration(milliseconds: 80));
        }
      },
    );
  });

  testWidgets('graphe par faction', (WidgetTester tester) async {
    await capturer(
      tester,
      nom: 'graphe_factions',
      theme: ModeTheme.sombre,
      taille: const Size(1440, 1000),
      scenario: (ProviderContainer c) async {
        await ouvrirDemo(tester, c);
        await aller(tester, c, RouteApp.graphe.chemin);
        for (int i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.tap(find.text('Par faction'));
        for (int i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
      },
    );
  });

  testWidgets('graphe mobile', (WidgetTester tester) async {
    await capturer(
      tester,
      nom: 'graphe_mobile',
      theme: ModeTheme.sombre,
      taille: const Size(412, 900),
      scenario: (ProviderContainer c) async {
        await ouvrirDemo(tester, c);
        await aller(tester, c, RouteApp.espace.chemin);
        await tester.tap(find.byKey(ClesCoque.section(SectionEspace.graphe)));
        for (int i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
      },
    );
  });
}
