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
import 'package:projet_univers/features/toiles/domain/modeles_toile.dart';
import 'package:projet_univers/features/toiles/domain/resume_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';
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
  Future<Result<String>> creer(
    String titre, {
    Toile contenu = Toile.vide,
  }) async {
    appels.add(
      contenu.elements.isEmpty
          ? 'creer:$titre'
          : 'creer:$titre:${contenu.elements.length}',
    );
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
    await tester.tap(find.byKey(ClesToiles.vide));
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

  testWidgets('création depuis un modèle', (WidgetTester tester) async {
    await monter(tester, const ToilesVue());
    liste.add(const <ResumeToile>[]);
    await tester.pump();
    await tester.tap(find.byKey(ClesToiles.nouvelle));
    await tester.pumpAndSettle();
    expect(find.text('Intrigue en 3 actes'), findsOneWidget);
    await tester.tap(
      find.byKey(ClesToiles.modele(ModeleToile.troisActes.code)),
    );
    await tester.pumpAndSettle();
    // Le titre proposé est le nom du modèle.
    await tester.tap(find.text('Créer').last);
    await tester.pumpAndSettle();
    final int n = ModeleToile.troisActes.construire().elements.length;
    expect(service.appels, <String>['creer:Intrigue en 3 actes:$n']);
    expect(
      find.text('ouverte:Toiles/Intrigue en 3 actes.canvas'),
      findsOneWidget,
    );
  });
}
