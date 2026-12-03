import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/cartes/data/carte_repository.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/cartes/editeur/application/controleur_editeur.dart';
import 'package:projet_univers/features/cartes/editeur/data/packs_tampons.dart';
import 'package:projet_univers/features/cartes/editeur/data/stockage_dessin.dart';
import 'package:projet_univers/features/cartes/editeur/domain/dessin_carte.dart';
import 'package:projet_univers/features/cartes/editeur/domain/masques_terrain.dart';

import 'rendu_dessin_test.dart' show packDepart;

void main() {
  late Directory racine;
  late CarteRepository depot;
  late ControleurEditeur c;

  setUp(() async {
    racine = Directory.systemTemp.createTempSync('editeur_');
    depot = CarteRepository(racine.path);
    final Carte carte = (await StockageDessin.creer(
      depot,
      titre: 'Kora',
      dessin: const DessinCarte(largeur: 2048, hauteur: 1152),
      depart: DepartCarte.vide,
    )).valeurOuNull!;
    c =
        await ControleurEditeur.ouvrir(
            depot,
            carte,
            packs: <PackTampons>[packDepart()],
          )
          ..taille = 60;
  });

  tearDown(() {
    c.dispose();
    racine.deleteSync(recursive: true);
  });

  test('un trait de pinceau = une action ; annuler, rétablir', () {
    c
      ..terrain = TerrainCarte.herbe
      ..debutTrait(const Offset(200, 200))
      ..continuerTrait(const Offset(400, 200))
      ..continuerTrait(const Offset(600, 260))
      ..finTrait();
    expect(c.masques.poids(TerrainCarte.herbe, const Offset(400, 200)), 255);
    expect(c.peutAnnuler, isTrue);
    c.annuler();
    expect(c.masques.poids(TerrainCarte.herbe, const Offset(400, 200)), 0);
    expect(c.masques.poids(TerrainCarte.eau, const Offset(400, 200)), 255);
    expect(c.peutRetablir, isTrue);
    c.retablir();
    expect(c.masques.poids(TerrainCarte.herbe, const Offset(400, 200)), 255);
  });

  test('gomme sur le terrain : rend l’eau', () {
    c
      ..terrain = TerrainCarte.sable
      ..debutTrait(const Offset(500, 500))
      ..finTrait()
      ..outil = OutilEditeur.gomme
      ..debutTrait(const Offset(500, 500))
      ..finTrait();
    expect(c.masques.poids(TerrainCarte.eau, const Offset(500, 500)), 255);
  });

  test('tampon, dispersion, gomme de calque, annuler', () {
    c
      ..asset = 'depart/baobab-1'
      ..outil = OutilEditeur.tampon;
    final TamponPose? t = c.poserTampon(const Offset(300, 300));
    expect(t, isNotNull);
    expect(c.selection, t!.id);
    expect(c.dessin.tampons, hasLength(1));
    expect(c.rendu.tamponSous(c.dessin, const Offset(305, 310))?.id, t.id);

    // Dispersion : plusieurs baobabs (variantes comprises) d'un geste.
    c
      ..outil = OutilEditeur.dispersion
      ..densite = 2
      ..debutTrait(const Offset(800, 400))
      ..continuerTrait(const Offset(1200, 400))
      ..finTrait();
    final List<TamponPose> semes = c.dessin.tampons.skip(1).toList();
    expect(semes.length, greaterThan(5));
    expect(
      semes.every((TamponPose x) => x.asset.startsWith('depart/baobab-')),
      isTrue,
    );
    expect(semes.map((TamponPose x) => x.asset).toSet().length, greaterThan(1));
    // Un seul geste = une seule action.
    c.annuler();
    expect(c.dessin.tampons, hasLength(1));

    // Gomme sur le calque des tampons.
    c
      ..calqueActif = 'tampons'
      ..outil = OutilEditeur.gomme
      ..debutTrait(const Offset(300, 300))
      ..finTrait();
    expect(c.dessin.tampons, isEmpty);
  });

  test('calque verrouillé : rien ne change', () {
    final CalqueCarte terrain = c.dessin.calque('terrain')!;
    c
      ..modifierCalque(terrain.copier(verrouille: true))
      ..terrain = TerrainCarte.roche
      ..debutTrait(const Offset(200, 200))
      ..finTrait();
    expect(c.masques.poids(TerrainCarte.roche, const Offset(200, 200)), 0);
    c.asset = 'depart/ville-1';
    c.modifierCalque(c.dessin.calque('tampons')!.copier(verrouille: true));
    expect(c.poserTampon(const Offset(10, 10)), isNull);
  });

  test('texte : pose, sélection, courbe, déplacement d’une poignée', () {
    c
      ..police = PoliceCarte.titre
      ..tailleTexte = 40;
    final TexteCarte t = c.poserTexte(const Offset(1000, 300), 'Kora')!;
    expect(t.points, hasLength(2));
    expect((t.points.first.dy, t.points.last.dy), (300, 300));
    c.selection = null;
    expect(c.choisir(const Offset(1000, 300)), t.id);
    c.modifierTexte(c.texteSelectionne!.courbe());
    expect(c.texteSelectionne!.points, hasLength(4));
    final int? p = c.poigneeSous(c.texteSelectionne!.points[1], 8);
    expect(p, 1);
    final Offset avant = c.texteSelectionne!.points[1];
    c
      ..deplacerSelection(const Offset(0, -40), poignee: p)
      ..finDeplacement();
    expect(c.texteSelectionne!.points[1], avant + const Offset(0, -40));
    expect(c.texteSelectionne!.points[0], t.points.first);
    c.annuler();
    expect(c.texteSelectionne!.points[1], avant);
  });

  test('calques : ajout, ordre, suppression avec le contenu', () {
    c.ajouterCalque(TypeCalque.tampons, nom: 'Villes');
    final String id = c.calqueActif!;
    c.asset = 'depart/ville-2';
    final TamponPose t = c.poserTampon(const Offset(50, 50))!;
    expect(t.calque, id);
    final int n = c.dessin.calques.length;
    c.deplacerCalque(n - 1, 0);
    expect(c.dessin.calques.first.id, id);
    c.supprimerCalque(id);
    expect(c.dessin.calque(id), isNull);
    expect(c.dessin.tampons, isEmpty);
    // Le terrain ne se supprime pas.
    c.supprimerCalque('terrain');
    expect(c.dessin.calque('terrain'), isNotNull);
  });

  test('générer une île : annulable d’un coup', () async {
    await c.generer(DepartCarte.ile, graine: 9);
    expect(
      c.masques.poids(TerrainCarte.eau, const Offset(1024, 576)),
      lessThan(128),
    );
    c.annuler();
    expect(c.masques.poids(TerrainCarte.eau, const Offset(1024, 576)), 255);
  });

  test('enregistrer puis rouvrir : dessin et terrain', () async {
    c
      ..terrain = TerrainCarte.foret
      ..debutTrait(const Offset(700, 700))
      ..finTrait()
      ..asset = 'depart/chateau-1'
      ..poserTampon(const Offset(900, 600))
      ..poserTexte(const Offset(900, 500), 'Niani')
      ..modifierDessin(
        c.dessin.copier(
          style: StyleCarte.sahel,
          effets: const EffetsCarte(grille: GrilleCarte.carree),
        ),
      );
    final Result<Carte> r = await c.enregistrer();
    expect(r, isA<Succes<Carte>>());
    expect(c.masques.nonEnregistrees, isEmpty);

    final Carte relue = (await depot.lire(c.carte.chemin)).valeurOuNull!;
    expect(relue.dessin, c.dessin);
    final ControleurEditeur c2 = await ControleurEditeur.ouvrir(depot, relue);
    addTearDown(c2.dispose);
    expect(c2.masques.poids(TerrainCarte.foret, const Offset(700, 700)), 255);
    expect(c2.dessin.style, StyleCarte.sahel);
    expect(c2.dessin.tampons.single.asset, 'depart/chateau-1');
  });

  test('l’annulation ne garde qu’un nombre borné d’actions', () {
    for (int i = 0; i < 100; i++) {
      c
        ..debutTrait(Offset(10.0 + i, 10))
        ..finTrait();
    }
    int n = 0;
    while (c.peutAnnuler) {
      c.annuler();
      n++;
    }
    expect(n, lessThanOrEqualTo(80));
    expect(n, greaterThan(math.min(50, 80)));
  });

  test('masques : la tuile touchée est marquée, pas les autres', () {
    c.masques.nonEnregistrees.clear();
    c
      ..taille = 20
      ..debutTrait(const Offset(100, 100))
      ..finTrait();
    expect(c.masques.nonEnregistrees, <int>{0});
    expect(c.masques.estPeinte(1), isFalse);
    expect(MasquesTerrain.cote * c.masques.facteur, 1024);
  });
}
