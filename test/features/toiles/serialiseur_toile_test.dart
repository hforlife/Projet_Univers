// Critère du lot V2-1 (format) : une toile d'Obsidian s'ouvre et se
// réenregistre sans perdre un seul champ ; une toile créée ici est une
// toile JSON Canvas valide (donc lisible par Obsidian).
import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/toiles/data/serialiseur_toile.dart';
import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';

const String dossier = 'test/fixtures/toiles_obsidian';
const DeepCollectionEquality egal = DeepCollectionEquality();

List<File> fixtures() =>
    Directory(dossier).listSync().whereType<File>().toList()
      ..sort((File a, File b) => a.path.compareTo(b.path));

Toile lire(String texte, [String chemin = 'x.canvas']) =>
    SerialiseurToile.lire(texte, chemin: chemin).valeurOuNull!;

/// Vérifie qu'un objet respecte JSON Canvas 1.0 (https://jsoncanvas.org).
List<String> erreursJsonCanvas(Object? json) {
  final List<String> e = <String>[];
  if (json is! Map<String, Object?>) return <String>['pas un objet'];
  final Set<String> ids = <String>{};
  for (final Object? n in (json['nodes'] as List<Object?>?) ?? <Object?>[]) {
    if (n is! Map<String, Object?>) {
      e.add('nœud non objet');
      continue;
    }
    if (n['id'] is! String) e.add('id manquant');
    ids.add('${n['id']}');
    for (final String c in <String>['x', 'y', 'width', 'height']) {
      if (n[c] is! int) e.add('${n['id']} : $c non entier');
    }
    switch (n['type']) {
      case 'text':
        if (n['text'] is! String) e.add('${n['id']} : text manquant');
      case 'file':
        if (n['file'] is! String) e.add('${n['id']} : file manquant');
      case 'link':
        if (n['url'] is! String) e.add('${n['id']} : url manquante');
      case 'group':
        break;
      default:
        e.add('${n['id']} : type inconnu ${n['type']}');
    }
    final Object? c = n['color'];
    if (c != null &&
        (c is! String || !RegExp(r'^([1-6]|#[0-9A-Fa-f]{6})$').hasMatch(c))) {
      e.add('${n['id']} : couleur invalide');
    }
  }
  for (final Object? a in (json['edges'] as List<Object?>?) ?? <Object?>[]) {
    if (a is! Map<String, Object?>) {
      e.add('flèche non objet');
      continue;
    }
    if (!ids.contains(a['fromNode']) || !ids.contains(a['toNode'])) {
      e.add('${a['id']} : extrémité inconnue');
    }
    for (final String c in <String>['fromSide', 'toSide']) {
      if (a[c] != null &&
          !<String>['top', 'right', 'bottom', 'left'].contains(a[c])) {
        e.add('${a['id']} : $c invalide');
      }
    }
  }
  return e;
}

