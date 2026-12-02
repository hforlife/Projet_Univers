// Générateur de l'univers de test du benchmark (lot V3-1) : par défaut
// 10 000 fiches, 30 000 liens [[…]] et 50 toiles, dont une de 2 000
// éléments (objectif « Toiles » de Version 3.md, section 3).
//
//   dart run integration_test/perf/generateur_univers.dart <dossier> \
//     [fiches] [liensParFiche] [toiles]
//
// Le contenu est reproductible (graine fixe) : deux mesures successives
// portent exactement sur les mêmes fichiers. N'utilise que dart:io.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// Paramètres de l'univers de test.
class ParametresUnivers {
  const new({
    this.fiches = 10000,
    this.liensParFiche = 3,
    this.toiles = 50,
    this.elementsGrandeToile = 2000,
    this.elementsToile = 40,
    this.graine = 42,
  });

  final int fiches;

  /// Liens [[…]] écrits dans le texte de chaque fiche (3 × 10 000 =
  /// 30 000 liens).
  final int liensParFiche;
  final int toiles;

  /// Éléments de la première toile (« Grande toile »).
  final int elementsGrandeToile;

  /// Éléments des autres toiles.
  final int elementsToile;
  final int graine;
}

/// Ce que le générateur a écrit (pour les mesures).
class UniversGenere {
  const new({
    required this.titres,
    required this.chemins,
    required this.toiles,
  });

  final List<String> titres;

  /// Chemins relatifs (POSIX) des fiches, dans le même ordre que [titres].
  final List<String> chemins;

  /// Chemins relatifs des toiles ; la première est la grande toile.
  final List<String> toiles;
}

const List<(String, String)> _types = <(String, String)>[
  ('personnage', 'Personnages'),
  ('lieu', 'Lieux'),
  ('faction', 'Factions'),
  ('evenement', 'Evenements'),
  ('pouvoir', 'Pouvoirs'),
  ('objet', 'Objets'),
  ('espece', 'Especes'),
  ('note', 'Notes'),
];

const List<String> _syllabes = <String>[
  'ka', 'ma', 'li', 'so', 'un', 'dia', 'ta', 'ba', 'ko', 'ro', 'ni', 'ga', //
  'se', 'gou', 'djé', 'né', 'wa', 'sa', 'fa', 'ti', 'mbo', 'yé', 'lo', 'ké',
];

const List<String> _mots = <String>[
  'royaume', 'fleuve', 'griot', 'forgeron', 'masque', 'tambour', 'savane', //
  'baobab', 'caravane', 'sel', 'or', 'lion', 'épopée', 'chasseur', 'esprit',
  'ancêtre', 'marché', 'mosquée', 'pirogue', 'désert', 'oasis', 'serment',
  'bataille', 'alliance', 'trahison', 'prophétie', 'mémoire', 'pouvoir',
  'étoile', 'pluie', 'récolte', 'reine', 'roi', 'guerrier', 'sorcier',
  'palabre', 'village', 'capitale', 'frontière', 'cité', 'légende',
];

const List<String> _tags = <String>[
  'arc/origines', 'arc/guerre', 'arc/exil', 'monde/sahel', 'monde/fleuve', //
  'theme/honneur', 'theme/trahison', 'brouillon', 'a-relire',
];

String _titre(int i, Random r) {
  final StringBuffer b = StringBuffer();
  for (int k = 0, n = 2 + r.nextInt(2); k < n; k++) {
    b.write(_syllabes[r.nextInt(_syllabes.length)]);
  }
  final String nom = b.toString();
  return '${nom[0].toUpperCase()}${nom.substring(1)} $i';
}

String _phrase(Random r, int longueur) {
  final StringBuffer b = StringBuffer();
  for (int k = 0; k < longueur; k++) {
    if (k > 0) b.write(' ');
    b.write(_mots[r.nextInt(_mots.length)]);
  }
  final String s = b.toString();
  return '${s[0].toUpperCase()}${s.substring(1)}.';
}

