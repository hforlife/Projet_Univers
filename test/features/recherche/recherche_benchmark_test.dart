@Tags(<String>['mesure'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/recherche/data/recherche_repository.dart';
import 'package:projet_univers/features/recherche/domain/resultat_recherche.dart';

import '../../../tool/generer_coffre.dart';

/// Critère de réception du lot 4 : une recherche répond en moins de
/// 100 ms sur un coffre de 2 000 fiches.
///
/// L'index est un VRAI fichier SQLite ouvert comme dans l'appli (isolate
/// dédié) : la mesure comprend l'aller-retour vers cet isolate.
void main() {
  late Directory coffre;
  late IndexCoffre index;
  late RechercheRepository recherche;
  late List<String> titres;

  setUpAll(() async {
    coffre = Directory.systemTemp.createTempSync('benchmark_');
    titres = genererCoffre(coffre);
    index = IndexCoffre.fichier(File(p.join(coffre.path, 'index.sqlite')));
    final Stopwatch chrono = Stopwatch()..start();
    final BilanSynchronisation bilan = await IndexeurFiches(
      index,
      RegistreTypes.natif(),
    ).synchroniser(EntiteRepository(coffre.path));
    // ignore: avoid_print — mesure affichée dans le rapport de test.
    print(
      'MESURE indexation de ${bilan.indexees} fiches : '
      '${chrono.elapsedMilliseconds} ms',
    );
    expect(bilan.indexees, 2000);
    recherche = RechercheRepository(index);
    // Préchauffage (première requête : compilation de la requête).
    await recherche.rechercher('royaume');
  });

  tearDownAll(() async {
    await index.close();
    coffre.deleteSync(recursive: true);
  });

  test('chaque recherche répond en moins de 100 ms', () async {
    final List<String> saisies = <String>[
      'royaume',
      'roi',
      'bataille kirina',
      'epopee', // sans accent : trouve « épopée »
      'griot forgeron masque',
      'ka',
      titres[1234].split(' ').first,
      titres[42],
      'mémoire ancêtre',
      'xyzintrouvable',
      'trahison prophétie',
      'b',
    ];
    final List<int> durees = <int>[];
    for (final String s in saisies) {
      final Stopwatch chrono = Stopwatch()..start();
      final List<ResultatRecherche> r = await recherche.rechercher(s);
      chrono.stop();
      durees.add(chrono.elapsedMicroseconds);
      // ignore: avoid_print — mesure affichée dans le rapport de test.
      print(
        'MESURE « $s » : ${r.length} résultats en '
        '${(chrono.elapsedMicroseconds / 1000).toStringAsFixed(1)} ms',
      );
      expect(chrono.elapsedMilliseconds, lessThan(100), reason: s);
    }
    durees.sort();
    // ignore: avoid_print — mesure affichée dans le rapport de test.
    print(
      'MESURE médiane ${(durees[durees.length ~/ 2] / 1000).toStringAsFixed(1)}'
      ' ms, max ${(durees.last / 1000).toStringAsFixed(1)} ms',
    );
  });

  test('pertinence : le titre exact arrive en tête', () async {
    final List<ResultatRecherche> r = await recherche.rechercher(titres[42]);
    expect(r.first.titre, titres[42]);
    expect(Surlignage.nettoyer(r.first.titreSurligne), titres[42]);
    expect(r.first.titreSurligne, contains(Surlignage.debut));
  });

  test('extraits surlignés dans le texte', () async {
    final List<ResultatRecherche> r = await recherche.rechercher('caravane');
    expect(r, isNotEmpty);
    for (final ResultatRecherche e in r.take(10)) {
      expect(e.extrait.toLowerCase(), contains('${Surlignage.debut}caravane'));
    }
  });

  test('accents ignorés, limite respectée', () async {
    final List<ResultatRecherche> avec = await recherche.rechercher('épopée');
    final List<ResultatRecherche> sans = await recherche.rechercher('epopee');
    expect(
      sans.map((ResultatRecherche e) => e.id),
      avec.map((ResultatRecherche e) => e.id),
    );
    expect(await recherche.rechercher('roi', limite: 5), hasLength(5));
  });

  test('la saisie ne peut pas casser la requête', () async {
    for (final String s in <String>[
      '"',
      '***',
      'AND OR NOT',
      'NEAR(a b)',
      'titre:roi',
      "l'or",
      '(((',
    ]) {
      await expectLater(recherche.rechercher(s), completes, reason: s);
    }
    expect(await recherche.rechercher('   '), isEmpty);
  });

  test('intégré au service : le générateur donne un coffre valide', () {
    // Les fiches générées se lisent avec le sérialiseur de l'appli.
    final EntiteService service = EntiteService(
      depot: EntiteRepository(coffre.path),
      indexeur: IndexeurFiches(index, RegistreTypes.natif()),
    );
    expect(service.depot.listerFiches(), hasLength(2000));
  });
}
