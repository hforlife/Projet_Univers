// Le critère du lot 3 (500 fiches) est l'exactitude, pas la durée :
// 2 minutes par test pour les machines chargées.
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/renommage_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/data/serialiseur_fiche.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';

/// Panne simulée : la n-ième opération du type choisi échoue.
class EcrivainEnPanne implements EcrivainFichiers {
  new({this.panneEcriture, this.panneRenommage, this.panneVers});

  final int? panneEcriture;
  final int? panneRenommage;

  /// Échoue au renommage vers un fichier de ce nom.
  final String? panneVers;
  int _ecritures = 0;
  int _renommages = 0;
  static const EcrivainFichiersSysteme _vrai = EcrivainFichiersSysteme();

  @override
  Future<void> ecrire(String chemin, String texte) {
    if (++_ecritures == panneEcriture) {
      throw const FileSystemException('Disque plein (simulé)');
    }
    return _vrai.ecrire(chemin, texte);
  }

  @override
  Future<void> renommer(String source, String cible) {
    if (++_renommages == panneRenommage ||
        (panneVers != null && p.basename(cible) == panneVers)) {
      throw const FileSystemException('Fichier verrouillé (simulé)');
    }
    return _vrai.renommer(source, cible);
  }

  @override
  Future<void> supprimer(String chemin) => _vrai.supprimer(chemin);
}

const String ancienTitre = 'Soundiata Keïta';
const String nouveauTitre = 'Mansa Soundiata';
const String cheminCible = 'Personnages/Soundiata Keïta.md';

/// Génère un coffre de [nombre] fiches qui citent la fiche cible sous
/// toutes les formes. Renvoie le nombre de liens qui DOIVENT être
/// réécrits.
int genererCoffre(Directory racine, int nombre) {
  void ecrire(String relatif, String texte) =>
      File(p.joinAll(<String>[racine.path, ...p.posix.split(relatif)]))
        ..createSync(recursive: true)
        ..writeAsStringSync(texte);

  ecrire(
    cheminCible,
    '---\n'
    'id: 01JD3Q8Z5K7M2N4P6R8T0V2X00\n'
    'type: personnage\n'
    'titre: $ancienTitre\n'
    'alias: [Mari Djata]\n'
    '---\n'
    'Fondateur. Voir aussi [[$ancienTitre#Enfance]] (lien vers soi).\n',
  );
  int attendus = 1; // Le lien de la fiche vers elle-même.

  for (int i = 0; i < nombre; i++) {
    final String id = '01JD3Q8Z5K7M2N4P6R8T${i.toString().padLeft(6, '0')}';
    final StringBuffer yaml = StringBuffer()
      ..writeln('id: $id')
      ..writeln('type: note')
      ..writeln('titre: Fiche $i');
    final StringBuffer corps = StringBuffer('Fiche numéro $i.\n');
    if (i.isEven) {
      corps.writeln('Il sert [[$ancienTitre]].');
      attendus++;
    }
    if (i % 3 == 0) {
      corps.writeln('Écrit en minuscules : [[soundiata keïta|le roi]].');
      attendus++;
    }
    if (i % 5 == 0) {
      corps.writeln('Section : [[$ancienTitre#Bataille de Kirina]].');
      attendus++;
    }
    if (i % 7 == 0) {
      // Via l'alias : NE DOIT PAS changer.
      corps.writeln('Par son surnom : [[Mari Djata]].');
    }
    if (i % 11 == 0) {
      yaml.writeln('chef: "[[$ancienTitre]]"');
      attendus++;
    }
    if (i % 13 == 0) {
      yaml
        ..writeln('relations:')
        ..writeln('  - { type: membre_de, cible: "[[$ancienTitre]]" }');
      attendus++;
    }
    if (i % 17 == 0) {
      // Dans du code : NE DOIT PAS changer.
      corps.writeln('```\n[[$ancienTitre]]\n```');
    }
    corps.writeln('Suivante : [[Fiche ${i + 1}]].');
    ecrire('Notes/Fiche $i.md', '---\n$yaml---\n$corps');
  }
  return attendus;
}

