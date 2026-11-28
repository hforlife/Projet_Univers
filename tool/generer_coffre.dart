// Générateur d'un coffre de test (par défaut 2 000 fiches), pour les
// mesures de performance (recherche, graphe…) et les essais à la main.
//
//   dart run tool/generer_coffre.dart <dossier> [nombre]
//
// Le coffre produit est un dossier ordinaire : il s'ouvre dans l'appli
// (qui l'initialise) comme dans Obsidian. Le contenu est reproductible :
// la même graine donne toujours les mêmes fiches.
//
// Ce fichier n'utilise que dart:io : il ne dépend pas de Flutter.
import 'dart:io';
import 'dart:math';

/// Types et dossiers d'un coffre (voir TypeEntite).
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
  'ka',
  'ma',
  'li',
  'so',
  'un',
  'dia',
  'ta',
  'ba',
  'ko',
  'ro',
  'ni',
  'ga',
  'se',
  'gou',
  'djé',
  'né',
  'wa',
  'sa',
  'fa',
  'ti',
  'mbo',
  'yé',
  'lo',
  'ké',
];

const List<String> _mots = <String>[
  'royaume',
  'fleuve',
  'griot',
  'forgeron',
  'masque',
  'tambour',
  'savane',
  'baobab',
  'caravane',
  'sel',
  'or',
  'lion',
  'épopée',
  'chasseur',
  'esprit',
  'ancêtre',
  'marché',
  'mosquée',
  'pirogue',
  'désert',
  'oasis',
  'serment',
  'bataille',
  'alliance',
  'trahison',
  'prophétie',
  'mémoire',
  'pouvoir',
  'étoile',
  'pluie',
  'récolte',
  'reine',
  'roi',
  'guerrier',
  'sorcier',
  'palabre',
  'village',
  'capitale',
  'frontière',
  'cité',
  'légende',
];

const List<String> _tags = <String>[
  'arc/origines',
  'arc/origines/enfance',
  'arc/guerre',
  'arc/guerre/kirina',
  'arc/exil',
  'monde/sahel',
  'monde/fleuve',
  'monde/foret',
  'theme/honneur',
  'theme/trahison',
  'brouillon',
  'a-relire',
];

/// Titre unique et prononçable pour l'indice [i].
String titrePour(int i, Random r) {
  final StringBuffer b = StringBuffer();
  final int n = 2 + r.nextInt(2);
  for (int k = 0; k < n; k++) {
    b.write(_syllabes[r.nextInt(_syllabes.length)]);
  }
  final String nom = b.toString();
  return '${nom[0].toUpperCase()}${nom.substring(1)} $i';
}

String _phrase(Random r, List<String> titres, int longueur) {
  final StringBuffer b = StringBuffer();
  for (int k = 0; k < longueur; k++) {
    if (k > 0) b.write(' ');
    if (r.nextInt(12) == 0 && titres.isNotEmpty) {
      b.write('[[${titres[r.nextInt(titres.length)]}]]');
    } else {
      b.write(_mots[r.nextInt(_mots.length)]);
    }
  }
  return '${b.toString()[0].toUpperCase()}${b.toString().substring(1)}.';
}

/// Écrit [nombre] fiches dans [racine] et renvoie leurs titres.
List<String> genererCoffre(
  Directory racine, {
  int nombre = 2000,
  int graine = 42,
}) {
  final Random r = Random(graine);
  final List<String> titres = <String>[
    for (int i = 0; i < nombre; i++) titrePour(i, r),
  ];
  for (int i = 0; i < nombre; i++) {
    final (String type, String dossier) = _types[i % _types.length];
    final String id = 'GEN${i.toString().padLeft(23, '0')}';
    final List<String> tags = <String>[
      for (int k = 0; k < r.nextInt(3); k++) _tags[r.nextInt(_tags.length)],
    ];
    final StringBuffer texte = StringBuffer()
      ..writeln('---')
      ..writeln('id: $id')
      ..writeln('type: $type')
      ..writeln('titre: ${titres[i]}');
    if (r.nextInt(4) == 0) {
      texte.writeln('alias: [${titres[i].split(' ').first}]');
    }
    if (type == 'personnage') {
      texte
        ..writeln('statut: ${<String>['vivant', 'mort', 'inconnu'][i % 3]}')
        ..writeln('origine: "[[${titres[r.nextInt(nombre)]}]]"');
    }
    if (tags.isNotEmpty) texte.writeln('tags: [${tags.toSet().join(', ')}]');
    texte
      ..writeln('---')
      ..writeln('# ${titres[i]}')
      ..writeln();
    final int paragraphes = 2 + r.nextInt(5);
    for (int p = 0; p < paragraphes; p++) {
      texte
        ..writeln(_phrase(r, titres, 20 + r.nextInt(60)))
        ..writeln();
    }
    File('${racine.path}/$dossier/${titres[i]}.md')
      ..createSync(recursive: true)
      ..writeAsStringSync(texte.toString());
  }
  return titres;
}

void main(List<String> arguments) {
  if (arguments.isEmpty) {
    stderr.writeln(
      'Usage : dart run tool/generer_coffre.dart <dossier> [nombre]',
    );
    exitCode = 64;
    return;
  }
  final Directory racine = Directory(arguments.first)
    ..createSync(recursive: true);
  final int nombre = arguments.length > 1 ? int.parse(arguments[1]) : 2000;
  final Stopwatch chrono = Stopwatch()..start();
  genererCoffre(racine, nombre: nombre);
  stdout.writeln(
    '$nombre fiches écrites dans ${racine.path} '
    'en ${chrono.elapsedMilliseconds} ms.',
  );
}