/// Écrit l'univers dans [racine] (qui doit être vide ou absent).
///
/// Avec [ecrire] à `false`, rien n'est écrit : seuls les titres et les
/// chemins sont recalculés (univers déjà généré, même graine).
UniversGenere genererUnivers(
  Directory racine, {
  ParametresUnivers p = const ParametresUnivers(),
  bool ecrire = true,
}) {
  final Random r = Random(p.graine);
  final List<String> titres = <String>[
    for (int i = 0; i < p.fiches; i++) _titre(i, r),
  ];
  final List<String> chemins = <String>[];
  for (int i = 0; i < p.fiches; i++) {
    final (String type, String dossier) = _types[i % _types.length];
    final String chemin = '$dossier/${titres[i]}.md';
    chemins.add(chemin);
    final StringBuffer t = StringBuffer()
      ..writeln('---')
      ..writeln('id: PERF${i.toString().padLeft(22, '0')}')
      ..writeln('type: $type')
      ..writeln('titre: ${titres[i]}');
    if (r.nextInt(4) == 0) {
      t.writeln('alias: [${titres[i].split(' ').first}]');
    }
    if (type == 'personnage') {
      t.writeln('statut: ${<String>['vivant', 'mort', 'inconnu'][i % 3]}');
    }
    final int nbTags = r.nextInt(3);
    if (nbTags > 0) {
      final Set<String> tags = <String>{
        for (int k = 0; k < nbTags; k++) _tags[r.nextInt(_tags.length)],
      };
      t.writeln('tags: [${tags.join(', ')}]');
    }
    t
      ..writeln('---')
      ..writeln();
    // Les liens, répartis dans les paragraphes : exactement
    // [liensParFiche] par fiche, jamais vers elle-même.
    final int paragraphes = 2 + r.nextInt(4);
    for (int k = 0; k < paragraphes; k++) {
      t.write(_phrase(r, 20 + r.nextInt(40)));
      for (int l = k; l < p.liensParFiche; l += paragraphes) {
        int cible = r.nextInt(p.fiches);
        if (cible == i) cible = (cible + 1) % p.fiches;
        t.write(' Voir [[${titres[cible]}]].');
      }
      t
        ..writeln()
        ..writeln();
    }
    if (ecrire) {
      File('${racine.path}/$chemin')
        ..createSync(recursive: true)
        ..writeAsStringSync(t.toString());
    }
  }

  final List<String> toiles = <String>[];
  for (int k = 0; k < p.toiles; k++) {
    final String chemin = k == 0
        ? 'Toiles/Grande toile.canvas'
        : 'Toiles/Toile ${k.toString().padLeft(2, '0')}.canvas';
    toiles.add(chemin);
    final int n = k == 0 ? p.elementsGrandeToile : p.elementsToile;
    final int colonnes = sqrt(n).ceil();
    final List<Map<String, Object?>> noeuds = <Map<String, Object?>>[];
    for (int e = 0; e < n; e++) {
      final int x = (e % colonnes) * 360;
      final int y = (e ~/ colonnes) * 240;
      final int f = r.nextInt(p.fiches);
      noeuds.add(
        e % 4 == 3
            ? <String, Object?>{
                'id': 't$k-$e',
                'type': 'text',
                'text': _phrase(r, 12),
                'x': x,
                'y': y,
                'width': 300,
                'height': 160,
              }
            : <String, Object?>{
                'id': 't$k-$e',
                'type': 'file',
                'file': chemins[f],
                'x': x,
                'y': y,
                'width': 300,
                'height': 180,
                'univers_entite_id': 'PERF${f.toString().padLeft(22, '0')}',
              },
      );
    }
    final List<Map<String, Object?>> aretes = <Map<String, Object?>>[
      for (int e = 1; e < n; e += 3)
        <String, Object?>{
          'id': 'a$k-$e',
          'fromNode': 't$k-${e - 1}',
          'toNode': 't$k-$e',
        },
    ];
    if (ecrire) {
      File('${racine.path}/$chemin')
        ..createSync(recursive: true)
        ..writeAsStringSync(
          const JsonEncoder.withIndent('\t')
              .convert(<String, Object?>{'nodes': noeuds, 'edges': aretes}),
        );
    }
  }
  return UniversGenere(titres: titres, chemins: chemins, toiles: toiles);
}

void main(List<String> arguments) {
  if (arguments.isEmpty) {
    stderr.writeln(
      'Usage : dart run integration_test/perf/generateur_univers.dart '
      '<dossier> [fiches] [liensParFiche] [toiles]',
    );
    exitCode = 64;
    return;
  }
  int arg(int i, int defaut) =>
      arguments.length > i ? int.parse(arguments[i]) : defaut;
  final Directory racine = Directory(arguments.first)
    ..createSync(recursive: true);
  final Stopwatch chrono = Stopwatch()..start();
  final ParametresUnivers p = ParametresUnivers(
    fiches: arg(1, 10000),
    liensParFiche: arg(2, 3),
    toiles: arg(3, 50),
  );
  genererUnivers(racine, p: p);
  stdout.writeln(
    '${p.fiches} fiches, ${p.fiches * p.liensParFiche} liens, '
    '${p.toiles} toiles écrits dans ${racine.path} '
    'en ${chrono.elapsedMilliseconds} ms.',
  );
}
