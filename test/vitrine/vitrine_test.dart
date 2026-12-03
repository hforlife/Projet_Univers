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
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/presentation/fiche_screen.dart';
import 'package:projet_univers/features/espace/application/onglets_controleur.dart';
import 'package:projet_univers/features/espace/domain/section_espace.dart';
import 'package:projet_univers/features/espace/presentation/coque_espace.dart';
import 'package:projet_univers/features/graphe/application/graphe_providers.dart';
import 'package:projet_univers/features/graphe/application/moteur_graphe.dart';
import 'package:projet_univers/features/manuscrit/presentation/lecture_screen.dart';
import 'package:projet_univers/features/manuscrit/presentation/libelles_manuscrit.dart';
import 'package:projet_univers/features/parametres/domain/mode_theme.dart';

import '../helpers/pump_app.dart';

const String demo = 'build/demo/Démo - One Piece';
const String kalaba = 'build/demo/Démo - Les Terres de Kalaba';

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
  await famille('NotoSerif', <String>[
    for (final String g in <String>['Regular', 'Bold', 'Italic', 'BoldItalic'])
      '$a/NotoSerif-$g.ttf',
  ]);
  await famille('NotoSerifDisplay', <String>['$a/NotoSerifDisplay-Bold.ttf']);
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

  Future<void> ouvrirDemo(
    WidgetTester tester,
    ProviderContainer c, {
    String demo = demo,
  }) async {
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
              RouteApp.parametreChemin: 'Toiles/Alliances.canvas',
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
        await ouvrirDemo(tester, c, demo: kalaba);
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

  for (final String toile in <String>['Alliances', 'Généalogie']) {
    testWidgets('toile $toile (Kalaba)', (WidgetTester tester) async {
      await capturer(
        tester,
        nom: 'toile_${toile.toLowerCase()}',
        theme: ModeTheme.sombre,
        taille: const Size(1440, 900),
        scenario: (ProviderContainer c) async {
          await ouvrirDemo(tester, c, demo: kalaba);
          await aller(
            tester,
            c,
            Uri(
              path: RouteApp.toile.chemin,
              queryParameters: <String, String>{
                RouteApp.parametreChemin: 'Toiles/$toile.canvas',
              },
            ).toString(),
          );
        },
      );
    });
  }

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

  // --- Manuscrit (V3 lot 6) ----------------------------------------------

  Future<void> patienter(WidgetTester tester, [int fois = 10]) async {
    for (int i = 0; i < fois; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  for (final bool tableau in <bool>[false, true]) {
    testWidgets('manuscrit ${tableau ? 'tableau' : 'liste'}', (
      WidgetTester tester,
    ) async {
      await capturer(
        tester,
        nom: 'manuscrit_${tableau ? 'tableau' : 'liste'}',
        theme: ModeTheme.sombre,
        taille: const Size(1440, 900),
        scenario: (ProviderContainer c) async {
          await ouvrirDemo(tester, c, demo: kalaba);
          await aller(tester, c, RouteApp.manuscrit.chemin);
          await patienter(tester);
          if (tableau) {
            await tester.tap(find.byKey(ClesManuscrit.vueTableau));
            await patienter(tester, 3);
          }
        },
      );
    });
  }

  for (final ModeLecture mode in ModeLecture.values) {
    testWidgets('lecture ${mode.name}', (WidgetTester tester) async {
      await capturer(
        tester,
        nom: 'lecture_${mode.name}',
        theme: ModeTheme.clair,
        taille: const Size(1440, 900),
        scenario: (ProviderContainer c) async {
          await ouvrirDemo(tester, c, demo: kalaba);
          await aller(
            tester,
            c,
            Uri(
              path: RouteApp.lecture.chemin,
              queryParameters: <String, String>{
                RouteApp.parametreChemin: mode == ModeLecture.livre
                    ? 'Chapitres/01 - Le chant interdit.md'
                    : 'Personnages/Awa Kanté.md',
              },
            ).toString(),
          );
          await patienter(tester);
        },
      );
    });
  }

  testWidgets('carte à partager', (WidgetTester tester) async {
    await capturer(
      tester,
      nom: 'carte_partage',
      theme: ModeTheme.sombre,
      taille: const Size(1440, 1000),
      scenario: (ProviderContainer c) async {
        await ouvrirDemo(tester, c, demo: kalaba);
        await aller(
          tester,
          c,
          Uri(
            path: RouteApp.fiche.chemin,
            queryParameters: <String, String>{
              RouteApp.parametreChemin: 'Personnages/Awa Kanté.md',
            },
          ).toString(),
        );
        await tester.tap(find.byType(PopupMenuButton<VoidCallback>));
        await patienter(tester, 3);
        await tester.tap(find.byKey(ClesFicheEcran.cartePartage));
        await patienter(tester, 6);
      },
    );
  });
}
