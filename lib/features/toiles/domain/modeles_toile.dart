import 'dart:math' as math;

import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/geometrie_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';

/// Modèles de toiles prêts à l'emploi : des cartes texte à remplacer
/// par ses propres fiches et idées.
enum ModeleToile {
  alliances(code: 'alliances'),
  genealogie(code: 'genealogie'),
  troisActes(code: 'trois_actes'),
  voyageHeros(code: 'voyage_heros'),
  conflitFactions(code: 'conflit_factions');

  new({required this.code});

  final String code;

  /// Toile du modèle (identifiants neufs à chaque appel).
  Toile construire() => switch (this) {
    ModeleToile.alliances => _alliances(),
    ModeleToile.genealogie => _genealogie(),
    ModeleToile.troisActes => _troisActes(),
    ModeleToile.voyageHeros => _voyageHeros(),
    ModeleToile.conflitFactions => _conflitFactions(),
  };
}

/// Petit assembleur de toile.
class _Construction {
  final List<ElementToile> elements = <ElementToile>[];
  final List<ConnexionToile> connexions = <ConnexionToile>[];

  String carte(
    String texte,
    num x,
    num y, {
    num l = 260,
    num h = 130,
    String? couleur,
  }) {
    final String id = GeometrieToile.nouvelId();
    elements.add(
      ElementTexte(
        id: id,
        x: x,
        y: y,
        largeur: l,
        hauteur: h,
        texte: texte,
        couleur: couleur == null ? null : CouleurToile(couleur),
      ),
    );
    return id;
  }

  void groupe(String libelle, num x, num y, num l, num h, {String? couleur}) {
    elements.add(
      ElementGroupe(
        id: GeometrieToile.nouvelId(),
        x: x,
        y: y,
        largeur: l,
        hauteur: h,
        libelle: libelle,
        couleur: couleur == null ? null : CouleurToile(couleur),
      ),
    );
  }

  void fleche(String de, String vers, {String? libelle, String? couleur}) {
    connexions.add(
      ConnexionToile(
        id: GeometrieToile.nouvelId(),
        de: de,
        vers: vers,
        libelle: libelle,
        couleur: couleur == null ? null : CouleurToile(couleur),
      ),
    );
  }

  Toile get toile => Toile(elements: elements, connexions: connexions);
}

Toile _alliances() {
  final _Construction c = _Construction();
  final String centre = c.carte(
    '# Ma faction\nRemplace cette carte par la fiche de la faction '
    '(glisse-la depuis le panneau des fiches).',
    0,
    0,
    l: 320,
    h: 160,
    couleur: '2',
  );
  c
    ..groupe('Alliés', -760, -260, 560, 680, couleur: '4')
    ..groupe('Rivaux', 520, -260, 560, 680, couleur: '1')
    ..groupe('Neutres', -260, 340, 840, 300, couleur: '5');
  for (int i = 0; i < 3; i++) {
    c
      ..fleche(
        centre,
        c.carte('Allié ${i + 1}', -700, -200 + i * 200),
        libelle: 'allié de',
        couleur: '4',
      )
      ..fleche(
        centre,
        c.carte('Rival ${i + 1}', 580, -200 + i * 200),
        libelle: 'ennemi de',
        couleur: '1',
      );
  }
  c
    ..carte('Neutre 1', -200, 420)
    ..carte('Neutre 2', 160, 420);
  return c.toile;
}

Toile _genealogie() {
  final _Construction c = _Construction();
  const List<String> generations = <String>[
    'Grands-parents',
    'Parents',
    'Enfants',
  ];
  final List<List<String>> ids = <List<String>>[];
  for (int g = 0; g < 3; g++) {
    c.groupe(generations[g], -60, g * 320 - 60, 1240, 260, couleur: '${3 + g}');
    ids.add(<String>[
      for (int i = 0; i < (g == 2 ? 3 : 2); i++)
        c.carte(
          g == 2 ? 'Enfant ${i + 1}' : (i == 0 ? 'Père' : 'Mère'),
          i * 380 + (g == 2 ? 0 : 190),
          g * 320,
        ),
    ]);
  }
  for (int g = 0; g < 2; g++) {
    c.fleche(ids[g][0], ids[g][1], libelle: 'en couple');
    for (final String e in ids[g + 1].take(g == 0 ? 1 : 3)) {
      c.fleche(ids[g][0], e, libelle: 'parent de');
    }
  }
  return c.toile;
}

