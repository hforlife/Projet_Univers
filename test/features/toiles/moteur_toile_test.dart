import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/toiles/application/editeur_toile.dart';
import 'package:projet_univers/features/toiles/data/serialiseur_toile.dart';
import 'package:projet_univers/features/toiles/domain/camera_toile.dart';
import 'package:projet_univers/features/toiles/domain/commandes_toile.dart';
import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/geometrie_toile.dart';
import 'package:projet_univers/features/toiles/domain/quadtree.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';

ElementTexte carte(String id, num x, num y, {num l = 100, num h = 60}) =>
    ElementTexte(id: id, x: x, y: y, largeur: l, hauteur: h, texte: id);

/// a — b — c, et un groupe g qui contient a et b.
Toile exemple() => Toile.vide
    .avecElement(
      const ElementGroupe(
        id: 'g',
        x: -20,
        y: -20,
        largeur: 300,
        hauteur: 140,
        libelle: 'Groupe',
      ),
    )
    .avecElement(carte('a', 0, 0))
    .avecElement(carte('b', 150, 0))
    .avecElement(carte('c', 400, 200))
    .avecConnexion(const ConnexionToile(id: 'ab', de: 'a', vers: 'b'))
    .avecConnexion(const ConnexionToile(id: 'bc', de: 'b', vers: 'c'));