void main() {
  late Directory coffre;
  late IndexCoffre index;
  late EntiteRepository depot;
  late IndexeurFiches indexeur;
  late EntiteService fiches;

  setUp(() {
    coffre = Directory.systemTemp.createTempSync('renommage_');
    index = IndexCoffre.memoire();
    depot = EntiteRepository(coffre.path);
    indexeur = IndexeurFiches(index, RegistreTypes.natif());
    fiches = EntiteService(depot: depot, indexeur: indexeur);
  });
  tearDown(() async {
    await index.close();
    coffre.deleteSync(recursive: true);
  });

  Map<String, String> instantane() => <String, String>{
    for (final String c in depot.listerFiches())
      c: File(depot.absolu(c)).readAsStringSync(),
  };

  List<String> temporairesRestants() => <String>[
    for (final FileSystemEntity e in coffre.listSync(recursive: true))
      if (p.basename(e.path).startsWith('.ecriture-')) e.path,
  ];

  group('Critère de réception du lot 3 : renommage sur 500 fiches', () {
    test('100 % des liens mis à jour, aucun fichier corrompu', () async {
      final int attendus = genererCoffre(coffre, 500);
      await fiches.synchroniser();
      final Map<String, String> avant = instantane();
      final Entite cible = (await fiches.lire(cheminCible)).valeurOuNull!;

      final Stopwatch chrono = Stopwatch()..start();
      final Result<ResultatRenommage> r = await RenommageService(
        depot: depot,
        indexeur: indexeur,
      ).renommer(cible, nouveauTitre);
      chrono.stop();
      // ignore: avoid_print — mesure affichée dans le rapport de test.
      print('MESURE renommage 500 fiches : ${chrono.elapsedMilliseconds} ms');

      final ResultatRenommage res = r.valeurOuNull!;
      expect(res.liensReecrits, attendus);
      expect(res.fiche.chemin, 'Personnages/$nouveauTitre.md');
      expect(res.fiche.titre, nouveauTitre);
      expect(res.fiche.alias, <String>['Mari Djata']);

      final Map<String, String> apres = instantane();
      expect(apres.containsKey(cheminCible), isFalse);
      expect(apres.length, avant.length);
      expect(temporairesRestants(), isEmpty);

      int liensNouveaux = 0;
      for (final MapEntry<String, String> f in apres.entries) {
        // 1. Chaque fichier se relit (YAML valide).
        expect(
          SerialiseurFiche.lire(f.value, chemin: f.key).estSucces,
          isTrue,
          reason: f.key,
        );
        // 2. Plus aucun lien vers l'ancien nom (hors code et alias).
        for (final LienTrouve l in Wikilien.extraire(f.value)) {
          expect(
            Wikilien.normaliser(l.cible),
            isNot(Wikilien.normaliser(ancienTitre)),
            reason: '${f.key} : $l',
          );
          if (l.cible == nouveauTitre) liensNouveaux++;
        }
        // 3. Rien d'autre n'a changé : remettre l'ancien nom redonne le
        //    fichier d'origine, octet pour octet.
        final String origine =
            avant[f.key == 'Personnages/$nouveauTitre.md'
                ? cheminCible
                : f.key]!;
        final String restaure = f.value
            .replaceAll(
              '[[$nouveauTitre|le roi]]',
              '[[soundiata keïta|le roi]]',
            )
            .replaceAll('[[$nouveauTitre', '[[$ancienTitre')
            .replaceFirst('titre: $nouveauTitre', 'titre: $ancienTitre');
        expect(restaure, origine, reason: f.key);
      }
      expect(liensNouveaux, attendus);

      // 4. Liens via l'alias et liens dans du code : intacts.
      expect(apres['Notes/Fiche 7.md'], contains('[[Mari Djata]]'));
      expect(
        apres['Notes/Fiche 17.md'],
        contains('```\n[[$ancienTitre]]\n```'),
      );

      // 5. Index à jour : la fiche a son nouveau chemin, et tous ses
      //    rétroliens sont résolus (aucun lien cassé vers elle).
      final String id = cible.id!;
      final List<String> chemin = <String>[
        for (final EntiteIndexee e in await (index.select(
          index.entites,
        )..where(($EntitesTable t) => t.id.equals(id))).get())
          e.chemin,
      ];
      expect(chemin, <String>['Personnages/$nouveauTitre.md']);
      final int casses =
          (await index
                  .customSelect(
                    'SELECT COUNT(*) AS n FROM liens WHERE cible_id IS NULL '
                    'AND cible_texte IN (?, ?)',
                    variables: <Variable<Object>>[
                      const Variable<String>(ancienTitre),
                      const Variable<String>(nouveauTitre),
                    ],
                  )
                  .getSingle())
              .read<int>('n');
      expect(casses, 0);
    });
  });

  group('Renommage : annulation complète en cas d’échec', () {
    Future<(Map<String, String>, Entite)> preparer() async {
      genererCoffre(coffre, 40);
      await fiches.synchroniser();
      return (instantane(), (await fiches.lire(cheminCible)).valeurOuNull!);
    }

    for (final (String nom, EcrivainEnPanne Function() ecrivain) cas
        in <(String, EcrivainEnPanne Function())>[
          (
            'panne pendant l’écriture des temporaires',
            () => EcrivainEnPanne(panneEcriture: 10),
          ),
          (
            'panne au milieu des remplacements',
            () => EcrivainEnPanne(panneRenommage: 12),
          ),
          (
            'panne au renommage final de la fiche',
            () => EcrivainEnPanne(panneVers: '$nouveauTitre.md'),
          ),
        ]) {
      test(cas.$1, () async {
        final (Map<String, String> avant, Entite cible) = await preparer();
        final RenommageService service = RenommageService(
          depot: depot,
          indexeur: indexeur,
          ecrivain: cas.$2(),
        );

        final Result<ResultatRenommage> r = await service.renommer(
          cible,
          nouveauTitre,
        );

        expect(r.failureOuNull, isA<EchecFichier>());
        expect(instantane(), avant);
        expect(temporairesRestants(), isEmpty);
      });
    }
  });

  group('Renommage : cas particuliers', () {
    test('un nom déjà pris est refusé sans rien modifier', () async {
      genererCoffre(coffre, 3);
      File(depot.absolu('Personnages/$nouveauTitre.md'))
          .writeAsStringSync('Occupé.\n');
      final Map<String, String> avant = instantane();
      final Entite cible = (await fiches.lire(cheminCible)).valeurOuNull!;
      final Result<ResultatRenommage> r = await RenommageService(
        depot: depot,
        indexeur: indexeur,
      ).renommer(cible, nouveauTitre);
      expect(r.failureOuNull, isA<EchecValidation>());
      expect(instantane(), avant);
    });

    test('un simple changement de casse est accepté', () async {
      genererCoffre(coffre, 3);
      final Entite cible = (await fiches.lire(cheminCible)).valeurOuNull!;
      final ResultatRenommage r = (await RenommageService(
        depot: depot,
        indexeur: indexeur,
      ).renommer(cible, 'SOUNDIATA KEÏTA')).valeurOuNull!;
      expect(r.fiche.titre, 'SOUNDIATA KEÏTA');
      expect(
        File(depot.absolu('Notes/Fiche 0.md')).readAsStringSync(),
        contains('[[SOUNDIATA KEÏTA]]'),
      );
    });

    test('un homonyme dans un autre dossier n’est pas touché', () async {
      genererCoffre(coffre, 2);
      // Une note porte le même titre, mais les liens résolvent (par nom
      // de fichier) vers la fiche Personnages/.
      File(depot.absolu('Lieux/Kirina.md'))
        ..createSync(recursive: true)
        ..writeAsStringSync('---\ntitre: Kirina\n---\n[[Fiche 0]]\n');
      final Entite cible = (await fiches.lire(cheminCible)).valeurOuNull!;
      await RenommageService(
        depot: depot,
        indexeur: indexeur,
      ).renommer(cible, nouveauTitre);
      expect(
        File(depot.absolu('Lieux/Kirina.md')).readAsStringSync(),
        '---\ntitre: Kirina\n---\n[[Fiche 0]]\n',
      );
    });
  });
}
