import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/data/archive_coffre.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/corbeille/data/corbeille_repository.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';

void main() {
  late Directory coffre;
  late CorbeilleRepository corbeille;

  File fichier(String relatif) =>
      File(p.joinAll(<String>[coffre.path, ...p.posix.split(relatif)]));

  setUp(() {
    coffre = Directory.systemTemp.createTempSync('corbeille_');
    corbeille = CorbeilleRepository(coffre.path);
    fichier('Personnages/Awa.md')
      ..createSync(recursive: true)
      ..writeAsStringSync('Awa');
  });
  tearDown(() => coffre.deleteSync(recursive: true));

  test('jeter puis restaurer : le fichier revient à sa place', () async {
    final ElementCorbeille e = (await corbeille.jeter(
      'Personnages/Awa.md',
      titre: 'Awa',
    )).valeurOuNull!;
    expect(fichier('Personnages/Awa.md').existsSync(), isFalse);
    expect((await corbeille.lister()).single.titre, 'Awa');
    expect(corbeille.dossier, p.join(coffre.path, '.univers', 'corbeille'));

    final Result<String> r = await corbeille.restaurer(e.id);
    expect(r.valeurOuNull, 'Personnages/Awa.md');
    expect(fichier('Personnages/Awa.md').readAsStringSync(), 'Awa');
    expect(await corbeille.lister(), isEmpty);
  });

  test('restaurer sur une place prise : suffixe (2)', () async {
    final ElementCorbeille e = (await corbeille.jeter(
      'Personnages/Awa.md',
      titre: 'Awa',
    )).valeurOuNull!;
    fichier('Personnages/Awa.md').writeAsStringSync('autre');
    expect(
      (await corbeille.restaurer(e.id)).valeurOuNull,
      'Personnages/Awa (2).md',
    );
  });

  test('purge : seuls les éléments de plus de 30 jours sont effacés', () async {
    final DateTime maintenant = DateTime(2026, 12, 2);
    await corbeille.jeter(
      'Personnages/Awa.md',
      titre: 'Awa',
      maintenant: maintenant.subtract(const Duration(days: 31)),
    );
    fichier('Lieux/Niani.md')
      ..createSync(recursive: true)
      ..writeAsStringSync('Niani');
    await corbeille.jeter(
      'Lieux/Niani.md',
      titre: 'Niani',
      maintenant: maintenant.subtract(const Duration(days: 2)),
    );
    expect(await corbeille.purger(maintenant: maintenant), 1);
    expect((await corbeille.lister()).single.titre, 'Niani');
  });

  test('vider efface tout', () async {
    await corbeille.jeter('Personnages/Awa.md', titre: 'Awa');
    expect((await corbeille.vider()).estSucces, isTrue);
    expect(await corbeille.lister(), isEmpty);
  });

  test('la corbeille n’entre ni dans les archives ni dans les sauvegardes', () {
    expect(ArchiveCoffre.estExclu('.univers/corbeille/1-0/Awa.md'), isTrue);
    expect(ArchiveCoffre.estExclu('.univers/config.json'), isFalse);
  });

  test(
    'EntiteService : supprimer met à la corbeille, restaurer réindexe',
    () async {
      final IndexCoffre index = IndexCoffre.memoire();
      addTearDown(index.close);
      final RegistreTypes registre = RegistreTypes.natif();
      final EntiteService service = EntiteService(
        depot: EntiteRepository(coffre.path),
        indexeur: IndexeurFiches(index, registre),
      );
      final Entite f = (await service.creer(
        type: registre.type('lieu')!,
        titre: 'Kangaba',
      )).valeurOuNull!;
      final ElementCorbeille e = (await service.supprimer(f)).valeurOuNull!;
      expect(fichier(f.chemin!).existsSync(), isFalse);
      expect(await index.customSelect('SELECT id FROM entites').get(), isEmpty);
      final Entite revenue = (await service.restaurer(e.id)).valeurOuNull!;
      expect(revenue.chemin, f.chemin);
      expect(revenue.id, f.id);
      expect(
        (await index.customSelect('SELECT id FROM entites').get()).length,
        1,
      );
    },
  );
}