void main() {
  group('Quadtree', () {
    test('mêmes résultats qu’une recherche exhaustive', () {
      final math.Random r = math.Random(3);
      final List<(int, Rect)> elements = <(int, Rect)>[
        for (int i = 0; i < 2000; i++)
          (
            i,
            Rect.fromLTWH(
              r.nextDouble() * 20000 - 10000,
              r.nextDouble() * 20000 - 10000,
              50 + r.nextDouble() * 400,
              40 + r.nextDouble() * 300,
            ),
          ),
      ];
      final Quadtree<int> q = Quadtree<int>(elements);
      expect(q.length, 2000);
      for (int k = 0; k < 50; k++) {
        final Rect zone = Rect.fromLTWH(
          r.nextDouble() * 20000 - 10000,
          r.nextDouble() * 20000 - 10000,
          r.nextDouble() * 3000,
          r.nextDouble() * 3000,
        );
        final List<int> attendus = <int>[
          for (final (int i, Rect x) in elements)
            if (x.left <= zone.right &&
                zone.left <= x.right &&
                x.top <= zone.bottom &&
                zone.top <= x.bottom)
              i,
        ];
        expect(q.chercher(zone), attendus);
      }
    });

    test('point : de l’élément du dessus au plus bas', () {
      final Quadtree<String> q = Quadtree<String>(<(String, Rect)>[
        ('fond', const Rect.fromLTWH(0, 0, 100, 100)),
        ('dessus', const Rect.fromLTWH(10, 10, 20, 20)),
      ]);
      expect(q.sous(const Offset(15, 15)), <String>['dessus', 'fond']);
      expect(q.sous(const Offset(90, 90)), <String>['fond']);
      expect(q.sous(const Offset(500, 500)), isEmpty);
      expect(
        Quadtree<String>(<(String, Rect)>[]).chercher(Rect.largest),
        isEmpty,
      );
    });
  });

  group('Caméra', () {
    test('zoom borné de 10 % à 400 %, point sous le pointeur immobile', () {
      const CameraToile c = CameraToile();
      expect(c.zoomer(100, Offset.zero).echelle, 4);
      expect(c.zoomer(0.0001, Offset.zero).echelle, 0.1);
      final CameraToile z = c.zoomer(2, const Offset(50, 40));
      expect(
        z.versEcran(c.versMonde(const Offset(50, 40))),
        const Offset(50, 40),
      );
      expect(z.detaillee, isTrue);
      expect(c.aEchelle(0.2, Offset.zero).detaillee, isFalse);
    });

    test('tout voir : la zone est centrée et entière à l’écran', () {
      const Rect monde = Rect.fromLTWH(-1000, 0, 4000, 1000);
      const Size ecran = Size(1000, 800);
      final CameraToile c = CameraToile.cadrer(monde, ecran);
      final Rect e = c.rectVersEcran(monde);
      expect(e.left, greaterThanOrEqualTo(0));
      expect(e.right, lessThanOrEqualTo(1000));
      expect(e.center.dx, closeTo(500, 0.01));
    });
  });

  group('Géométrie', () {
    test('alignements', () {
      final List<ElementToile> l = <ElementToile>[
        carte('a', 0, 0),
        carte('b', 50, 100, l: 200),
      ];
      expect(
        GeometrieToile.aligner(
          l,
          Alignement.droite,
        ).map((ElementToile e) => e.x),
        <num>[150, 50],
      );
      expect(
        GeometrieToile.aligner(l, Alignement.haut).map((ElementToile e) => e.y),
        <num>[0, 0],
      );
      expect(
        GeometrieToile.aligner(
          l,
          Alignement.centreHorizontal,
        ).map((ElementToile e) => e.x + e.largeur / 2),
        <num>[125, 125],
      );
    });

    test('grille magnétique et coordonnées entières', () {
      expect(GeometrieToile.arrondir(31.4), 31);
      expect(GeometrieToile.arrondir(31.4, grille: true), 40);
      final ElementToile r = GeometrieToile.redimensionner(
        carte('a', 0, 0),
        const Offset(10, 5),
      );
      expect(r.largeur, GeometrieToile.largeurMin);
      expect(r.hauteur, GeometrieToile.hauteurMin);
    });

    test('copie : nouveaux ids, flèches internes seulement', () {
      final Toile t = exemple();
      final (
        List<ElementToile> e,
        List<ConnexionToile> c,
      ) = GeometrieToile.copier(
        <ElementToile>[t.element('a')!, t.element('b')!],
        t.connexions,
        const Offset(10, 10),
      );
      expect(
        e.map((ElementToile x) => x.id).toSet().intersection(<String>{
          'a',
          'b',
        }),
        isEmpty,
      );
      expect(e.first.x, 10);
      expect(c, hasLength(1)); // a→b, pas b→c
      expect(c.single.de, e.first.id);
      expect(GeometrieToile.nouvelId(), matches(RegExp(r'^[0-9a-f]{16}$')));
    });
  });

  group('Commandes et historique', () {
    test('supprimer puis annuler : ordre et flèches restaurés', () {
      final Toile t = exemple();
      final HistoriqueToile h = HistoriqueToile();
      final Toile s = h.executer(t, SupprimerContenu.depuis(t, <String>{'b'}));
      expect(s.elements.map((ElementToile e) => e.id), <String>['g', 'a', 'c']);
      expect(s.connexions, isEmpty);
      final Toile a = h.annuler(s);
      expect(a.elements.map((ElementToile e) => e.id), <String>[
        'g',
        'a',
        'b',
        'c',
      ]);
      expect(a.connexions.map((ConnexionToile c) => c.id), <String>[
        'ab',
        'bc',
      ]);
      expect(h.peutRetablir, isTrue);
      expect(h.retablir(a).elements, hasLength(3));
    });

    test('une nouvelle commande vide la pile « rétablir »', () {
      final HistoriqueToile h = HistoriqueToile();
      Toile t = h.executer(
        exemple(),
        AjouterContenu(elements: <ElementToile>[carte('d', 0, 0)]),
      );
      t = h.annuler(t);
      t = h.executer(
        t,
        AjouterContenu(elements: <ElementToile>[carte('e', 0, 0)]),
      );
      expect(h.peutRetablir, isFalse);
      expect(t.element('e'), isNotNull);
    });
  });

  group('Éditeur', () {
    late List<Toile> ecrites;
    EditeurToile editeur({Toile? toile, bool echec = false}) {
      ecrites = <Toile>[];
      return EditeurToile(
        toile: toile ?? exemple(),
        enregistrer: (Toile t) async {
          if (echec) {
            return const Echec<Toile>(
              EchecFichier(message: 'disque plein', chemin: 'x'),
            );
          }
          ecrites.add(t);
          return Succes<Toile>(
            SerialiseurToile.lire(
              SerialiseurToile.ecrire(t),
              chemin: 'x.canvas',
            ).valeurOuNull!,
          );
        },
      );
    }

    test('glisser : aperçu pendant le geste, UNE commande à la fin', () {
      final EditeurToile e = editeur()
        ..selectionner('c')
        ..commencerGlissement()
        ..glisser(const Offset(10, 0))
        ..glisser(const Offset(33.4, -12.6));
      // Pas encore dans la toile : seulement dans l'affichage.
      expect(e.element('c')!.x, 400);
      expect(e.rectAffiche(e.element('c')!).left, closeTo(433.4, 0.001));
      e.finirGlissement();
      expect(e.element('c')!.x, 433); // entier (JSON Canvas)
      expect(e.element('c')!.y, 187);
      e.annuler();
      expect(e.element('c')!.x, 400);
      e.dispose();
    });

    test('déplacer un groupe déplace son contenu', () {
      final EditeurToile e = editeur()
        ..selectionner('g')
        ..commencerGlissement()
        ..glisser(const Offset(100, 50))
        ..finirGlissement();
      expect(e.element('a')!.x, 100);
      expect(e.element('b')!.y, 50);
      expect(e.element('c')!.x, 400, reason: 'hors du groupe');
      e.dispose();
    });

    test('grille magnétique : déplacement au pas de 20', () {
      final EditeurToile e = editeur()
        ..grille = true
        ..selectionner('c')
        ..commencerGlissement()
        ..glisser(const Offset(13, 29))
        ..finirGlissement();
      expect(e.element('c')!.x, 420);
      expect(e.element('c')!.y, 220);
      e.dispose();
    });

    test('redimensionner, lasso, tout sélectionner, aligner', () {
      final EditeurToile e = editeur()
        ..selectionner('c')
        ..commencerRedimensionnement('c')
        ..redimensionner(const Offset(700.6, 500))
        ..finirRedimensionnement();
      expect(e.element('c')!.largeur, 301);
      expect(e.element('c')!.hauteur, 300);

      // Lasso : seulement les éléments ENTIÈREMENT dedans.
      e
        ..commencerLasso(const Offset(-5, -5))
        ..etendreLasso(const Offset(300, 100))
        ..finirLasso();
      expect(e.selection, <String>{'a', 'b'});

      e.aligner(Alignement.bas);
      expect(e.element('a')!.y, e.element('b')!.y);
      e.toutSelectionner();
      expect(e.selection, hasLength(4));
      e.dispose();
    });

    test('supprimer, dupliquer, copier-coller (JSON Canvas ou texte)', () {
      final EditeurToile e = editeur()
        ..selectionner('b')
        ..supprimerSelection();
      expect(e.toile.connexions, isEmpty);
      e.annuler();
      expect(e.toile.connexions, hasLength(2));

      e
        ..selectionner('a')
        ..selectionner('b', basculer: true)
        ..dupliquer();
      expect(e.toile.elements, hasLength(6));
      expect(e.toile.connexions, hasLength(3)); // copie de a→b

      e
        ..selectionner('a')
        ..selectionner('b', basculer: true);
      final String presse = e.copier()!;
      final Map<String, Object?> json =
          jsonDecode(presse) as Map<String, Object?>;
      expect(json['nodes'], hasLength(2));
      expect(json['edges'], hasLength(1));
      expect(e.coller(presse, const Offset(1000, 1000)), 2);
      expect(e.toile.elements, hasLength(8));
      expect(
        GeometrieToile.bornes(e.elementsSelectionnes)!.center,
        const Offset(1000, 1000),
      );
      // Texte ordinaire : une carte texte.
      expect(e.coller('Une idée', Offset.zero), 1);
      expect((e.elementsSelectionnes.single as ElementTexte).texte, 'Une idée');
      e.dispose();
    });

    test('clic : carte de préférence au groupe', () {
      final EditeurToile e = editeur();
      expect(e.elementSous(const Offset(10, 10)), 'a');
      expect(e.elementSous(const Offset(-10, -10)), 'g');
      expect(e.elementSous(const Offset(-500, -500)), isNull);
      e.dispose();
    });

    test('sauvegarde automatique 2 s après la DERNIÈRE modification', () {
      fakeAsync((FakeAsync temps) {
        final EditeurToile e = editeur()
          ..selectionner('c')
          ..decaler(const Offset(10, 0));
        temps.elapse(const Duration(milliseconds: 1500));
        e.decaler(const Offset(10, 0));
        temps.elapse(const Duration(milliseconds: 1500));
        expect(ecrites, isEmpty);
        expect(e.etatSauvegarde, EtatSauvegardeToile.enAttente);
        temps.elapse(const Duration(milliseconds: 600));
        expect(ecrites, hasLength(1));
        expect(e.etatSauvegarde, EtatSauvegardeToile.aJour);
        expect(e.modifiee, isFalse);
        expect(e.element('c')!.x, 420);
        e.dispose();
      });
    });

    test('échec d’écriture : signalé, modifications gardées', () {
      fakeAsync((FakeAsync temps) {
        final EditeurToile e = editeur(echec: true)
          ..selectionner('a')
          ..supprimerSelection();
        temps.elapse(const Duration(seconds: 3));
        expect(e.etatSauvegarde, EtatSauvegardeToile.echec);
        expect(e.echec, isNotNull);
        expect(e.modifiee, isTrue);
        expect(e.remplacer(exemple()), isFalse, reason: 'rien n’est perdu');
        e.dispose();
      });
    });

    test('fermeture : les modifications en attente sont écrites', () async {
      editeur()
        ..selectionner('a')
        ..supprimerSelection()
        ..dispose();
      await Future<void>.delayed(Duration.zero);
      expect(ecrites, hasLength(1));
      expect(ecrites.single.element('a'), isNull);
    });

    test('hauteur automatique des cartes de fiche : hors historique, '
        'enregistrée', () {
      fakeAsync((FakeAsync temps) {
        final EditeurToile e = editeur(
          toile: exemple().avecElement(
            const ElementFichier(
              id: 'f',
              x: 0,
              y: 300,
              largeur: 320,
              hauteur: 400,
              fichier: 'Personnages/Soundiata.md',
            ),
          ),
        );
        int? ideale(ElementFichier f) => f.id == 'f' ? 150 : null;
        e.ajusterHauteursFiches(ideale);
        expect(e.element('f')!.hauteur, 150);
        expect(e.element('a')!.hauteur, 60, reason: 'cartes de texte intactes');
        expect(e.historique.peutAnnuler, isFalse);
        expect(e.modifiee, isTrue);
        temps.elapse(const Duration(seconds: 3));
        expect(ecrites.single.element('f')!.hauteur, 150);

        // Déjà à la bonne hauteur : rien ne change, rien n'est réécrit.
        e.ajusterHauteursFiches(ideale);
        temps.elapse(const Duration(seconds: 3));
        expect(ecrites, hasLength(1));
        e.dispose();
      });
    });
  });
}