Toile _troisActes() {
  final _Construction c = _Construction();
  const List<(String, List<String>, String)> actes =
      <(String, List<String>, String)>[
        (
          'Acte I — Exposition',
          <String>[
            '## Situation initiale\nLe monde ordinaire du héros.',
            '## Élément déclencheur\nCe qui bouleverse tout.',
            '## Premier tournant\nLe héros s’engage : plus de retour.',
          ],
          '4',
        ),
        (
          'Acte II — Confrontation',
          <String>[
            '## Montée des obstacles\nAlliés, ennemis, épreuves.',
            '## Point médian\nUne révélation change l’enjeu.',
            '## Crise\nTout semble perdu.',
          ],
          '2',
        ),
        (
          'Acte III — Résolution',
          <String>[
            '## Climax\nL’affrontement décisif.',
            '## Dénouement\nLes conséquences.',
            '## Situation finale\nLe monde a changé, le héros aussi.',
          ],
          '6',
        ),
      ];
  String? precedent;
  for (int a = 0; a < actes.length; a++) {
    final (String titre, List<String> etapes, String couleur) = actes[a];
    c.groupe(titre, a * 940 - 40, -80, 900, 560, couleur: couleur);
    for (int i = 0; i < etapes.length; i++) {
      final String id = c.carte(
        etapes[i],
        a * 940 + (i % 2) * 420,
        i * 160,
        l: 400,
        h: 140,
      );
      if (precedent != null) c.fleche(precedent, id);
      precedent = id;
    }
  }
  return c.toile;
}

Toile _voyageHeros() {
  final _Construction c = _Construction();
  const List<String> etapes = <String>[
    'Le monde ordinaire',
    'L’appel de l’aventure',
    'Le refus de l’appel',
    'La rencontre du mentor',
    'Le passage du seuil',
    'Épreuves, alliés, ennemis',
    'L’approche de la caverne',
    'L’épreuve suprême',
    'La récompense',
    'Le chemin du retour',
    'La résurrection',
    'Le retour avec l’élixir',
  ];
  // Un cercle, comme le cycle du héros ; rayon assez grand pour que deux
  // cartes voisines ne se touchent pas.
  const double l = 260;
  const double h = 110;
  const double r = 900;
  final String centre = c.carte(
    '# Le voyage du héros\nDouze étapes, d’après Joseph Campbell.',
    -170,
    -80,
    l: 340,
    h: 160,
    couleur: '3',
  );
  String? precedent;
  String? premier;
  for (int i = 0; i < etapes.length; i++) {
    final double a = -math.pi / 2 + 2 * math.pi * i / etapes.length;
    final String id = c.carte(
      '## ${i + 1}. ${etapes[i]}',
      (r * math.cos(a) - l / 2).round(),
      (r * math.sin(a) - h / 2).round(),
      l: l,
      h: h,
      couleur: i < 5 ? '4' : (i < 9 ? '1' : '6'),
    );
    if (precedent != null) c.fleche(precedent, id);
    precedent = id;
    premier ??= id;
  }
  c
    ..fleche(precedent!, premier!)
    ..fleche(centre, premier);
  return c.toile;
}

Toile _conflitFactions() {
  final _Construction c = _Construction()
    ..groupe('Faction A', -980, -260, 640, 700, couleur: '5')
    ..groupe('Faction B', 340, -260, 640, 700, couleur: '1');
  final String enjeu = c.carte(
    '# L’enjeu\nCe que les deux camps veulent : un territoire, un trône, '
    'un secret…',
    -170,
    -40,
    l: 340,
    h: 170,
    couleur: '3',
  );
  for (final (String camp, num x, String couleur) in <(String, num, String)>[
    ('A', -920, '5'),
    ('B', 400, '1'),
  ]) {
    final String chef = c.carte('## Chef de $camp', x, -200, couleur: couleur);
    final String force = c.carte('Forces et ressources de $camp', x, 0);
    final String faille = c.carte('Faiblesse de $camp', x, 200);
    c
      ..fleche(chef, enjeu, libelle: 'veut')
      ..fleche(chef, force)
      ..fleche(force, faille);
  }
  return c.toile;
}
