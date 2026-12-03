import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/calendriers/application/calendriers_providers.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/domain/modele_depart.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/espace/presentation/coque_espace.dart';
import 'package:projet_univers/features/graphe/application/graphe_providers.dart';
import 'package:projet_univers/features/sauvegardes/application/sauvegardes_providers.dart';
import 'package:projet_univers/features/toiles/application/toiles_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/plateforme_factice.dart';

void main() {
  test('un coffre ouvert, écouté par tous les écrans, se ferme', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final Directory temp = Directory.systemTemp.createTempSync('fermeture_');
    addTearDown(() => temp.deleteSync(recursive: true));
    final ProviderContainer c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        plateformeCoffresProvider.overrideWithValue(
          PlateformeFactice(dossierParDefaut: Directory.systemTemp.path),
        ),
      ],
    );
    addTearDown(c.dispose);

    final Result<CoffreOuvert> r = await c
        .read(coffreOuvertControleurProvider.notifier)
        .creer((
          dossierParent: temp.path,
          nom: 'Fermeture',
          description: '',
          modele: ModeleDepart.monUnivers,
          imageCouverture: null,
          genre: null,
        ));
    expect(r.failureOuNull, isNull);
    await c.read(synchronisationFichesProvider.future);

    // Tout ce que les écrans écoutent.
    c
      ..listen(fichesIndexeesProvider, (_, _) {})
      ..listen(fichesDetailleesProvider, (_, _) {})
      ..listen(liensCassesProvider, (_, _) {})
      ..listen(chronologieProvider, (_, _) {})
      ..listen(statsManuscritProvider, (_, _) {})
      ..listen(toilesIndexeesProvider, (_, _) {})
      ..listen(grapheCoffreProvider, (_, _) {})
      ..listen(nomsFichesProvider, (_, _) {})
      ..listen(changementsExternesProvider, (_, _) {})
      ..listen(sauvegardeAutomatiqueProvider, (_, _) {});
    final EntiteService s = c.read(entiteServiceProvider)!;
    await s.creer(
      type: c.read(registreTypesProvider).type('personnage')!,
      titre: 'Awa',
    );
    await Future<void>.delayed(const Duration(seconds: 1));

    await c
        .read(coffreOuvertControleurProvider.notifier)
        .fermer()
        .timeout(const Duration(seconds: 10));
  });
}
