import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/renommage_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/toiles/application/toiles_service.dart';
import 'package:projet_univers/features/toiles/data/indexeur_toiles.dart';
import 'package:projet_univers/features/toiles/data/serialiseur_toile.dart';
import 'package:projet_univers/features/toiles/data/toile_repository.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/resume_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';

/// Écrivain qui échoue sur un fichier donné (panne simulée).
class EcrivainEnPanne extends EcrivainFichiersSysteme {
  new(this.motif);

  final String motif;

  @override
  Future<void> renommer(String source, String cible) async {
    if (cible.endsWith(motif)) {
      throw const FileSystemException('panne simulée');
    }
    await super.renommer(source, cible);
  }
}

void main() {
  late Directory coffre;
  late IndexCoffre index;
  late ToilesService toiles;
  late EntiteService fiches;
  final RegistreTypes registre = RegistreTypes.natif();

  String absolu(String rel) =>
      p.joinAll(<String>[coffre.path, ...rel.split('/')]);
  String lireFichier(String rel) => File(absolu(rel)).readAsStringSync();

  setUp(() {
    coffre = Directory.systemTemp.createTempSync('toiles_');
    index = IndexCoffre.memoire();
    toiles = ToilesService(
      depot: ToileRepository(coffre.path),
      indexeur: IndexeurToiles(index),
    );
    fiches = EntiteService(
      depot: EntiteRepository(coffre.path),
      indexeur: IndexeurFiches(index, registre),
      toiles: toiles,
    );
  });
  tearDown(() async {
    await index.close();
    coffre.deleteSync(recursive: true);
  });

  Future<Entite> creerFiche(String titre) async => (await fiches.creer(
    type: registre.type('personnage')!,
    titre: titre,
  )).valeurOuNull!;

  Future<List<ResumeToile>> listees() => toiles.indexeur.toiles().first;

  /// Toile avec une carte vers [fiche], et une carte texte qui la cite.
  Future<String> toileAvec(Entite fiche, {String titre = 'Alliances'}) async {
    final String chemin = (await toiles.creer(titre)).valeurOuNull!;
    final Toile t = (await toiles.lire(chemin)).valeurOuNull!
        .avecElement(
          ElementFichier(
            id: 'f1',
            x: 0,
            y: 0,
            largeur: 260,
            hauteur: 140,
            fichier: fiche.chemin!,
            entiteId: fiche.id,
          ),
        )
        .avecElement(
          ElementTexte(
            id: 't1',
            x: 400,
            y: 0,
            largeur: 260,
            hauteur: 80,
            texte: 'Chef : [[${fiche.titre}]]',
          ),
        );
    await toiles.enregistrer(chemin, t);
    return chemin;
  }

  group('Fichiers .canvas dans Toiles/', () {
    test('créer, lister, renommer, déplacer, supprimer', () async {
      final String c = (await toiles.creer('Guerre finale')).valeurOuNull!;
      expect(c, 'Toiles/Guerre finale.canvas');
      expect(lireFichier(c), '{\n\t"nodes":[],\n\t"edges":[]\n}');
      // Nom déjà pris : « (2) ».
      expect(
        (await toiles.creer('Guerre finale')).valeurOuNull,
        'Toiles/Guerre finale (2).canvas',
      );
      expect((await listees()).map((ResumeToile t) => t.titre), <String>[
        'Guerre finale',
        'Guerre finale (2)',
      ]);

      final String r = (await toiles.renommer(c, 'Alliances')).valeurOuNull!;
      expect(r, 'Toiles/Alliances.canvas');
      expect(File(absolu(c)).existsSync(), isFalse);
      expect(
        (await toiles.renommer(r, 'Guerre finale (2)')).failureOuNull,
        isNotNull,
        reason: 'nom déjà pris',
      );

      final String d = (await toiles.deplacer(r, 'Notes')).valeurOuNull!;
      expect(d, 'Notes/Alliances.canvas');
      expect(
        (await listees()).map((ResumeToile t) => t.chemin).toSet(),
        <String>{'Notes/Alliances.canvas', 'Toiles/Guerre finale (2).canvas'},
      );

      await toiles.supprimer(d);
      expect(File(absolu(d)).existsSync(), isFalse);
      expect(await listees(), hasLength(1));
    });

    test('aucun fichier temporaire laissé, toiles cachées ignorées', () async {
      await toiles.creer('A');
      Directory(absolu('.obsidian')).createSync();
      File(absolu('.obsidian/x.canvas')).writeAsStringSync('{}');
      expect(toiles.depot.lister(), <String>['Toiles/A.canvas']);
      expect(
        Directory(absolu('Toiles'))
            .listSync()
            .map((FileSystemEntity e) => p.basename(e.path)),
        <String>['A.canvas'],
      );
    });
  });

  group('Index des toiles', () {
    test('cartes reliées aux fiches : par chemin, puis par id', () async {
      final Entite luffy = await creerFiche('Luffy');
      final String c = await toileAvec(luffy);
      final List<ElementToileIndexe> lignes = await index
          .select(index.toileElements)
          .get();
      expect(lignes.single.entiteId, luffy.id);
      expect((await listees()).single.cartesFiches, 1);
      expect(
        (await toiles.indexeur.toilesDeFiche(luffy.id!).first).single.chemin,
        c,
      );

      // Chemin cassé à la main (hors appli) : l'id déclaré la retrouve.
      final Toile t = (await toiles.lire(c)).valeurOuNull!;
      await toiles.enregistrer(
        c,
        t.avecElement(
          (t.element('f1')! as ElementFichier).avecFichier('Ailleurs/X.md'),
        ),
      );
      expect(
        (await index.select(index.toileElements).get()).single.entiteId,
        luffy.id,
      );

      // Fiche supprimée : la carte n'est plus reliée.
      await fiches.supprimer(luffy);
      expect(
        (await index.select(index.toileElements).get()).single.entiteId,
        isNull,
      );
    });

    test('synchronisation : toile modifiée ou ajoutée ailleurs', () async {
      final Entite zoro = await creerFiche('Zoro');
      // Toile écrite par Obsidian, sans id déclaré.
      Directory(absolu('Toiles')).createSync(recursive: true);
      File(absolu('Toiles/Obsidian.canvas')).writeAsStringSync(
        '{"nodes":[{"id":"z","type":"file","file":"${zoro.chemin}",'
        '"x":0,"y":0,"width":250,"height":60}]}',
      );
      BilanToiles b = (await toiles.synchroniser()).valeurOuNull!;
      expect(b.indexees, 1);
      expect(
        (await index.select(index.toileElements).get()).single.entiteId,
        zoro.id,
      );
      b = (await toiles.synchroniser()).valeurOuNull!;
      expect(b.inchangees, 1);

      File(absolu('Toiles/Obsidian.canvas')).deleteSync();
      b = (await toiles.synchroniserChemins(<String>['Toiles/Obsidian.canvas']))
          .valeurOuNull!;
      expect(b.retirees, 1);
      expect(await listees(), isEmpty);

      // Toile cassée : signalée, pas indexée.
      File(absolu('Toiles/Cassée.canvas')).writeAsStringSync('{"nodes": [');
      b = (await toiles.synchroniser()).valeurOuNull!;
      expect(b.illisibles, 1);
    });

    test('reconstruction complète', () async {
      final Entite luffy = await creerFiche('Luffy');
      await toileAvec(luffy);
      await index.delete(index.toiles).go();
      expect(await listees(), isEmpty);
      await fiches.reconstruireIndex();
      expect((await listees()).single.cartesFiches, 1);
    });
  });

  group('Fiche renommée ou déplacée', () {
    test(
      'renommage : cartes et liens des toiles réécrits avec la fiche',
      () async {
        final Entite sogolon = await creerFiche('Sogolon');
        final String c = await toileAvec(sogolon);
        final Result<ResultatRenommage> r = await RenommageService(
          depot: fiches.depot,
          indexeur: fiches.indexeur,
          toiles: toiles,
        ).renommer(sogolon, 'Sogolon Kédjou');
        expect(r.failureOuNull, isNull);
        expect(r.valeurOuNull!.fichiersModifies, 2); // la fiche + la toile

        final Toile t = (await toiles.lire(c)).valeurOuNull!;
        expect(
          (t.element('f1')! as ElementFichier).fichier,
          'Personnages/Sogolon Kédjou.md',
        );
        expect(
          (t.element('t1')! as ElementTexte).texte,
          'Chef : [[Sogolon Kédjou]]',
        );
        // Index des toiles à jour.
        expect(
          (await index.select(index.toileElements).get())
              .firstWhere((ElementToileIndexe e) => e.elementId == 'f1')
              .fichier,
          'Personnages/Sogolon Kédjou.md',
        );
      },
    );

    test(
      'renommage en panne : la toile reste intacte (tout ou rien)',
      () async {
        final Entite sogolon = await creerFiche('Sogolon');
        final String c = await toileAvec(sogolon);
        final String avant = lireFichier(c);
        final String ficheAvant = lireFichier(sogolon.chemin!);
        final Result<ResultatRenommage> r = await RenommageService(
          depot: fiches.depot,
          indexeur: fiches.indexeur,
          toiles: toiles,
          // La fiche est renommée en dernier : la toile est déjà remplacée
          // quand la panne survient, et doit être restaurée.
          ecrivain: EcrivainEnPanne('Sogolon Kédjou.md'),
        ).renommer(sogolon, 'Sogolon Kédjou');
        expect(r.failureOuNull, isNotNull);
        expect(lireFichier(c), avant);
        expect(lireFichier(sogolon.chemin!), ficheAvant);
      },
    );

    test('déplacement : la carte suit la fiche', () async {
      final Entite niani = await creerFiche('Niani');
      final String c = await toileAvec(niani);
      final Entite deplacee = (await fiches.deplacer(
        niani,
        'Lieux',
      )).valeurOuNull!;
      expect(deplacee.chemin, 'Lieux/Niani.md');
      final Toile t = (await toiles.lire(c)).valeurOuNull!;
      expect((t.element('f1')! as ElementFichier).fichier, 'Lieux/Niani.md');
      // Les autres champs de la toile sont intacts.
      expect((t.element('t1')! as ElementTexte).texte, 'Chef : [[Niani]]');
    });
  });

  test('migration v1 → v2 : les tables des toiles sont créées', () async {
    final File fichier = File(p.join(coffre.path, 'index.sqlite'));
    // Base au schéma actuel, ramenée à l'état d'une base v1.
    IndexCoffre db = IndexCoffre.fichier(fichier);
    await db.verifierOuverture();
    await db.customStatement('DROP TABLE evenements_dates');
    await db.customStatement('DROP TABLE toile_elements');
    await db.customStatement('DROP TABLE toiles');
    await db.customStatement('PRAGMA user_version = 1');
    await db.close();

    db = IndexCoffre(NativeDatabase(fichier));
    await db.verifierOuverture();
    final List<QueryRow> tables = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name LIKE 'toile%'",
        )
        .get();
    expect(tables.map((QueryRow r) => r.read<String>('name')).toSet(), <String>{
      'toiles',
      'toile_elements',
    });
    await db.close();
  });

  test('une toile illisible n’est jamais écrasée par l’appli', () async {
    Directory(absolu('Toiles')).createSync();
    File(absolu('Toiles/X.canvas')).writeAsStringSync('{"nodes": [');
    final Result<Toile> r = await toiles.lire('Toiles/X.canvas');
    expect(r.failureOuNull, isNotNull);
    expect(lireFichier('Toiles/X.canvas'), '{"nodes": [');
    expect(SerialiseurToile.ecrire(Toile.vide), contains('"nodes"'));
  });
}
