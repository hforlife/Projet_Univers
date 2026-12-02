import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/manuscrit_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/data/requetes_liens.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/relation.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/espace/domain/vue_ensemble.dart';

void main() {
  late Directory coffre;
  late IndexCoffre index;
  late EntiteService service;
  late RequetesLiens requetes;
  final RegistreTypes registre = RegistreTypes.natif();
  final TypeFiche personnage = registre.type('personnage')!;
  final TypeFiche lieu = registre.type('lieu')!;

  setUp(() {
    coffre = Directory.systemTemp.createTempSync('liens_');
    index = IndexCoffre.memoire();
    service = EntiteService(
      depot: EntiteRepository(coffre.path),
      indexeur: IndexeurFiches(index, registre),
    );
    requetes = RequetesLiens(index);
  });
  tearDown(() async {
    await index.close();
    coffre.deleteSync(recursive: true);
  });

  Future<Entite> creer(TypeFiche t, String titre) async =>
      (await service.creer(type: t, titre: titre)).valeurOuNull!;

  Future<Map<String, String?>> liensDe(String id) async => <String, String?>{
    for (final LienIndexe l in await (index.select(
      index.liens,
    )..where(($LiensTable t) => t.sourceId.equals(id))).get())
      l.cibleTexte: l.cibleId,
  };

  test('vue d’ensemble : liens dans les deux sens, tags, taille', () async {
    final Entite a = await creer(personnage, 'Alpha');
    final Entite b = await creer(personnage, 'Beta');
    final Entite c = await creer(lieu, 'Gamma');
    // Alpha → Beta (deux fois), Alpha → lui-même (ignoré), Alpha → absent
    // (cassé, ignoré) ; relation Alpha → Gamma ; Beta → Alpha.
    await service.enregistrer(
      a
          .avecCorps('[[Beta]], [[Beta]], [[Alpha]] et [[Absente]].')
          .avecTags(<String>['arc/un', 'brouillon'])
          .avecRelations(<RelationFiche>[
            const RelationFiche(type: 'allie_de', cible: '[[Gamma]]'),
          ]),
    );
    await service.enregistrer(b.avecCorps('Voir [[Alpha]].'));
    final Map<String, FicheDetaillee> parTitre = <String, FicheDetaillee>{
      for (final FicheDetaillee f in await requetes.fichesDetaillees().first)
        f.resume.titre: f,
    };
    // Alpha : 2 sortants vers Beta + 1 entrant de Beta + la relation vers
    // Gamma, comptée comme relation ET comme lien (`[[Gamma]]` dans le
    // front-matter).
    expect(parTitre['Alpha']!.liens, 5);
    // Beta : 2 entrants d'Alpha + 1 sortant.
    expect(parTitre['Beta']!.liens, 3);
    // Gamma : la relation entrante et son lien.
    expect(parTitre['Gamma']!.liens, 2);
    expect(parTitre['Alpha']!.resume.tags, <String>['arc/un', 'brouillon']);
    expect(parTitre['Gamma']!.resume.tags, isEmpty);
    expect(parTitre['Alpha']!.taille, greaterThan(parTitre['Gamma']!.taille));
    expect(c.id, isNotNull);
  });

  group('Index des liens', () {
    test('liens résolus par titre, alias et casse ; cassés à null', () async {
      final Entite zoro = await creer(personnage, 'Roronoa Zoro');
      await service.enregistrer(zoro.avecAlias(<String>['Zoro']));
      final Entite luffy = await creer(personnage, 'Luffy');
      await service.enregistrer(
        luffy.avecCorps(
          '[[Roronoa Zoro]], [[zoro]], [[ÉQUIPAGE]] et `[[Zoro]]` en code.',
        ),
      );
      expect(await liensDe(luffy.id!), <String, String?>{
        'Roronoa Zoro': zoro.id,
        'zoro': zoro.id,
        'ÉQUIPAGE': null,
      });
    });

    test('un lien cassé est réparé quand la fiche est créée', () async {
      final Entite luffy = await creer(personnage, 'Luffy');
      await service.enregistrer(luffy.avecCorps('Né à [[Fuchsia]].'));
      expect((await liensDe(luffy.id!))['Fuchsia'], isNull);

      final Entite fuchsia = await creer(lieu, 'Fuchsia');
      expect((await liensDe(luffy.id!))['Fuchsia'], fuchsia.id);

      // Supprimée : le lien redevient cassé.
      await service.supprimer(fuchsia);
      expect((await liensDe(luffy.id!))['Fuchsia'], isNull);
    });

    test('les champs de lien du front-matter comptent aussi', () async {
      final Entite fuchsia = await creer(lieu, 'Fuchsia');
      final Entite luffy = await creer(personnage, 'Luffy');
      await service.enregistrer(luffy.avecValeur('origine', '[[Fuchsia]]'));
      expect(await liensDe(luffy.id!), <String, String?>{
        'Fuchsia': fuchsia.id,
      });
    });

    test('rétroliens et relations entrantes', () async {
      final Entite shanks = await creer(personnage, 'Shanks');
      final Entite luffy = await creer(personnage, 'Luffy');
      final Entite nami = await creer(personnage, 'Nami');
      await service.enregistrer(
        luffy
            .avecCorps('Inspiré par [[Shanks]]. Encore [[Shanks]].')
            .avecRelations(<RelationFiche>[
              const RelationFiche(type: 'enfant_de', cible: '[[Shanks]]'),
            ]),
      );
      await service.enregistrer(nami.avecCorps('Connaît [[Shanks]].'));
      // Lien vers soi : pas un rétrolien.
      await service.enregistrer(
        (await service.lire(shanks.chemin!)).valeurOuNull!
            .avecCorps('Voir [[Shanks]].'),
      );

      final List<Retrolien> r = await requetes.retroliens(shanks.id!).first;
      expect(
        r.map((Retrolien e) => (e.titre, e.nombre)),
        // Luffy : deux liens dans le texte + la cible de sa relation dans
        // l'en-tête (les liens du front-matter comptent, comme Obsidian).
        <(String, int)>[('Luffy', 3), ('Nami', 1)],
      );
      final List<RelationEntrante> rel = await requetes
          .relationsEntrantes(shanks.id!)
          .first;
      expect(rel.single.titre, 'Luffy');
      expect(rel.single.type, 'enfant_de');
      // L'écran affiche l'inverse, vu depuis Shanks.
      expect(CatalogueRelations.natif().inverseDe('enfant_de'), 'parent_de');
    });

    test('noms pour l’autocomplétion : titres et alias', () async {
      final Entite zoro = await creer(personnage, 'Roronoa Zoro');
      await service.enregistrer(zoro.avecAlias(<String>['Zoro']));
      final List<NomFiche> noms = await requetes.noms().first;
      expect(
        noms.map((NomFiche n) => (n.nom, n.estAlias)).toSet(),
        <(String, bool)>{('Roronoa Zoro', false), ('Zoro', true)},
      );
    });
  });

  group('Relations', () {
    test('lecture, écriture, entrées illisibles conservées', () {
      const Entite e = Entite(
        donnees: <String, Object?>{
          'relations': <Object?>[
            <String, Object?>{'type': 'allie_de', 'cible': '[[Zoro]]'},
            'écrit à la main',
          ],
        },
      );
      expect(e.relations.single.nomCible, 'Zoro');
      final Entite m = e.avecRelations(<RelationFiche>[
        ...e.relations,
        const RelationFiche(type: 'ennemi_de', cible: 'Kaido', libelle: 'Wano'),
      ]);
      expect(m.valeur('relations'), <Object?>[
        <String, Object?>{'type': 'allie_de', 'cible': '[[Zoro]]'},
        <String, Object?>{
          'type': 'ennemi_de',
          'cible': '[[Kaido]]',
          'libelle': 'Wano',
        },
        'écrit à la main',
      ]);
    });

    test('types personnalisés avec inverse', () {
      final CatalogueRelations c = CatalogueRelations.natif();
      final List<Map<String, Object?>> entrees = c.nouveauType(
        'Mentor de',
        libelleInverse: 'Élève de',
      )!;
      final CatalogueRelations c2 = CatalogueRelations.depuisConfig(entrees);
      expect(c2.inverseDe('mentor_de'), 'eleve_de');
      expect(c2.inverseDe('eleve_de'), 'mentor_de');
      expect(c2.type('mentor_de')!.libelle, 'Mentor de');
      // Réciproque : son propre inverse.
      final CatalogueRelations c3 = CatalogueRelations.depuisConfig(
        c.nouveauType('Rival de')!,
      );
      expect(c3.type('rival_de')!.estSymetrique, isTrue);
      // Déjà pris.
      expect(c.nouveauType('Allié de'), isNull);
    });
  });

  group('Manuscrit', () {
    test('ordre, création en fin, réordonnancement minimal, mots', () async {
      final ManuscritService m = ManuscritService(service);
      // Chapitre écrit dans Obsidian, sans `ordre`.
      File(p.join(coffre.path, 'Chapitres', 'Épilogue.md'))
        ..createSync(recursive: true)
        ..writeAsStringSync('---\nid: 01JD3Q8Z5K7M2N4P6R8T0V2XEP\n---\nFin.\n');

      for (final String t in <String>['Le départ', 'La traversée']) {
        final List<Chapitre> actuels = (await m.lister()).valeurOuNull!;
        await m.creer(t, actuels);
      }
      List<Chapitre> c = (await m.lister()).valeurOuNull!;
      expect(c.map((Chapitre e) => e.titre), <String>[
        'Le départ',
        'La traversée',
        'Épilogue',
      ]);

      // Ajout de texte : compteur de mots.
      await service.enregistrer(
        c[0].fiche.avecCorps("L'aube se lève sur [[Ségou]]."),
      );
      c = (await m.lister()).valeurOuNull!;
      expect(c[0].mots, 6);

      // Épilogue en premier : seuls les chapitres déplacés sont réécrits.
      final String avantTraversee = File(
        p.join(coffre.path, 'Chapitres', 'La traversée.md'),
      ).readAsStringSync();
      await m.reordonner(<Chapitre>[c[2], c[0], c[1]]);
      c = (await m.lister()).valeurOuNull!;
      expect(c.map((Chapitre e) => e.titre), <String>[
        'Épilogue',
        'Le départ',
        'La traversée',
      ]);
      expect(ManuscritService.ordreDe(c[0].fiche), 1);
      expect(
        File(p.join(coffre.path, 'Chapitres', 'La traversée.md'))
            .readAsStringSync(),
        avantTraversee.replaceFirst('ordre: 2', 'ordre: 3'),
      );
    });
  });
}
