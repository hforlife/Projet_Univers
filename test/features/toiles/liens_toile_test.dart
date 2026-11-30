// Lot V2-3 : éléments et liens avec les fiches.
//
// Critère de réception : une relation créée par une flèche apparaît dans
// la fiche, dans le graphe et dans le fichier `.md`.
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextSpan, TextStyle;
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/data/entite_repository.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/data/requetes_liens.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';
import 'package:projet_univers/features/graphe/data/graphe_repository.dart';
import 'package:projet_univers/features/graphe/domain/graphe_donnees.dart';
import 'package:projet_univers/features/toiles/application/editeur_toile.dart';
import 'package:projet_univers/features/toiles/application/relations_toile_service.dart';
import 'package:projet_univers/features/toiles/application/toiles_service.dart';
import 'package:projet_univers/features/toiles/data/indexeur_toiles.dart';
import 'package:projet_univers/features/toiles/data/serialiseur_toile.dart';
import 'package:projet_univers/features/toiles/data/toile_repository.dart';
import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/donnees_carte_fiche.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/geometrie_fleche.dart';
import 'package:projet_univers/features/toiles/domain/geometrie_toile.dart';
import 'package:projet_univers/features/toiles/domain/resume_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';
import 'package:projet_univers/features/toiles/presentation/markdown_carte.dart';

import 'moteur_toile_test.dart' show exemple;

