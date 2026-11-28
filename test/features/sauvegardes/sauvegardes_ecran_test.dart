import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/routing/routeur_provider.dart';
import 'package:projet_univers/features/sauvegardes/application/sauvegardes_providers.dart';
import 'package:projet_univers/features/sauvegardes/data/sauvegardes_repository.dart';
import 'package:projet_univers/features/sauvegardes/domain/sauvegarde.dart';
import 'package:projet_univers/features/sauvegardes/presentation/sauvegardes_screen.dart';

import '../../helpers/pump_app.dart';

/// Sauvegardes en mémoire : aucune entrée-sortie (fausse horloge).
class SauvegardesFactices extends SauvegardesRepository {
  new() : super('/coffre-inexistant');

  final List<Sauvegarde> liste = <Sauvegarde>[
    Sauvegarde(
      chemin: '/s/2026-11-28_14-30-05.zip',
      date: DateTime(2026, 11, 28, 14, 30, 5),
      motif: MotifSauvegarde.automatique,
      taille: 2 * 1024 * 1024,
    ),
    Sauvegarde(
      chemin: '/s/2026-11-27_09-00-00_manuelle.zip',
      date: DateTime(2026, 11, 27, 9),
      motif: MotifSauvegarde.manuelle,
      taille: 300 * 1024,
    ),
  ];
  final List<Sauvegarde> restaurees = <Sauvegarde>[];

  @override
  List<Sauvegarde> lister() => List<Sauvegarde>.of(liste);

  @override
  Future<Result<Sauvegarde>> creer({
    MotifSauvegarde motif = MotifSauvegarde.manuelle,
  }) async {
    final Sauvegarde s = Sauvegarde(
      chemin: '/s/2026-11-29_08-00-00_manuelle.zip',
      date: DateTime(2026, 11, 29, 8),
      motif: motif,
      taille: 1024,
    );
    liste.insert(0, s);
    return Succes<Sauvegarde>(s);
  }

  @override
  Future<Result<Sauvegarde>> restaurer(Sauvegarde sauvegarde) async {
    restaurees.add(sauvegarde);
    return Succes<Sauvegarde>(sauvegarde);
  }
}

void main() {
  testWidgets('liste, sauvegarde immédiate, restauration confirmée', (
    WidgetTester tester,
  ) async {
    final SauvegardesFactices depot = SauvegardesFactices();
    final ProviderContainer c = await monterApp(
      tester,
      overrides: [sauvegardesRepositoryProvider.overrideWithValue(depot)],
    );
    unawaited(c.read(routeurProvider).push(RouteApp.sauvegardes.chemin));
    await tester.pumpAndSettle();

    expect(find.text('Sauvegardes'), findsOneWidget);
    expect(find.text('samedi 28 novembre 2026 14:30:05'), findsOneWidget);
    expect(find.text('Automatique · 2,0 Mo'), findsOneWidget);
    expect(find.text('Manuelle · 300 Ko'), findsOneWidget);

    await tester.tap(find.byKey(ClesSauvegardes.creer));
    await tester.pumpAndSettle();
    expect(find.text('Sauvegarde créée.'), findsOneWidget);
    expect(find.text('dimanche 29 novembre 2026 08:00:00'), findsOneWidget);

    await tester.tap(
      find.byKey(
        ClesSauvegardes.restaurer('/s/2026-11-27_09-00-00_manuelle.zip'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Restaurer cette sauvegarde ?'), findsOneWidget);
    // Annuler : rien n'est restauré.
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(depot.restaurees, isEmpty);

    await tester.tap(
      find.byKey(
        ClesSauvegardes.restaurer('/s/2026-11-27_09-00-00_manuelle.zip'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Restaurer'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(depot.restaurees.single.motif, MotifSauvegarde.manuelle);
  });
}