void main() {
  group('Aller-retour sur 10 toiles Obsidian', () {
    test('il y a bien 10 toiles de démonstration', () {
      expect(fixtures(), hasLength(10));
    });

    for (final File f in fixtures()) {
      final String nom = p.basename(f.path);

      test('$nom : relue puis réécrite sans changement → octet pour octet', () {
        final String texte = f.readAsStringSync();
        expect(SerialiseurToile.ecrire(lire(texte, nom)), texte);
      });

      test('$nom : une modification ne perd aucun autre champ', () {
        final String texte = f.readAsStringSync();
        final Toile t = lire(texte, nom);
        final Map<String, Object?> avant =
            jsonDecode(texte) as Map<String, Object?>;

        // On déplace le premier élément et on renomme la première flèche.
        Toile modifiee = t;
        if (t.elements.isNotEmpty) {
          final ElementToile e = t.elements.first;
          modifiee = modifiee.avecElement(e.avecGeometrie(x: 4242));
        }
        if (t.connexions.isNotEmpty) {
          modifiee = modifiee.avecConnexion(
            t.connexions.first.avec(libelle: 'renommée'),
          );
        }
        final String ecrit = SerialiseurToile.ecrire(modifiee);
        final Map<String, Object?> apres =
            jsonDecode(ecrit) as Map<String, Object?>;

        // Clés de premier niveau : mêmes clés, même ordre ; les champs
        // inconnus (metadata…) sont identiques.
        expect(apres.keys.toList(), avant.keys.toList());
        for (final String k in avant.keys) {
          if (k == 'nodes' || k == 'edges') continue;
          expect(egal.equals(apres[k], avant[k]), isTrue, reason: k);
        }

        void comparer(String cle, Set<String> modifiees, int indexModifie) {
          final List<Object?> a = (avant[cle] as List<Object?>?) ?? <Object?>[];
          final List<Object?> b = (apres[cle] as List<Object?>?) ?? <Object?>[];
          // Objets valides d'abord, illisibles conservés en fin de liste.
          final List<Object?> attendus = <Object?>[
            ...a.whereType<Map<String, Object?>>(),
            ...a.where((Object? x) => x is! Map<String, Object?>),
          ];
          expect(b, hasLength(attendus.length), reason: '$nom $cle');
          for (int i = 0; i < attendus.length; i++) {
            final Object? x = attendus[i];
            final Object? y = b[i];
            if (x is! Map<String, Object?> || y is! Map<String, Object?>) {
              expect(y, x, reason: '$nom $cle[$i]');
              continue;
            }
            // Même ordre des clés d'origine (nouvelles clés à la fin).
            expect(
              y.keys.take(x.length).toList(),
              x.keys.toList(),
              reason: '$nom $cle[$i] : ordre des clés',
            );
            for (final String k in x.keys) {
              if (i == indexModifie && modifiees.contains(k)) continue;
              expect(
                egal.equals(y[k], x[k]),
                isTrue,
                reason: '$nom $cle[$i].$k : ${x[k]} → ${y[k]}',
              );
            }
          }
        }

        // Le déplacement réécrit x (même s'il était invalide : c'est une
        // modification voulue) ; tout le reste est identique.
        comparer('nodes', <String>{'x'}, 0);
        comparer('edges', <String>{'label'}, 0);
        if (t.elements.isNotEmpty) {
          final Map<String, Object?> premier =
              (apres['nodes']! as List<Object?>).first! as Map<String, Object?>;
          expect(premier['x'], 4242);
        }
        // Mise en forme et fins de ligne d'Obsidian conservées.
        expect(ecrit.contains('\r\n'), texte.contains('\r\n'), reason: nom);
        if (texte.length > 2) expect(ecrit, contains('\n\t'));
      });
    }
  });

  group('Lecture', () {
    test('types de cartes (classes scellées)', () {
      final Toile t = lire(
        File('$dossier/05 Galerie.canvas').readAsStringSync(),
      );
      expect(t.elements[0], isA<ElementImage>());
      expect(t.elements[1], isA<ElementImage>()); // .JPG
      expect(t.elements[2], isA<ElementTexte>());

      final Toile perso = lire(
        File('$dossier/02 Personnages.canvas').readAsStringSync(),
      );
      final ElementFichier sogolon = perso.elements[1] as ElementFichier;
      expect(sogolon.fichier, 'Personnages/Sogolon.md');
      expect(sogolon.sousChemin, '#Enfance');
      expect(sogolon.couleur?.prefinie, 6);
      final ConnexionToile c = perso.connexions.first;
      expect(c.coteDe, CoteToile.gauche);
      expect(c.libelle, 'mère de');

      final Toile groupes = lire(
        File('$dossier/03 Royaumes.canvas').readAsStringSync(),
      );
      final ElementGroupe g = groupes.elements.first as ElementGroupe;
      expect(g.libelle, 'Empire du Mali');
      expect(g.styleFond, StyleFondGroupe.couvrir);

      final Toile portail = lire(
        File('$dossier/07 Portail.canvas').readAsStringSync(),
      );
      expect(portail.elements.first, isA<ElementInconnu>());
      expect((portail.elements.first as ElementInconnu).codeType, 'portal');

      final Toile abimee = lire(
        File('$dossier/08 Abîmée.canvas').readAsStringSync(),
      );
      expect(abimee.elements.first.invalides, <String>{'x', 'color'});
      expect(abimee.connexions.first.invalides, <String>{'fromSide', 'toEnd'});
    });

    test('JSON invalide ou non objet : échec clair', () {
      expect(
        SerialiseurToile.lire('{"nodes": [', chemin: 'a.canvas').failureOuNull,
        isNotNull,
      );
      expect(
        SerialiseurToile.lire('[1, 2]', chemin: 'a.canvas').failureOuNull,
        isNotNull,
      );
      expect(
        SerialiseurToile.lire('{"nodes": 3}', chemin: 'a.canvas').failureOuNull,
        isNotNull,
      );
      // Fichier vide : toile vide (Obsidian en crée parfois).
      expect(lire('').elements, isEmpty);
    });
  });

  group('Toile créée ici', () {
    test('JSON Canvas valide, nos champs préfixés univers_', () {
      final Toile t = Toile.vide
          .avecElement(
            const ElementFichier(
              id: 'f1',
              x: 0,
              y: 0,
              largeur: 260,
              hauteur: 140,
              fichier: 'Personnages/Monkey D. Luffy.md',
              entiteId: '01JF8Z3K2M9X0Q7T4B6N5R1C8D',
            ),
          )
          .avecElement(
            const ElementTexte(
              id: 't1',
              x: 400,
              y: 0,
              largeur: 220,
              hauteur: 80,
              texte: 'Coalition de Joy Boy',
              couleur: CouleurToile('5'),
            ),
          )
          .avecElement(
            const ElementGroupe(
              id: 'g1',
              x: -50,
              y: 300,
              largeur: 600,
              hauteur: 300,
              libelle: "Géants d'Elbaph",
            ),
          )
          .avecElement(
            const ElementLien(
              id: 'l1',
              x: 700,
              y: 0,
              largeur: 300,
              hauteur: 200,
              url: 'https://jsoncanvas.org',
            ),
          )
          .avecConnexion(
            const ConnexionToile(
              id: 'e1',
              de: 'f1',
              vers: 't1',
              libelle: 'allié de',
              relation: 'allie_de',
              coteDe: CoteToile.droite,
              coteVers: CoteToile.gauche,
            ),
          );
      final String texte = SerialiseurToile.ecrire(t);
      final Object? json = jsonDecode(texte);
      expect(erreursJsonCanvas(json), isEmpty);
      final Map<String, Object?> carte =
          ((json! as Map<String, Object?>)['nodes']! as List<Object?>).first!
              as Map<String, Object?>;
      expect(carte['univers_entite_id'], '01JF8Z3K2M9X0Q7T4B6N5R1C8D');
      final Map<String, Object?> fleche =
          ((json as Map<String, Object?>)['edges']! as List<Object?>).first!
              as Map<String, Object?>;
      expect(fleche['univers_relation'], 'allie_de');
      // Tous nos champs propres sont préfixés.
      final Set<String> standard = <String>{
        'id', 'type', 'x', 'y', 'width', 'height', 'color', 'text', 'file', //
        'subpath', 'url', 'label', 'background', 'backgroundStyle',
        'fromNode', 'toNode', 'fromSide', 'toSide', 'fromEnd', 'toEnd',
      };
      for (final Object? o in <Object?>[
        ...(json['nodes']! as List<Object?>),
        ...(json['edges']! as List<Object?>),
      ]) {
        for (final String k in (o! as Map<String, Object?>).keys) {
          expect(
            standard.contains(k) || k.startsWith('univers_'),
            isTrue,
            reason: k,
          );
        }
      }
      // Relue : même modèle.
      final Toile relue = lire(texte);
      expect(relue.elements.map((ElementToile e) => e.runtimeType), <Type>[
        ElementFichier,
        ElementTexte,
        ElementGroupe,
        ElementLien,
      ]);
      expect(relue.connexions.single.relation, 'allie_de');
      // Une toile vide d'ici : les deux listes, comme Obsidian.
      expect(
        SerialiseurToile.ecrire(Toile.vide),
        '{\n\t"nodes":[],\n\t"edges":[]\n}',
      );
    });

    test('les toiles d’Obsidian valides restent valides après réécriture', () {
      for (final String nom in <String>[
        '01 Idées en vrac.canvas',
        '02 Personnages.canvas',
        '03 Royaumes.canvas',
        '04 Sources.canvas',
        '05 Galerie.canvas',
      ]) {
        final Toile t = lire(File('$dossier/$nom').readAsStringSync());
        final Toile m = t.avecElement(t.elements.first.avecGeometrie(y: 777));
        expect(
          erreursJsonCanvas(jsonDecode(SerialiseurToile.ecrire(m))),
          isEmpty,
          reason: nom,
        );
      }
    });
  });

  group('Fichier déplacé ou renommé', () {
    test('cartes, images et liens des cartes texte mis à jour', () {
      final Toile t = Toile.vide
          .avecElement(
            const ElementFichier(
              id: 'a',
              x: 0,
              y: 0,
              largeur: 10,
              hauteur: 10,
              fichier: 'Personnages/Sogolon.md',
            ),
          )
          .avecElement(
            const ElementFichier(
              id: 'b',
              x: 0,
              y: 0,
              largeur: 10,
              hauteur: 10,
              fichier: 'Personnages/Autre.md',
            ),
          )
          .avecElement(
            const ElementTexte(
              id: 'c',
              x: 0,
              y: 0,
              largeur: 10,
              hauteur: 10,
              texte: 'Voir [[Sogolon]] et [[Autre]].',
            ),
          );
      final (Toile m, int n) = t.apresDeplacement(
        'personnages/sogolon.md',
        'Personnages/Sogolon Kédjou.md',
        cibleDe: (LienTrouve l) =>
            l.cible == 'Sogolon' ? 'Sogolon Kédjou' : null,
      );
      expect(n, 2);
      expect(
        (m.element('a')! as ElementFichier).fichier,
        'Personnages/Sogolon Kédjou.md',
      );
      expect(
        (m.element('b')! as ElementFichier).fichier,
        'Personnages/Autre.md',
      );
      expect(
        (m.element('c')! as ElementTexte).texte,
        'Voir [[Sogolon Kédjou]] et [[Autre]].',
      );
      // Rien à faire : la même toile.
      expect(identical(t.apresDeplacement('X.md', 'Y.md').$1, t), isTrue);
    });

    test('retirer un élément retire ses flèches', () {
      final Toile t = lire(
        File('$dossier/02 Personnages.canvas').readAsStringSync(),
      ).sansElement('n1');
      expect(t.elements, hasLength(2));
      expect(t.connexions, isEmpty);
    });
  });

  test('Résultat de lecture : Succes / Echec', () {
    expect(
      SerialiseurToile.lire('{}', chemin: 'a.canvas'),
      isA<Succes<Toile>>(),
    );
  });
}
