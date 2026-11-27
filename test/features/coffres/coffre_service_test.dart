import 'dart:io';

import 'package:drift/drift.dart' show QueryRow;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffre_service.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/archive_coffre.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/coffres/data/plateforme_coffres.dart';
import 'package:projet_univers/features/coffres/domain/coffre_recent.dart';
import 'package:projet_univers/features/coffres/domain/modele_depart.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/plateforme_factice.dart';

void main() {
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('service_'));
  tearDown(() => temp.deleteSync(recursive: true));

  DemandeCreationCoffre demande(String nom) => (
    dossierParent: temp.path,
    nom: nom,
    description: 'Description',
    modele: ModeleDepart.monUnivers,
    imageCouverture: null,
  );

  group('CoffreService', () {
    const CoffreService service = CoffreService(
      depot: CoffreRepository(),
      archive: ArchiveCoffre(),
    );

    test('créer ouvre aussi l’index dans .univers/index.sqlite', () async {
      final CoffreOuvert ouvert = (await service.creer(
        demande('Sahel'),
      )).valeurOuNull!;
      expect(File(ouvert.coffre.cheminIndex).existsSync(), isTrue);
      expect(
        await ouvert.index.select(ouvert.index.typesRelation).get(),
        isNotEmpty,
      );
      await ouvert.fermer();
    });

    test('un index corrompu est supprimé puis recréé', () async {
      final CoffreOuvert premier = (await service.creer(
        demande('Corrompu'),
      )).valeurOuNull!;
      await premier.fermer();
      File(
        premier.coffre.cheminIndex,
      ).writeAsStringSync('ceci n’est pas une base');
      for (final String s in <String>['-wal', '-shm']) {
        final File f = File('${premier.coffre.cheminIndex}$s');
        if (f.existsSync()) f.deleteSync();
      }

      final CoffreOuvert second = (await service.ouvrir(
        premier.coffre.racine,
      )).valeurOuNull!;
      expect(
        await second.index.select(second.index.typesRelation).get(),
        isNotEmpty,
      );
      await second.fermer();
    });

    test('un index créé par une version plus récente est recréé', () async {
      final CoffreOuvert premier = (await service.creer(
        demande('Futur'),
      )).valeurOuNull!;
      await premier.index.customStatement('PRAGMA user_version = 42');
      await premier.fermer();

      final CoffreOuvert second = (await service.ouvrir(
        premier.coffre.racine,
      )).valeurOuNull!;
      final QueryRow v = await second.index
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(v.read<int>('user_version'), 1);
      await second.fermer();
    });

    test('un échec de fichier est propagé, sans index ouvert', () async {
      final Failure? f = (await service.ouvrir(
        p.join(temp.path, 'absent'),
      )).failureOuNull;
      expect(f, isA<EchecFichier>());
    });

    test('importer un ZIP ouvre le coffre importé', () async {
      final CoffreOuvert source = (await service.creer(
        demande('Voyageur'),
      )).valeurOuNull!;
      final String zip = p.join(temp.path, 'v.zip');
      expect(
        (await service.exporterZip(source, destination: zip)).estSucces,
        isTrue,
      );
      await source.fermer();

      final Directory appareil = Directory(p.join(temp.path, 'android'))
        ..createSync();
      final CoffreOuvert importe = (await service.importerZip(
        zip: zip,
        dossierParent: appareil.path,
      )).valeurOuNull!;
      expect(importe.coffre.nom, 'Voyageur');
      expect(p.isWithin(appareil.path, importe.coffre.racine), isTrue);
      await importe.fermer();
    });
  });

  group('Critère de réception du lot 1', () {
    /// Simule un lancement de l'appli : nouveau conteneur Riverpod,
    /// mêmes préférences locales et mêmes fichiers sur le disque.
    Future<ProviderContainer> lancerAppli(PlateformeCoffres plateforme) async {
      final ProviderContainer conteneur = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(
            await SharedPreferences.getInstance(),
          ),
          plateformeCoffresProvider.overrideWithValue(plateforme),
        ],
      );
      return conteneur;
    }

    test(
      'créer, fermer l’appli, rouvrir : coffre et index retrouvés',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final PlateformeFactice plateforme = PlateformeFactice(
          dossierParDefaut: temp.path,
        );

        // 1. Première session : création, et une ligne écrite dans l'index.
        final ProviderContainer session1 = await lancerAppli(plateforme);
        final Result<CoffreOuvert> cree = await session1
            .read(coffreOuvertControleurProvider.notifier)
            .creer(demande('Empire du Ghana'));
        final CoffreOuvert ouvert = cree.valeurOuNull!;
        await ouvert.index
            .into(ouvert.index.tags)
            .insert(
              TagsCompanion.insert(chemin: 'epoque/wagadou'),
            );

        // 2. Fermeture de l'appli : tout l'état en mémoire disparaît.
        await session1.read(coffreOuvertControleurProvider.notifier).fermer();
        session1.dispose();

        // 3. Nouvelle session : le coffre est dans les récents…
        final ProviderContainer session2 = await lancerAppli(plateforme);
        addTearDown(session2.dispose);
        final List<CoffreRecent> recents = session2.read(
          coffresRecentsProvider,
        );
        expect(recents.single.nom, 'Empire du Ghana');
        expect(recents.single.racine, ouvert.coffre.racine);

        // … il se rouvre avec sa config, ses notes et son index intacts.
        final CoffreOuvert rouvert =
            (await session2
                    .read(coffreOuvertControleurProvider.notifier)
                    .ouvrir(recents.single.racine))
                .valeurOuNull!;
        expect(rouvert.coffre, ouvert.coffre);
        expect(
          File(StructureCoffre.cheminIndex(rouvert.coffre.racine)).existsSync(),
          isTrue,
        );
        final List<TagIndexe> tags = await rouvert.index
            .select(rouvert.index.tags)
            .get();
        expect(tags.single.chemin, 'epoque/wagadou');
        expect(
          Directory(p.join(rouvert.coffre.racine, 'Notes')).listSync(),
          hasLength(2),
        );
        await session2.read(coffreOuvertControleurProvider.notifier).fermer();
      },
    );

    test('ouvrir un autre coffre ferme l’index du précédent', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final ProviderContainer c = await lancerAppli(
        PlateformeFactice(dossierParDefaut: temp.path),
      );
      addTearDown(c.dispose);
      final CoffreOuvertControleur controleur = c.read(
        coffreOuvertControleurProvider.notifier,
      );
      final CoffreOuvert a = (await controleur.creer(
        demande('A'),
      )).valeurOuNull!;
      await controleur.creer(demande('B'));

      expect(c.read(coffreOuvertControleurProvider)?.coffre.nom, 'B');
      await expectLater(
        a.index.select(a.index.tags).get(),
        throwsA(anything),
      );
      expect(
        c.read(coffresRecentsProvider).map((CoffreRecent r) => r.nom),
        <String>['B', 'A'],
      );
      await controleur.fermer();
    });
  });
}
