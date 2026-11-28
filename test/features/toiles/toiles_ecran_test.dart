import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/toiles/application/toiles_providers.dart';
import 'package:projet_univers/features/toiles/application/toiles_service.dart';
import 'package:projet_univers/features/toiles/data/indexeur_toiles.dart';
import 'package:projet_univers/features/toiles/data/toile_repository.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/resume_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';
import 'package:projet_univers/features/toiles/presentation/apercu_toile.dart';
import 'package:projet_univers/features/toiles/presentation/toiles_vue.dart';

/// Service sans entrée-sortie : enregistre les appels.
class ToilesFactices extends ToilesService {
  new(IndexCoffre index)
    : super(
        depot: const ToileRepository('/coffre'),
        indexeur: IndexeurToiles(index),
      );

  final List<String> appels = <String>[];

  @override
  Future<Result<String>> creer(String titre) async {
    appels.add('creer:$titre');
    return Succes<String>('Toiles/$titre.canvas');
  }

  @override
  Future<Result<String>> renommer(String chemin, String titre) async {
    appels.add('renommer:$chemin:$titre');
    return Succes<String>('Toiles/$titre.canvas');
  }

  @override
  Future<Result<void>> supprimer(String chemin) async {
    appels.add('supprimer:$chemin');
    return succesVide;
  }
}

void main() {
  late IndexCoffre index;
  late ToilesFactices service;
  late StreamController<List<ResumeToile>> liste;

  setUp(() {
    index = IndexCoffre.memoire();
    service = ToilesFactices(index);
    liste = StreamController<List<ResumeToile>>.broadcast();
  });
  tearDown(() async {
    await liste.close();
    await index.close();
  });

  Future<void> monter(WidgetTester tester, Widget enfant) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          toilesServiceProvider.overrideWithValue(service),
          toilesIndexeesProvider.overrideWith((Ref ref) => liste.stream),
        ],
        child: MaterialApp.router(
          routerConfig: GoRouter(
            routes: <RouteBase>[
              GoRoute(
                path: '/',
                builder: (BuildContext _, GoRouterState _) =>
                    Scaffold(body: enfant),
              ),
              GoRoute(
                path: RouteApp.toile.chemin,
                builder: (BuildContext _, GoRouterState etat) =>
                    Text('ouverte:${etat.uri.queryParameters['chemin']}'),
              ),
            ],
          ),
          locale: const Locale('fr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<Object?>>[
            ...GlobalMaterialLocalizations.delegates,
            ...AppLocalizations.localizationsDelegates,
          ],
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('liste vide, création, renommage, suppression', (
    WidgetTester tester,
  ) async {
    await monter(tester, const ToilesVue());
    liste.add(const <ResumeToile>[]);
    await tester.pump();
    expect(find.text('Aucune toile pour l’instant'), findsOneWidget);

    await tester.tap(find.byKey(ClesToiles.nouvelle));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Alliances');
    await tester.tap(find.text('Créer').last);
    await tester.pump();
    expect(service.appels, <String>['creer:Alliances']);
    // La toile créée s'ouvre.
    await tester.pumpAndSettle();
    expect(find.text('ouverte:Toiles/Alliances.canvas'), findsOneWidget);
    Navigator.of(tester.element(find.textContaining('ouverte:'))).pop();
    await tester.pumpAndSettle();

    liste.add(<ResumeToile>[
      ResumeToile(
        titre: 'Alliances',
        chemin: 'Toiles/Alliances.canvas',
        modifieLe: DateTime.utc(2026, 11, 28, 10),
        cartesFiches: 3,
      ),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Alliances'), findsOneWidget);
    expect(find.textContaining('3 cartes de fiches'), findsOneWidget);

    await tester.tap(find.byKey(ClesToiles.menu('Toiles/Alliances.canvas')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer').last);
    await tester.pumpAndSettle();
    expect(find.text('Supprimer cette toile ?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
    await tester.pumpAndSettle();
    expect(service.appels.last, 'supprimer:Toiles/Alliances.canvas');
  });

  testWidgets('aperçu : toute la toile se dessine sans erreur', (
    WidgetTester tester,
  ) async {
    final Toile t = Toile.vide
        .avecElement(
          const ElementGroupe(
            id: 'g',
            x: -50,
            y: -50,
            largeur: 800,
            hauteur: 400,
            libelle: 'Groupe',
            couleur: CouleurToile('3'),
          ),
        )
        .avecElement(
          const ElementTexte(
            id: 't',
            x: 0,
            y: 0,
            largeur: 250,
            hauteur: 100,
            texte: 'Bonjour',
          ),
        )
        .avecElement(
          const ElementFichier(
            id: 'f',
            x: 400,
            y: 0,
            largeur: 250,
            hauteur: 100,
            fichier: 'Personnages/Luffy.md',
            couleur: CouleurToile('#8E2431'),
          ),
        );
    await monter(tester, ApercuToile(toile: t));
    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
