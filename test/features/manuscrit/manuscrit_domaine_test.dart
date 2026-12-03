import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/manuscrit/data/manuscrit_repository.dart';
import 'package:projet_univers/features/manuscrit/domain/comparaison_mots.dart';
import 'package:projet_univers/features/manuscrit/domain/journal_ecriture.dart';
import 'package:projet_univers/features/manuscrit/domain/statut_chapitre.dart';
import 'package:projet_univers/features/manuscrit/domain/version_chapitre.dart';

Entite _chapitre(String corps, {Map<String, Object?> plus = const {}}) =>
    Entite(
      donnees: <String, Object?>{
        'id': '01JCHAP',
        'type': 'chapitre',
        'titre': 'Un',
        ...plus,
      },
      corps: corps,
      chemin: 'Chapitres/Un.md',
    );

void main() {
  group('statut et objectif', () {
    test('statut lu, accents tolérés, brouillon par défaut', () {
      expect(StatutChapitre.de(_chapitre('')), StatutChapitre.brouillon);
      expect(
        StatutChapitre.de(
          _chapitre('', plus: <String, Object?>{'statut': 'relu'}),
        ),
        StatutChapitre.relu,
      );
      expect(StatutChapitre.depuisTexte('Terminé'), StatutChapitre.termine);
      expect(StatutChapitre.depuisTexte('idée'), StatutChapitre.idee);
      expect(StatutChapitre.depuisTexte('vivant'), isNull);
    });

    test('objectif : entier positif, sinon rien', () {
      expect(objectifChapitre(_chapitre('', plus: {'objectif': 3000})), 3000);
      expect(objectifChapitre(_chapitre('', plus: {'objectif': '2500'})), 2500);
      expect(objectifChapitre(_chapitre('', plus: {'objectif': 0})), isNull);
      expect(objectifChapitre(_chapitre('', plus: {'objectif': 'x'})), isNull);
    });
  });

  group('journal d’écriture', () {
    final DateTime lundi = DateTime(2026, 11, 30, 10);
    final DateTime mardi = DateTime(2026, 12, 1, 9);
    final DateTime mercredi = DateTime(2026, 12, 2, 22);
    final DateTime jeudi = DateTime(2026, 12, 3, 8);

    test('le premier passage pose le départ sans rien compter', () {
      final JournalEcriture j = const JournalEcriture().synchroniser(
        <String, int>{'a.md': 50000},
        lundi,
      );
      expect(j.initialise, isTrue);
      expect(j.motsDuJour(lundi), 0);
      expect(j.total, 50000);
    });

    test('mots par jour, coupes, série, moyenne', () {
      JournalEcriture j = const JournalEcriture().synchroniser(<String, int>{
        'a.md': 100,
      }, lundi);
      j = j
          .chapitre('a.md', avant: 100, apres: 400, date: lundi)
          .chapitre('a.md', avant: 400, apres: 600, date: lundi);
      expect(j.motsDuJour(lundi), 500);
      // Mardi : on coupe plus qu'on écrit → zéro, pas négatif.
      j = j.chapitre('a.md', avant: 600, apres: 450, date: mardi);
      expect(j.motsDuJour(mardi), 0);
      // Mercredi : un nouveau chapitre (inconnu, 0 avant).
      j = j.chapitre('b.md', avant: 0, apres: 300, date: mercredi);
      expect(j.motsDuJour(mercredi), 300);
      expect(j.total, 750);
      // Série jusqu'à hier (jeudi pas encore écrit) : mercredi seul,
      // mardi n'a rien donné.
      expect(j.serie(jeudi), 1);
      expect(j.serie(mercredi), 1);
      // Avec un objectif de 400 : mercredi ne compte pas.
      expect(j.serie(mercredi, objectif: 400), 0);
      expect(j.moyenne(jeudi, 7), 400);
      final List<MotsDuJour> sept = j.derniersJours(jeudi, 4);
      expect(sept.map((MotsDuJour m) => m.mots), <int>[500, 0, 300, 0]);
      expect(sept.first.jour, DateTime(2026, 11, 30));
    });

    test('renommage : pas de mots comptés deux fois', () {
      JournalEcriture j = const JournalEcriture().synchroniser(<String, int>{
        'a.md': 100,
      }, lundi);
      j = j.chapitre(
        'b.md',
        ancienChemin: 'a.md',
        avant: 100,
        apres: 110,
        date: lundi,
      );
      expect(j.motsDuJour(lundi), 10);
      expect(j.mots.keys, <String>['b.md']);
      // Synchronisation : même total, rien de compté.
      j = j.synchroniser(<String, int>{'b.md': 110}, mardi);
      expect(j.motsDuJour(mardi), 0);
      // Écrit dans Obsidian : compté à la synchronisation.
      j = j.synchroniser(<String, int>{'b.md': 160}, mardi);
      expect(j.motsDuJour(mardi), 50);
    });

    test('JSON aller-retour', () {
      final JournalEcriture j = const JournalEcriture()
          .synchroniser(<String, int>{'a.md': 10}, lundi)
          .chapitre('a.md', avant: 10, apres: 40, date: mardi);
      expect(JournalEcriture.depuisJson(j.versJson()), j);
      const ReglagesManuscrit r = ReglagesManuscrit(
        titre: 'Kirina',
        auteur: 'Awa',
        objectifJour: 500,
        objectifTome: 80000,
      );
      expect(ReglagesManuscrit.depuisJson(r.versJson()), r);
    });
  });

  group('comparaison mot à mot', () {
    String rendu(List<Morceau> m) => m
        .map(
          (Morceau x) => switch (x.type) {
            TypeMorceau.egal => x.texte,
            TypeMorceau.ajoute => '{+${x.texte}+}',
            TypeMorceau.retire => '[-${x.texte}-]',
          },
        )
        .join();

    test('un mot changé au milieu d’une phrase', () {
      final List<Morceau> m = ComparaisonMots.comparer(
        'Le griot chante la geste.\nSecond paragraphe.\n',
        'Le griot raconte la geste.\nSecond paragraphe.\n',
      );
      expect(
        rendu(m),
        'Le griot [-chante-]{+raconte+} la geste.\nSecond paragraphe.\n',
      );
      expect(ComparaisonMots.bilan(m), (ajoutes: 1, retires: 1));
    });

    test('mots voisins changés : un seul bloc lisible', () {
      final List<Morceau> m = ComparaisonMots.comparer(
        'le chat noir dort',
        'le chien blanc dort',
      );
      expect(rendu(m), 'le [-chat noir-]{+chien blanc+} dort');
    });

    test('paragraphe ajouté, paragraphe retiré, textes vides', () {
      expect(
        rendu(ComparaisonMots.comparer('A.\nB.\n', 'A.\nNouveau.\nB.\n')),
        'A.\n{+Nouveau.\n+}B.\n',
      );
      expect(
        rendu(ComparaisonMots.comparer('A.\nB.\n', 'B.\n')),
        '[-A.\n-]B.\n',
      );
      expect(ComparaisonMots.comparer('', ''), isEmpty);
      expect(rendu(ComparaisonMots.comparer('', 'tout')), '{+tout+}');
    });

    test('recomposer : avant = égal + retiré, après = égal + ajouté', () {
      final String a = List<String>.generate(
        800,
        (int i) => 'mot$i${i % 37 == 0 ? '\n' : ' '}',
      ).join();
      final String b = a
          .replaceAll('mot12 ', 'MOT ')
          .replaceAll('mot400', 'autre chose')
          .replaceAll('mot799', '');
      final List<Morceau> m = ComparaisonMots.comparer(a, b);
      String garder(TypeMorceau sauf) => m
          .where((Morceau x) => x.type != sauf)
          .map((Morceau x) => x.texte)
          .join();
      expect(garder(TypeMorceau.ajoute), a);
      expect(garder(TypeMorceau.retire), b);
    });

    test('textes sans rapport : le calcul reste borné', () {
      final String a = List<String>.generate(6000, (int i) => 'a$i').join(' ');
      final String b = List<String>.generate(6000, (int i) => 'b$i').join(' ');
      final Stopwatch s = Stopwatch()..start();
      final List<Morceau> m = ComparaisonMots.comparer(a, b);
      expect(s.elapsed, lessThan(const Duration(seconds: 5)));
      expect(m.map((Morceau x) => x.type).toSet(), <TypeMorceau>{
        TypeMorceau.retire,
        TypeMorceau.ajoute,
      });
    });
  });

  group('dépôt du manuscrit', () {
    late Directory racine;
    late ManuscritRepository depot;
    setUp(() {
      racine = Directory.systemTemp.createTempSync('manuscrit_');
      depot = ManuscritRepository(racine.path);
    });
    tearDown(() => racine.deleteSync(recursive: true));

    test('réglages et journal : lus vides, enregistrés, relus', () async {
      final EtatManuscrit vide = (await depot.lire()).valeurOuNull!;
      expect(vide.reglages, const ReglagesManuscrit());
      await depot.enregistrerReglages(
        const ReglagesManuscrit(titre: 'Kirina', objectifJour: 300),
      );
      await depot.synchroniser(<String, int>{'Chapitres/Un.md': 10});
      final EtatManuscrit relu = (await depot.lire()).valeurOuNull!;
      expect(relu.reglages.titre, 'Kirina');
      expect(relu.journal.total, 10);
      expect(File(depot.cheminManuscrit).existsSync(), isTrue);
    });

    test('enregistrements rapprochés : aucun mot perdu', () async {
      await depot.synchroniser(<String, int>{'Chapitres/Un.md': 0});
      final DateTime d = DateTime(2026, 12, 3, 10);
      await Future.wait(<Future<void>>[
        for (int i = 0; i < 10; i++)
          depot.chapitreEnregistre(
            chapitre: _chapitre(List<String>.filled(i + 1, 'mot').join(' ')),
            avant: List<String>.filled(i, 'mot').join(' '),
            date: d,
          ),
      ]);
      final EtatManuscrit e = (await depot.lire()).valeurOuNull!;
      expect(e.journal.mots['Chapitres/Un.md'], 10);
    });

    test('instantanés automatiques : au plus un par quart d’heure', () async {
      final DateTime t0 = DateTime(2026, 12, 3, 10);
      final Entite c = _chapitre('Version deux.');
      await depot.chapitreEnregistre(
        chapitre: c,
        avant: 'Version un.',
        date: t0,
      );
      await depot.chapitreEnregistre(
        chapitre: _chapitre('Version trois.'),
        avant: 'Version deux.',
        date: t0.add(const Duration(minutes: 5)),
      );
      final String cle = ManuscritRepository.cleChapitre(c);
      expect(cle, '01JCHAP');
      List<VersionChapitre> l = (await depot.versions(cle)).valeurOuNull!;
      expect(l, hasLength(1));
      expect(
        (await depot.lireVersion(cle, l.single.id)).valeurOuNull,
        'Version un.',
      );
      expect(l.single.auto, isTrue);
      await depot.chapitreEnregistre(
        chapitre: _chapitre('Version quatre.'),
        avant: 'Version trois.',
        date: t0.add(const Duration(minutes: 20)),
      );
      l = (await depot.versions(cle)).valeurOuNull!;
      expect(l, hasLength(2));
      expect(l.first.date, t0.add(const Duration(minutes: 20)));
    });

    test(
      'instantané nommé, renommage, suppression, limite des autos',
      () async {
        const String cle = 'chap';
        final VersionChapitre v = (await depot.creerVersion(
          cle,
          'Texte gardé.',
          libelle: '  Avant la réécriture ',
        )).valeurOuNull!;
        expect(v.libelle, 'Avant la réécriture');
        expect(v.mots, 2);
        final DateTime t0 = DateTime(2026);
        for (int i = 0; i < ManuscritRepository.autosGardes + 5; i++) {
          await depot.creerVersion(
            cle,
            'auto $i',
            auto: true,
            date: t0.add(Duration(minutes: i)),
          );
        }
        List<VersionChapitre> l = (await depot.versions(cle)).valeurOuNull!;
        expect(l.where((VersionChapitre x) => x.auto), hasLength(40));
        // Le nommé reste, même s'il est le plus ancien.
        expect(l.any((VersionChapitre x) => x.id == v.id), isTrue);
        await depot.renommerVersion(cle, l.first.id, 'Fin');
        l = (await depot.versions(cle)).valeurOuNull!;
        expect(l.first.libelle, 'Fin');
        expect(l.first.auto, isFalse);
        await depot.supprimerVersion(cle, v.id);
        l = (await depot.versions(cle)).valeurOuNull!;
        expect(l.any((VersionChapitre x) => x.id == v.id), isFalse);
      },
    );

    test('clé d’un chapitre sans identifiant : son chemin', () {
      const Entite e = Entite(
        donnees: <String, Object?>{},
        chemin: 'Chapitres/Le début.md',
      );
      expect(ManuscritRepository.cleChapitre(e), 'chemin_Chapitres_Le_début');
    });
  });
}
