import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';
import 'package:projet_univers/features/espace/application/onglets_controleur.dart';
import 'package:projet_univers/features/espace/domain/explorateur.dart';
import 'package:projet_univers/features/espace/presentation/palette_commandes.dart';
import 'package:projet_univers/features/recherche/domain/resultat_recherche.dart';
import 'package:projet_univers/features/tags/domain/arbre_tags.dart';

ResumeFiche f(
  String chemin, {
  String type = 'note',
  List<String> tags = const <String>[],
  int jour = 1,
}) => ResumeFiche(
  id: chemin,
  type: type,
  titre: chemin.split('/').last.replaceAll('.md', ''),
  chemin: chemin,
  tags: tags,
  modifieLe: DateTime.utc(2026, 11, jour),
);

void main() {
  group('RequeteFts', () {
    test('mots en préfixe, tous requis', () {
      expect(RequeteFts.depuisSaisie('Bataille kiri'), '"Bataille"* "kiri"*');
    });

    test('ponctuation et opérateurs neutralisés', () {
      expect(
        RequeteFts.depuisSaisie('"roi" AND (NEAR*)'),
        '"roi"* "AND"* "NEAR"*',
      );
      expect(RequeteFts.depuisSaisie("l'or"), '"l"* "or"*');
      expect(RequeteFts.depuisSaisie(' *** '), isNull);
      expect(RequeteFts.depuisSaisie(''), isNull);
    });

    test('lettres accentuées et écritures diverses gardées', () {
      expect(RequeteFts.depuisSaisie('épopée ߊߓߊ'), '"épopée"* "ߊߓߊ"*');
    });
  });

  test('Surlignage : découpe des passages marqués', () {
    const String t = 'Le \u0001roi\u0002 et la \u0001reine\u0002.';
    expect(Surlignage.morceaux(t), <(String, bool)>[
      ('Le ', false),
      ('roi', true),
      (' et la ', false),
      ('reine', true),
      ('.', false),
    ]);
    expect(Surlignage.nettoyer(t), 'Le roi et la reine.');
  });

  group('ArbreTags', () {
    test('hiérarchie, intermédiaires créés, comptes sans doublon', () {
      final List<NoeudTag> arbre = ArbreTags.construire(<String, Set<String>>{
        'arc/guerre/kirina': <String>{'a', 'b'},
        'arc/guerre': <String>{'a'},
        'arc/exil': <String>{'c'},
        'brouillon': <String>{'a'},
      });
      expect(arbre.map((NoeudTag n) => n.nom), <String>['arc', 'brouillon']);
      final NoeudTag arc = arbre.first;
      expect(arc.direct, 0);
      expect(arc.total, 3); // a, b, c — a n'est compté qu'une fois.
      expect(arc.enfants.map((NoeudTag n) => n.chemin), <String>[
        'arc/exil',
        'arc/guerre',
      ]);
      final NoeudTag guerre = arc.enfants[1];
      expect(guerre.direct, 1);
      expect(guerre.total, 2);
      expect(guerre.enfants.single.chemin, 'arc/guerre/kirina');
    });

    test('correspondance d’un tag et de ses sous-tags', () {
      expect(ArbreTags.correspond('arc/guerre', 'arc'), isTrue);
      expect(ArbreTags.correspond('arc', 'arc'), isTrue);
      expect(ArbreTags.correspond('archives', 'arc'), isFalse);
    });
  });

  group('Explorateur', () {
    final List<ResumeFiche> fiches = <ResumeFiche>[
      f('Personnages/Zoro.md', type: 'personnage', jour: 3),
      f('Personnages/Ève.md', type: 'personnage'),
      f('Lieux/Mali/Djenné.md', type: 'lieu', jour: 5),
      f('Racine.md'),
    ];

    test('filtre par titre (casse et accents ignorés) et par type', () {
      expect(
        Explorateur.filtrer(
          fiches,
          texte: 'eve',
        ).map((ResumeFiche e) => e.titre),
        <String>['Ève'],
      );
      expect(
        Explorateur.filtrer(fiches, types: <String>{'lieu'}).single.titre,
        'Djenné',
      );
    });

    test('tris', () {
      expect(
        Explorateur.trier(
          fiches,
          TriFiches.titre,
        ).map((ResumeFiche e) => e.titre),
        <String>['Djenné', 'Ève', 'Racine', 'Zoro'],
      );
      expect(Explorateur.trier(fiches, TriFiches.recent).first.titre, 'Djenné');
      expect(
        Explorateur.trier(
          fiches,
          TriFiches.type,
        ).map((ResumeFiche e) => e.type),
        <String>['lieu', 'note', 'personnage', 'personnage'],
      );
    });

    test('arbre des dossiers, dossiers vides compris', () {
      final NoeudDossier racine = Explorateur.arbre(<String>[
        'Notes',
        'Lieux',
      ], fiches);
      expect(racine.fiches.single.titre, 'Racine');
      expect(racine.sousDossiers.map((NoeudDossier d) => d.chemin), <String>[
        'Lieux',
        'Notes',
        'Personnages',
      ]);
      final NoeudDossier lieux = racine.sousDossiers.first;
      expect(lieux.fiches, isEmpty);
      expect(lieux.sousDossiers.single.chemin, 'Lieux/Mali');
      expect(lieux.total, 1);
      expect(racine.total, 4);
    });
  });

  group('Palette de commandes', () {
    final List<NomFiche> noms = <NomFiche>[
      const NomFiche(nom: 'Zoro', titre: 'Zoro', chemin: 'P/Zoro.md'),
      const NomFiche(nom: 'Zorobabel', titre: 'Zorobabel', chemin: 'P/Z.md'),
    ];
    final List<ActionPalette> actions = <ActionPalette>[
      ActionPalette(libelle: 'Nouvelle fiche', icone: Icons.add, lancer: () {}),
      ActionPalette(
        libelle: 'Exporter en ZIP',
        icone: Icons.archive,
        lancer: () {},
      ),
    ];

    test('fiches d’abord, puis « Créer » si absente, puis actions', () {
      final List<ChoixPalette> e = PaletteCommandes.elements(
        'zor',
        noms,
        actions,
      );
      expect(e[0], isA<OuvrirFiche>());
      expect((e[0] as OuvrirFiche).nom.nom, 'Zoro');
      expect(e[1], isA<OuvrirFiche>());
      expect(e[2], isA<CreerFiche>());
      expect(e, hasLength(3));
    });

    test('pas de « Créer » si le nom existe exactement', () {
      expect(
        PaletteCommandes.elements(
          'zoro',
          noms,
          actions,
        ).whereType<CreerFiche>(),
        isEmpty,
      );
    });

    test('actions filtrées par libellé', () {
      final List<ChoixPalette> e = PaletteCommandes.elements(
        'export',
        noms,
        actions,
      );
      expect(
        e.whereType<LancerAction>().map((LancerAction a) => a.action.libelle),
        <String>['Exporter en ZIP'],
      );
      expect(
        PaletteCommandes.elements('', noms, actions).whereType<LancerAction>(),
        hasLength(2),
      );
    });
  });

  group('Onglets', () {
    late ProviderContainer c;
    setUp(() => c = ProviderContainer());
    tearDown(() => c.dispose());

    test('ouvrir, réactiver, fermer, remplacer', () {
      final Onglets o = c.read(ongletsProvider.notifier)
        ..ouvrir('a.md')
        ..ouvrir('b.md')
        ..ouvrir('a.md');
      expect(c.read(ongletsProvider).chemins, <String>['a.md', 'b.md']);
      expect(c.read(ongletsProvider).actif, 'a.md');

      o.fermer('a.md');
      expect(c.read(ongletsProvider).actif, 'b.md');
      o
        ..remplacer('b.md', 'B.md')
        ..afficherSection();
      expect(
        c.read(ongletsProvider),
        const EtatOnglets(chemins: <String>['B.md']),
      );
      o.fermer('B.md');
      expect(c.read(ongletsProvider), const EtatOnglets());
    });

    test('au plus ${Onglets.maximum} onglets : le plus ancien se ferme', () {
      final Onglets o = c.read(ongletsProvider.notifier);
      for (int i = 0; i < Onglets.maximum + 3; i++) {
        o.ouvrir('$i.md');
      }
      final EtatOnglets e = c.read(ongletsProvider);
      expect(e.chemins, hasLength(Onglets.maximum));
      expect(e.chemins.first, '3.md');
      expect(e.actif, '${Onglets.maximum + 2}.md');
    });
  });
}
