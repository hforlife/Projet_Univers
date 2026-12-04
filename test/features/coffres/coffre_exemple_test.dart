import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/calendriers/application/calendriers_providers.dart';
import 'package:projet_univers/features/cartes/data/carte_repository.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/presentation/actions_coffres.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/application/manuscrit_service.dart';
import 'package:projet_univers/features/manuscrit/domain/statut_chapitre.dart';
import 'package:projet_univers/features/toiles/application/toiles_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/plateforme_factice.dart';

void main() {
  test(
    "le coffre d'exemple livré s'importe complet et sans lien cassé",
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final Directory temp = Directory.systemTemp.createTempSync('exemple_');
      addTearDown(() => temp.deleteSync(recursive: true));
      final ProviderContainer c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          plateformeCoffresProvider.overrideWithValue(
            PlateformeFactice(dossierParDefaut: temp.path),
          ),
        ],
      );
      addTearDown(c.dispose);

      final Result<CoffreOuvert> r = await c
          .read(coffreOuvertControleurProvider.notifier)
          .importerZip(
            zip: ActionsCoffres.archiveExemple,
            dossierParent: temp.path,
          );
      expect(r.failureOuNull, isNull);
      final CoffreOuvert ouvert = r.valeurOuNull!;
      expect(ouvert.coffre.nom, 'Les Terres de Kalaba');
      await c.read(synchronisationFichesProvider.future);

      c
        ..listen(fichesIndexeesProvider, (_, _) {})
        ..listen(liensCassesProvider, (_, _) {})
        ..listen(toilesIndexeesProvider, (_, _) {})
        ..listen(chronologieProvider, (_, _) {});
      expect(
        (await c.read(fichesIndexeesProvider.future)).length,
        greaterThanOrEqualTo(15),
      );
      expect(await c.read(liensCassesProvider.future), 0);
      expect((await c.read(toilesIndexeesProvider.future)).length, 2);
      expect(c.read(catalogueCalendriersProvider).personnalises, isNotEmpty);
      expect(await c.read(chronologieProvider.future), isNotEmpty);

      // Manuscrit de 3 chapitres, avec statuts.
      final List<Chapitre> chapitres =
          (await c.read(manuscritServiceProvider)!.lister()).valeurOuNull!;
      expect(chapitres, hasLength(3));
      expect(chapitres.map((Chapitre x) => x.statut), <StatutChapitre>[
        StatutChapitre.termine,
        StatutChapitre.relu,
        StatutChapitre.brouillon,
      ]);

      // Carte du monde et sous-carte, repères reliés à des fiches.
      final List<Carte> cartes = await CarteRepository(ouvert.coffre.racine)
          .lister();
      expect(cartes.map((Carte x) => x.titre), <String>[
        'Les Terres de Kalaba',
        'Pays de Djéliba',
      ]);
      final Carte monde = cartes.first;
      final Carte pays = cartes.last;
      expect(pays.parent, monde.chemin);
      expect(
        monde.reperes.where((Repere x) => x.sousCarte == pays.chemin),
        hasLength(1),
      );
      final Set<String?> ids = <String?>{
        for (final f in await c.read(fichesIndexeesProvider.future)) f.id,
      };
      for (final Repere x in <Repere>[...monde.reperes, ...pays.reperes]) {
        expect(ids, contains(x.ficheId), reason: x.libelle);
      }
      expect(monde.dessin!.tampons, isNotEmpty);

      await c.read(coffreOuvertControleurProvider.notifier).fermer();
    },
  );
}
