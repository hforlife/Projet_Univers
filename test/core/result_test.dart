import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';

void main() {
  const EchecValidation echecTitre = EchecValidation(
    message: 'Titre vide',
    champ: 'titre',
  );

  group('Result', () {
    test('Succes expose sa valeur', () {
      const Result<int> resultat = Succes<int>(42);
      expect(resultat.estSucces, isTrue);
      expect(resultat.estEchec, isFalse);
      expect(resultat.valeurOuNull, 42);
      expect(resultat.failureOuNull, isNull);
    });

    test('Echec expose sa failure', () {
      const Result<int> resultat = Echec<int>(echecTitre);
      expect(resultat.estEchec, isTrue);
      expect(resultat.valeurOuNull, isNull);
      expect(resultat.failureOuNull, same(echecTitre));
    });

    test('le pattern matching est exhaustif', () {
      String decrire(Result<int> r) => switch (r) {
        Succes<int>(:final int valeur) => 'ok $valeur',
        Echec<int>(:final Failure failure) => 'ko ${failure.message}',
      };
      expect(decrire(const Succes<int>(1)), 'ok 1');
      expect(decrire(const Echec<int>(echecTitre)), 'ko Titre vide');
    });

    test('map transforme un succès et propage un échec', () {
      expect(
        const Succes<int>(2).map((int v) => v * 10),
        const Succes<int>(20),
      );
      final Result<int> echec = const Echec<int>(
        echecTitre,
      ).map((int v) => v * 10);
      expect(echec.failureOuNull, same(echecTitre));
    });

    test("flatMap enchaîne et s'arrête au premier échec", () {
      Result<int> moitie(int v) => v.isEven
          ? Succes<int>(v ~/ 2)
          : const Echec<int>(EchecValidation(message: 'impair'));

      expect(const Succes<int>(8).flatMap(moitie), const Succes<int>(4));
      final Result<int> r = const Succes<int>(
        8,
      ).flatMap(moitie).flatMap(moitie).flatMap(moitie).flatMap(moitie);
      expect(r.failureOuNull?.message, 'impair');
    });

    test('flatMapAsync enchaîne des opérations asynchrones', () async {
      final Result<String> r = await const Succes<int>(3).flatMapAsync(
        (int v) async => Succes<String>('v$v'),
      );
      expect(r, const Succes<String>('v3'));
    });

    test('quand réduit les deux cas', () {
      int longueur(Result<String> r) => r.quand(
        succes: (String v) => v.length,
        echec: (Failure f) => -1,
      );
      expect(longueur(const Succes<String>('abc')), 3);
      expect(longueur(const Echec<String>(echecTitre)), -1);
    });

    test("capturer convertit l'exception sans la perdre", () async {
      final StateError erreur = StateError('disque plein');
      final Result<int> r = await Result.capturer<int>(
        () async => throw erreur,
        versFailure: (Object e, StackTrace pile) => EchecFichier(
          message: 'Écriture impossible',
          chemin: '/coffre/fiche.md',
          cause: e,
          pileAppels: pile,
        ),
      );
      final Failure? failure = r.failureOuNull;
      expect(failure, isA<EchecFichier>());
      expect(failure?.cause, same(erreur));
      expect(failure?.pileAppels, isNotNull);
    });

    test('capturer renvoie un succès quand tout va bien', () async {
      final Result<int> r = await Result.capturer<int>(
        () async => 7,
        versFailure: (Object e, StackTrace p) =>
            EchecInattendu(message: 'x', cause: e),
      );
      expect(r, const Succes<int>(7));
    });

    test('capturerSync fonctionne aussi en synchrone', () {
      final Result<int> r = Result.capturerSync<int>(
        () => int.parse('pas un nombre'),
        versFailure: (Object e, StackTrace p) =>
            EchecFormat(message: 'Nombre invalide', cause: e),
      );
      expect(r.failureOuNull, isA<EchecFormat>());
      expect(r.failureOuNull?.cause, isA<FormatException>());
    });

    test('succesVide est un succès', () {
      expect(succesVide.estSucces, isTrue);
    });
  });

  group('Failure', () {
    test('nature et toString sont lisibles', () {
      const EchecFichier echec = EchecFichier(
        message: 'Lecture impossible',
        chemin: 'Lieux/Ile.md',
        cause: 'EACCES',
      );
      expect(echec.nature, 'EchecFichier');
      expect(
        echec.toString(),
        'EchecFichier : Lecture impossible (cause : EACCES)',
      );
    });

    test('chaque sous-type a une nature distincte', () {
      final List<Failure> echecs = <Failure>[
        const EchecFichier(message: 'm', chemin: 'c'),
        const EchecIndex(message: 'm'),
        const EchecFormat(message: 'm'),
        const EchecValidation(message: 'm'),
        const EchecPreferences(message: 'm', cle: 'k'),
        const EchecInattendu(message: 'm'),
      ];
      expect(echecs.map((Failure f) => f.nature).toSet(), hasLength(6));
    });
  });
}
