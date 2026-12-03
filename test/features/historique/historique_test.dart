import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/corbeille/data/corbeille_repository.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/application/renommage_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/historique/application/historique.dart';
import 'package:projet_univers/features/historique/domain/commande.dart';

void main() {
  late Directory coffre;
  late IndexCoffre index;
  late EntiteService service;
  late ProviderContainer c;
  final RegistreTypes registre = RegistreTypes.natif();

  bool existe(String relatif) =>
      File(p.joinAll(<String>[coffre.path, ...p.posix.split(relatif)]))
          .existsSync();

  setUp(() {
    coffre = Directory.systemTemp.createTempSync('historique_');
    index = IndexCoffre.memoire();
    service = EntiteService(
      depot: EntiteRepository(coffre.path),
      indexeur: IndexeurFiches(index, registre),
    );
    c = ProviderContainer(
      overrides: [
        entiteServiceProvider.overrideWithValue(service),
        renommageServiceProvider.overrideWithValue(
          RenommageService(depot: service.depot, indexeur: service.indexeur),
        ),
      ],
    );
  });
  tearDown(() async {
    c.dispose();
    await index.close();
    coffre.deleteSync(recursive: true);
  });

  Historique h() => c.read(historiqueProvider.notifier);

  Future<Entite> creer(String titre) async => (await service.creer(
    type: registre.type('personnage')!,
    titre: titre,
  )).valeurOuNull!;

  test('création : annuler met à la corbeille, rétablir la ramène', () async {
    final Entite f = await creer('Awa');
    h().ajouter(CommandeCreation(f.chemin!, f.titre));

    final Result<Rejeu>? r = await h().annuler();
    expect(r!.valeurOuNull!.changement.nouveau, isNull);
    expect(existe(f.chemin!), isFalse);
    expect(c.read(historiqueProvider).annulables, isEmpty);

    await h().retablir();
    expect(existe(f.chemin!), isTrue);
    expect(c.read(historiqueProvider).retablissables, isEmpty);
  });

  test('suppression : annuler restaure la fiche', () async {
    final Entite f = await creer('Sogolon');
    final ElementCorbeille e = (await service.supprimer(f)).valeurOuNull!;
    h().ajouter(CommandeSuppression(e));
    expect(existe(f.chemin!), isFalse);

    final Result<Rejeu>? r = await h().annuler();
    expect(r!.valeurOuNull!.changement.nouveau, f.chemin);
    expect(existe(f.chemin!), isTrue);
    // Rétablir la supprime à nouveau, puis l'annuler la ramène encore.
    await h().retablir();
    expect(existe(f.chemin!), isFalse);
    await h().annuler();
    expect(existe(f.chemin!), isTrue);
  });

  test('déplacement : aller-retour', () async {
    final Entite f = await creer('Kouyaté');
    final Entite d = (await service.deplacer(f, 'Notes')).valeurOuNull!;
    h().ajouter(
      CommandeDeplacement(avant: f.chemin!, apres: d.chemin!, titre: 'K'),
    );
    await h().annuler();
    expect(existe(f.chemin!), isTrue);
    expect(existe(d.chemin!), isFalse);
    await h().retablir();
    expect(existe(d.chemin!), isTrue);
  });

  test('renommage : annuler rend l’ancien titre', () async {
    final Entite f = await creer('Soumaoro');
    final RenommageService r = c.read(renommageServiceProvider)!;
    final ResultatRenommage v = (await r.renommer(
      f,
      'Soumaoro Kanté',
    )).valeurOuNull!;
    h().ajouter(
      CommandeRenommage(
        chemin: v.fiche.chemin!,
        ancienTitre: 'Soumaoro',
        nouveauTitre: 'Soumaoro Kanté',
      ),
    );
    await h().annuler();
    expect(existe(f.chemin!), isTrue);
    expect((await service.lire(f.chemin!)).valeurOuNull!.titre, 'Soumaoro');
  });

  test(
    'une nouvelle action vide « rétablir » ; rien à annuler : null',
    () async {
      expect(await h().annuler(), isNull);
      final Entite f = await creer('A');
      h().ajouter(CommandeCreation(f.chemin!, f.titre));
      await h().annuler();
      expect(c.read(historiqueProvider).retablissables, hasLength(1));
      final Entite g = await creer('B');
      h().ajouter(CommandeCreation(g.chemin!, g.titre));
      expect(c.read(historiqueProvider).retablissables, isEmpty);
    },
  );

  test('échec (fichier disparu) : l’action quitte l’historique', () async {
    final Entite f = await creer('Fantôme');
    h().ajouter(CommandeCreation(f.chemin!, f.titre));
    File(p.join(coffre.path, f.chemin)).deleteSync();
    final Result<Rejeu>? r = await h().annuler();
    expect(r, isA<Echec<Rejeu>>());
    expect(c.read(historiqueProvider).annulables, isEmpty);
  });
}
