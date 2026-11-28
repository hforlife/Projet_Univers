import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/features/coffres/application/surveillance_coffre.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:watcher/watcher.dart';

void main() {
  late Directory coffre;
  late IndexCoffre index;
  late EntiteService service;

  setUp(() {
    coffre = Directory.systemTemp.createTempSync('surveillance_');
    index = IndexCoffre.memoire();
    service = EntiteService(
      depot: EntiteRepository(coffre.path),
      indexeur: IndexeurFiches(index, RegistreTypes.natif()),
    );
  });
  tearDown(() async {
    await index.close();
    coffre.deleteSync(recursive: true);
  });

  String absolu(String rel) =>
      p.joinAll(<String>[coffre.path, ...rel.split('/')]);

  void ecrire(String rel, String texte) {
    File(absolu(rel))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(texte);
  }

  Future<Map<String, String>> titres() async => <String, String>{
    for (final EntiteIndexee e in await index.select(index.entites).get())
      e.chemin: e.titre,
  };

  group('Regroupement des événements', () {
    test('notes visibles seulement, un lot après le calme', () {
      fakeAsync((FakeAsync temps) {
        final StreamController<WatchEvent> evenements =
            StreamController<WatchEvent>();
        final SurveillanceCoffre s = SurveillanceCoffre(
          racine: coffre.path,
          fabrique: (String _) => evenements.stream,
        )..demarrer();
        final List<LotChangements> lots = <LotChangements>[];
        s.changements.listen(lots.add);

        void evt(ChangeType t, String rel) =>
            evenements.add(WatchEvent(t, absolu(rel)));
        evt(ChangeType.ADD, 'Lieux/Niani.md');
        evt(ChangeType.MODIFY, '.univers/index.sqlite');
        evt(ChangeType.MODIFY, '.obsidian/workspace.json');
        evt(ChangeType.ADD, 'Lieux/.ecriture-01ABC.tmp');
        evt(ChangeType.ADD, 'Medias/carte.png');
        temps.elapse(const Duration(milliseconds: 300));
        evt(ChangeType.MODIFY, 'Lieux/Niani.md');
        evt(ChangeType.REMOVE, 'Notes/Vieille.MD');
        evt(ChangeType.MODIFY, 'Toiles/Alliances.canvas');
        evt(ChangeType.MODIFY, 'Toiles/Alliances.canvas.bak');
        temps.elapse(const Duration(milliseconds: 300));
        expect(lots, isEmpty, reason: 'des fichiers bougent encore');
        temps.elapse(const Duration(milliseconds: 200));
        expect(lots, hasLength(1));
        expect(lots.single.chemins, <String>{
          'Lieux/Niani.md',
          'Notes/Vieille.MD',
          'Toiles/Alliances.canvas',
        });
        expect(lots.single.complet, isFalse);

        // Beaucoup de fichiers d'un coup : resynchronisation complète.
        for (int i = 0; i < 301; i++) {
          evt(ChangeType.ADD, 'Notes/n$i.md');
        }
        temps.elapse(const Duration(seconds: 1));
        expect(lots.last.complet, isTrue);
        unawaited(s.fermer());
        temps.flushMicrotasks();
      });
    });
  });

  group('Réindexation par chemins', () {
    test('ajout, modification, sans id, suppression', () async {
      ecrire('Lieux/Niani.md', '---\nid: N1\ntitre: Niani\n---\nCapitale.\n');
      ecrire('Notes/Libre.md', 'Note Obsidian sans id.\n');
      BilanSynchronisation b = (await service.synchroniserChemins(<String>[
        'Lieux/Niani.md',
        'Notes/Libre.md',
      ])).valeurOuNull!;
      expect(b.indexees, 1);
      expect(b.sansIdentifiant, 1);
      expect(await titres(), <String, String>{'Lieux/Niani.md': 'Niani'});

      // Même contenu : rien à faire (cas des écritures de l'appli).
      b = (await service.synchroniserChemins(<String>['Lieux/Niani.md']))
          .valeurOuNull!;
      expect(b.inchangees, 1);

      ecrire('Lieux/Niani.md', '---\nid: N1\ntitre: Niani la grande\n---\n');
      b = (await service.synchroniserChemins(<String>['Lieux/Niani.md']))
          .valeurOuNull!;
      expect(b.indexees, 1);
      expect((await titres())['Lieux/Niani.md'], 'Niani la grande');

      // En-tête cassé pendant une saisie : la dernière version reste.
      ecrire('Lieux/Niani.md', '---\nid: N1\ntitre: [oups\n---\n');
      b = (await service.synchroniserChemins(<String>['Lieux/Niani.md']))
          .valeurOuNull!;
      expect(b.illisibles, 1);
      expect((await titres())['Lieux/Niani.md'], 'Niani la grande');

      File(absolu('Lieux/Niani.md')).deleteSync();
      b = (await service.synchroniserChemins(<String>['Lieux/Niani.md']))
          .valeurOuNull!;
      expect(b.retirees, 1);
      expect(await titres(), isEmpty);
    });

    test(
      'un lien cassé est réparé quand la cible arrive de l’extérieur',
      () async {
        ecrire('A.md', '---\nid: A\n---\nVoir [[Lieux/Kirina]].\n');
        await service.synchroniserChemins(<String>['A.md']);
        LienIndexe lien = (await index.select(index.liens).get()).single;
        expect(lien.cibleId, isNull);

        ecrire('Lieux/Kirina.md', '---\nid: K\n---\n');
        await service.synchroniserChemins(<String>['Lieux/Kirina.md']);
        lien = (await index.select(index.liens).get()).single;
        expect(lien.cibleId, 'K');
      },
    );

    test('reconstruction complète de l’index', () async {
      ecrire('A.md', '---\nid: A\ntags: [x]\n---\n[[B]]\n');
      ecrire('B.md', '---\nid: B\n---\n');
      await service.synchroniser();
      // Index faussé à la main : une fiche fantôme.
      await index
          .into(index.entites)
          .insert(
            EntitesCompanion.insert(
              id: 'fantome',
              type: 'note',
              titre: 'Fantôme',
              chemin: 'Fantome.md',
              creeLe: DateTime.utc(2020),
              modifieLe: DateTime.utc(2020),
              hashContenu: 'x',
            ),
          );
      final BilanSynchronisation b =
          (await service.reconstruireIndex()).valeurOuNull!;
      expect(b.indexees, 2);
      expect((await titres()).keys.toSet(), <String>{'A.md', 'B.md'});
      expect((await index.select(index.liens).get()).single.cibleId, 'B');
      expect((await index.select(index.tags).get()).single.chemin, 'x');
    });
  });

  test('VRAIE surveillance : une note écrite par un autre éditeur est '
      'indexée', () async {
    final SurveillanceCoffre s = SurveillanceCoffre(
      racine: coffre.path,
      delai: const Duration(milliseconds: 200),
    );
    addTearDown(s.fermer);
    final StreamSubscription<LotChangements> ab = s.changements.listen(
      (LotChangements lot) =>
          unawaited(service.synchroniserChemins(lot.chemins)),
    );
    addTearDown(ab.cancel);
    s.demarrer();
    // Laisser le système installer la surveillance.
    await Future<void>.delayed(const Duration(milliseconds: 500));

    Future<void> attendre(bool Function(Map<String, String>) condition) async {
      final Stopwatch chrono = Stopwatch()..start();
      while (!condition(await titres())) {
        if (chrono.elapsed > const Duration(seconds: 10)) {
          fail('index pas mis à jour : ${await titres()}');
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }

    ecrire('Lieux/Niani.md', '---\nid: N1\ntitre: Niani\n---\n');
    await attendre((Map<String, String> t) => t['Lieux/Niani.md'] == 'Niani');
    ecrire('Lieux/Niani.md', '---\nid: N1\ntitre: Niani II\n---\n');
    await attendre(
      (Map<String, String> t) => t['Lieux/Niani.md'] == 'Niani II',
    );
    File(absolu('Lieux/Niani.md')).deleteSync();
    await attendre((Map<String, String> t) => t.isEmpty);
  });
}
