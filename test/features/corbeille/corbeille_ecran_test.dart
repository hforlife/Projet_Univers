import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/corbeille/application/corbeille_providers.dart';
import 'package:projet_univers/features/corbeille/data/corbeille_repository.dart';
import 'package:projet_univers/features/corbeille/presentation/corbeille_screen.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';

/// Restauration sans index : l'écran est testé ici, l'indexation dans
/// corbeille_test.dart.
class ServiceSansIndex extends EntiteService {
  new(String racine, IndexCoffre index)
    : super(
        depot: EntiteRepository(racine),
        indexeur: IndexeurFiches(index, RegistreTypes.natif()),
      );

  @override
  Future<Result<Entite>> restaurer(String idCorbeille) async =>
      (await this.corbeille.restaurer(idCorbeille)).map(
        (String chemin) =>
            Entite(donnees: const <String, Object?>{}, chemin: chemin),
      );
}

void main() {
  testWidgets('la corbeille liste, restaure, puis montre son état vide', (
    WidgetTester tester,
  ) async {
    final Directory coffre = Directory.systemTemp.createTempSync('corb_');
    addTearDown(() => coffre.deleteSync(recursive: true));
    final IndexCoffre index = IndexCoffre.memoire();
    addTearDown(index.close);
    final RegistreTypes registre = RegistreTypes.natif();
    final EntiteService service = ServiceSansIndex(coffre.path, index);
    late ElementCorbeille e;
    await tester.runAsync(() async {
      final Entite f = (await service.creer(
        type: registre.type('lieu')!,
        titre: 'Niani',
      )).valeurOuNull!;
      e = (await service.supprimer(f)).valeurOuNull!;
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          entiteServiceProvider.overrideWithValue(service),
          corbeilleProvider.overrideWithValue(service.corbeille),
        ],
        child: const MaterialApp(
          locale: Locale('fr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: <LocalizationsDelegate<Object?>>[
            ...GlobalMaterialLocalizations.delegates,
            ...AppLocalizations.localizationsDelegates,
          ],
          home: CorbeilleScreen(),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    expect(find.text('Niani'), findsOneWidget);
    expect(find.byKey(ClesCorbeille.vider), findsOneWidget);

    // L'action fait de vraies entrées-sorties : hors du temps simulé.
    await tester.runAsync(() async {
      tester
          .widget<FilledButton>(find.byKey(ClesCorbeille.restaurer(e.id)))
          .onPressed!();
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    expect(File(p.join(coffre.path, 'Lieux', 'Niani.md')).existsSync(), isTrue);
    expect(find.text('La corbeille est vide'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