void main() {
  group('Flèches : géométrie, tracé, modifications', () {
    test('trait droit ou courbe, distance au tracé', () {
      const Rect a = Rect.fromLTWH(0, 0, 100, 100);
      const Rect b = Rect.fromLTWH(400, 0, 100, 100);
      final TraceCalcule droit = GeometrieFleche.tracer(
        a,
        b,
        trace: TraceFleche.droit,
      );
      expect(droit.coteDe, CoteToile.droite);
      expect(droit.coteVers, CoteToile.gauche);
      expect(droit.milieu, const Offset(250, 50));
      expect(droit.distance(const Offset(250, 60)), closeTo(10, 0.01));
      final TraceCalcule courbe = GeometrieFleche.tracer(
        a,
        b,
        coteDe: CoteToile.bas,
        coteVers: CoteToile.bas,
      );
      // La courbe descend sous les cartes.
      expect(courbe.milieu.dy, greaterThan(100));
    });

    test('univers_trace et effacement de valeurs, sans perte', () {
      const ConnexionToile c = ConnexionToile(
        id: 'e',
        de: 'a',
        vers: 'b',
        libelle: 'x',
        couleur: CouleurToile('2'),
        brut: <String, Object?>{'id': 'e', 'zIndex': 4},
      );
      final ConnexionToile d = c.avec(
        trace: TraceFleche.droit,
        effacer: <String>{ClesCanvas.libelle},
      );
      expect(d.libelle, isNull);
      expect(d.couleur?.valeur, '2');
      final Toile t = exemple().avecConnexion(d);
      final Toile relue = SerialiseurToile.lire(
        SerialiseurToile.ecrire(t),
        chemin: 'x.canvas',
      ).valeurOuNull!;
      final ConnexionToile r = relue.connexions.firstWhere(
        (ConnexionToile x) => x.id == 'e',
      );
      expect(r.trace, TraceFleche.droit);
      expect(r.libelle, isNull);
      expect(r.autres, <String, Object?>{'zIndex': 4});
    });

    test('couleur et libellé d’un élément : champs inconnus gardés', () {
      const ElementGroupe g = ElementGroupe(
        id: 'g',
        x: 0,
        y: 0,
        largeur: 10,
        hauteur: 10,
        brut: <String, Object?>{'styleAttributes': <String, Object?>{}},
      );
      final ElementGroupe n = GeometrieToile.avecLibelle(g, '  Mali  ');
      expect(n.libelle, 'Mali');
      expect(n.brut, g.brut);
      final ElementToile c = GeometrieToile.avecCouleur(
        n,
        const CouleurToile('6'),
      );
      expect(c.couleur?.prefinie, 6);
      expect((c as ElementGroupe).libelle, 'Mali');
      expect(GeometrieToile.avecCouleur(c, null).couleur, isNull);
    });

    test('champs clés : 2 par type natif, les 2 premiers sinon', () {
      final RegistreTypes r = RegistreTypes.depuisConfig(
        typesPersonnalises: const <Object?>[
          <String, Object?>{
            'code': 'dynastie',
            'champs': <Object?>[
              <String, Object?>{'cle': 'fondateur', 'type': 'lien'},
              <String, Object?>{'cle': 'devise', 'type': 'texte'},
              <String, Object?>{'cle': 'fin', 'type': 'texte'},
            ],
          },
        ],
      );
      expect(r.type('personnage')!.champsCles.map((c) => c.cle), <String>[
        'statut',
        'affiliation',
      ]);
      expect(r.type('dynastie')!.champsCles.map((c) => c.cle), <String>[
        'fondateur',
        'devise',
      ]);
    });

    test('Markdown des cartes texte : titres, gras, liens', () {
      final TextSpan s = MarkdownCarte.versSpan(
        '# Titre\nDu **gras**, un [[Niani|lien]] et - pas une liste\n- point',
        const TextStyle(fontSize: 15),
        PaletteUnivers.sombre,
      );
      final String texte = s.toPlainText();
      expect(texte, contains('Titre'));
      expect(texte, isNot(contains('#')));
      expect(texte, contains('gras'));
      expect(texte, isNot(contains('**')));
      expect(texte, contains('lien'));
      expect(texte, isNot(contains('[[')));
      expect(texte, contains('•  point'));
    });
  });

  group('Éditeur : flèches et nouveaux éléments', () {
    EditeurToile editeur() => EditeurToile(
      toile: exemple(),
      enregistrer: (Toile t) async => Succes<Toile>(t),
    );

    test('tracer une flèche vers une carte, ou dans le vide', () {
      final EditeurToile e = editeur()
        ..commencerConnexion('a', CoteToile.droite, const Offset(50, 30))
        ..etendreConnexion(const Offset(420, 220));
      expect(e.cibleConnexion, 'c');
      final ConnexionToile c = e.finirConnexion()!;
      expect(c.de, 'a');
      expect(c.vers, 'c');
      expect(c.coteDe, CoteToile.droite);
      expect(e.connexionSelectionnee, c.id);
      expect(e.selection, isEmpty);
      // Dans le vide : rien.
      e
        ..commencerConnexion('a', CoteToile.bas, Offset.zero)
        ..etendreConnexion(const Offset(-900, -900));
      expect(e.finirConnexion(), isNull);
      expect(e.toile.connexions, hasLength(3));
      // Annuler retire la flèche.
      e.annuler();
      expect(e.toile.connexions, hasLength(2));
      e.dispose();
    });

    test('sélection d’une flèche, couleur, suppression, annulation', () {
      final EditeurToile e = editeur();
      // Un point de la courbe b → c, et un point loin de toute flèche.
      final ConnexionToile bc = e.toile.connexions.last;
      expect(e.connexionSous(e.tracer(bc)!.milieu, 10), 'bc');
      expect(e.connexionSous(const Offset(-500, -500), 10), isNull);
      e
        ..selectionnerConnexion('bc')
        ..colorer(const CouleurToile('4'));
      expect(e.connexion!.couleur?.valeur, '4');
      e.supprimerSelection();
      expect(e.toile.connexions.map((ConnexionToile c) => c.id), <String>[
        'ab',
      ]);
      expect(e.element('b'), isNotNull, reason: 'la carte reste');
      e.annuler();
      expect(e.toile.connexions, hasLength(2));
      e.dispose();
    });

    test('texte, groupe autour de la sélection, cartes fiche et image', () {
      final EditeurToile e = editeur()..modifierTexte('a', '# Nouveau');
      expect((e.element('a')! as ElementTexte).texte, '# Nouveau');
      e
        ..selectionner('a')
        ..selectionner('c', basculer: true);
      final String g = e.creerGroupe('Alliance', Offset.zero);
      final ElementGroupe groupe = e.element(g)! as ElementGroupe;
      expect(groupe.libelle, 'Alliance');
      expect(
        GeometrieToile.contenus(
          groupe,
          e.toile.elements,
        ).map((ElementToile x) => x.id).toSet(),
        containsAll(<String>{'a', 'c'}),
      );
      e.renommerGroupe(g, 'Coalition');
      expect((e.element(g)! as ElementGroupe).libelle, 'Coalition');

      final String f = e.ajouterFichier(
        'Personnages/Luffy.md',
        const Offset(1000, 0),
        entiteId: 'L1',
      );
      expect((e.element(f)! as ElementFichier).entiteId, 'L1');
      final String i = e.ajouterImage('Medias/carte.png', Offset.zero);
      expect(e.element(i), isA<ElementImage>());
      e.dispose();
    });
  });

  group('CRITÈRE : flèche → relation dans le .md, la fiche, le graphe', () {
    late Directory coffre;
    late IndexCoffre index;
    late EntiteService fiches;
    late ToilesService toiles;
    final RegistreTypes registre = RegistreTypes.natif();

    setUp(() {
      coffre = Directory.systemTemp.createTempSync('liens_toile_');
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

    test('de la flèche tracée à la relation partout, puis retour', () async {
      final Entite luffy = (await fiches.creer(
        type: registre.type('personnage')!,
        titre: 'Monkey D. Luffy',
      )).valeurOuNull!;
      final Entite zoro = (await fiches.creer(
        type: registre.type('personnage')!,
        titre: 'Roronoa Zoro',
      )).valeurOuNull!;
      final String chemin = (await toiles.creer('Équipage')).valeurOuNull!;

      // 1. Sur la toile : deux cartes de fiches, puis une flèche tracée.
      final EditeurToile e = EditeurToile(
        toile: (await toiles.lire(chemin)).valeurOuNull!,
        enregistrer: (Toile t) => toiles.enregistrer(chemin, t),
      );
      final String a = e.ajouterFichier(
        luffy.chemin!,
        Offset.zero,
        entiteId: luffy.id,
      );
      e
        ..ajouterFichier(zoro.chemin!, const Offset(600, 0), entiteId: zoro.id)
        ..selectionner(a)
        ..commencerConnexion(a, CoteToile.droite, const Offset(160, 0))
        ..etendreConnexion(const Offset(600, 0));
      final ConnexionToile c = e.finirConnexion()!;

      // 2. Le type choisi : « allié de ».
      e.modifierConnexion(
        c.id,
        (ConnexionToile x) => x.avec(relation: 'allie_de', libelle: 'Allié de'),
      );
      final RelationsToileService relations = RelationsToileService(fiches);
      expect(
        (await relations.creer(
          source: luffy.chemin!,
          cible: zoro.chemin!,
          type: 'allie_de',
        )).failureOuNull,
        isNull,
      );
      await e.enregistrerMaintenant();

      // Dans le fichier .md…
      final String md = File(p.join(coffre.path, luffy.chemin))
          .readAsStringSync();
      expect(md, contains('type: allie_de'));
      expect(md, contains('[[Roronoa Zoro]]'));
      // … dans la fiche…
      final Entite relue = (await fiches.lire(luffy.chemin!)).valeurOuNull!;
      expect(relue.relations.single.type, 'allie_de');
      expect(relue.relations.single.nomCible, 'Roronoa Zoro');
      // … dans les rétroliens de la cible…
      final List<RelationEntrante> entrantes = await RequetesLiens(index)
          .relationsEntrantes(zoro.id!)
          .first;
      expect(entrantes.single.type, 'allie_de');
      // … et dans le graphe.
      final List<ResumeFiche> resumes = await RequetesLiens(index)
          .fiches()
          .first;
      final GrapheDonnees g = await GrapheRepository(index).charger(resumes);
      expect(
        g.aretes.where(
          (AreteGraphe x) =>
              x.genre == GenreArete.relation && x.typeRelation == 'allie_de',
        ),
        hasLength(1),
      );
      // La toile garde la flèche-relation, et la fiche y est présente.
      final Toile t = (await toiles.lire(chemin)).valeurOuNull!;
      expect(t.connexions.single.relation, 'allie_de');
      final List<ResumeToile> presence = await toiles.indexeur
          .toilesDeFiche(zoro.id!)
          .first;
      expect(presence.single.chemin, chemin);
      // Les données des cartes de fiches viennent de l'index.
      final List<DonneesCarteFiche> donnees = await toiles.indexeur
          .donneesFiches()
          .first;
      expect(
        donnees.map((DonneesCarteFiche d) => d.titre),
        containsAll(<String>['Monkey D. Luffy', 'Roronoa Zoro']),
      );

      // Créer deux fois la même relation ne la double pas.
      await relations.creer(
        source: luffy.chemin!,
        cible: zoro.chemin!,
        type: 'allie_de',
      );
      expect(
        (await fiches.lire(luffy.chemin!)).valeurOuNull!.relations,
        hasLength(1),
      );

      // 3. Flèche supprimée, relation supprimée aussi.
      await relations.supprimer(
        source: luffy.chemin!,
        cible: zoro.chemin!,
        type: 'allie_de',
      );
      e
        ..selectionnerConnexion(c.id)
        ..supprimerSelection();
      await e.enregistrerMaintenant();
      expect(
        (await fiches.lire(luffy.chemin!)).valeurOuNull!.relations,
        isEmpty,
      );
      expect(
        await RequetesLiens(index).relationsEntrantes(zoro.id!).first,
        isEmpty,
      );
      expect((await toiles.lire(chemin)).valeurOuNull!.connexions, isEmpty);
      e.dispose();
    });
  });
}
