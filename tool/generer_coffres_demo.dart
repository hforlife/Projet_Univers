// Générateur des coffres de démonstration (Marvel, DC, One Piece,
// univers Ankama, Naruto…) : fiches liées, relations et chapitres, pour
// essayer l'appli à la main (explorateur, recherche, graphe, manuscrit).
//
//   dart run tool/generer_coffres_demo.dart [dossier]
//
// Par défaut, les coffres sont écrits dans ~/Documents/Projet Univers/,
// sous le nom « Démo - <univers> ». Un coffre de démo déjà présent est
// remplacé ; aucun autre dossier n'est touché.
//
// Les textes sont des résumés écrits pour ces tests (aucune reprise des
// œuvres) ; les données sont dans tool/coffres_demo/*.txt, format :
//
//   coffre: Nom
//   description: …
//
//   # personnage Tony Stark
//   alias: Iron Man
//   tags: avengers, genie
//   affiliation: Avengers, Stark Industries      (champ de liens)
//   relations: allie_de Steve Rogers; ennemi_de Obadiah Stane
//
//   Corps Markdown, avec des [[liens]], jusqu'au prochain « # type ».
//
// Un bloc « # chapitre Titre » devient un chapitre du manuscrit, dans
// l'ordre du fichier.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

const Map<String, String> dossiers = <String, String>{
  'personnage': 'Personnages',
  'lieu': 'Lieux',
  'faction': 'Factions',
  'evenement': 'Evenements',
  'pouvoir': 'Pouvoirs',
  'objet': 'Objets',
  'espece': 'Especes',
  'note': 'Notes',
  'chapitre': 'Chapitres',
};

/// Champs dont la valeur est une liste.
const Set<String> listes = <String>{
  'alias',
  'tags',
  'affiliation',
  'pouvoirs',
  'gouvernance',
  'membres',
  'allies',
  'rivaux',
  'participants',
  'utilisateurs',
  'habitat',
};

/// Champs qui visent des fiches : les noms sont mis entre `[[ ]]`.
const Set<String> liens = <String>{
  'origine',
  'situe_dans',
  'chef',
  'siege',
  'lieu',
  'proprietaire',
  'affiliation',
  'pouvoirs',
  'gouvernance',
  'membres',
  'allies',
  'rivaux',
  'participants',
  'utilisateurs',
  'habitat',
};

final Random _hasard = Random(2026);
const String _base32 = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/// Identifiant au format ULID (horodatage + hasard reproductible).
String ulid(int n) {
  int t = DateTime.utc(2026, 11, 28).millisecondsSinceEpoch + n;
  final StringBuffer b = StringBuffer();
  final List<String> temps = <String>[];
  for (int i = 0; i < 10; i++) {
    temps.add(_base32[t % 32]);
    t ~/= 32;
  }
  b.writeAll(temps.reversed);
  for (int i = 0; i < 16; i++) {
    b.write(_base32[_hasard.nextInt(32)]);
  }
  return b.toString();
}

String nomFichier(String titre) => titre
    .replaceAll(RegExp(r'[<>:"/\\|?*]'), '-')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String yaml(Object? v) => switch (v) {
  final List<Object?> l => '[${l.map(yaml).join(', ')}]',
  final String s => jsonEncode(s),
  _ => '$v',
};

class Fiche {
  new(this.type, this.titre);
  final String type;
  final String titre;
  final Map<String, Object?> champs = <String, Object?>{};
  final List<(String, String)> relations = <(String, String)>[];
  final StringBuffer corps = StringBuffer();
}

void main(List<String> args) {
  final String home = Platform.environment['HOME'] ?? '.';
  final String cible = args.isNotEmpty
      ? args.first
      : '$home/Documents/Projet Univers';
  final Directory donnees = Directory(
    '${File(Platform.script.toFilePath()).parent.path}/coffres_demo',
  );
  int n = 0;
  final List<File> sources =
      donnees
          .listSync()
          .whereType<File>()
          .where((File f) => f.path.endsWith('.txt'))
          .toList()
        ..sort((File a, File b) => a.path.compareTo(b.path));
  for (final File f in sources) {
    final (String nom, String description, List<Fiche> fiches) = lire(f);
    final Directory coffre = Directory('$cible/Démo - $nom');
    if (coffre.existsSync()) coffre.deleteSync(recursive: true);
    Directory('${coffre.path}/.univers/sauvegardes')
        .createSync(recursive: true);
    for (final String d in dossiers.values) {
      Directory('${coffre.path}/$d').createSync(recursive: true);
    }
    Directory('${coffre.path}/Medias').createSync();
    File('${coffre.path}/.univers/config.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(<String, Object?>{
        'format': 'projet-univers',
        'versionSchema': 1,
        'nom': 'Démo - $nom',
        'description': description,
        'couverture': null,
        'modeleDepart': 'univers_existant',
        'creeLe': '2026-11-28T12:00:00.000Z',
        'typesPersonnalises': <Object?>[],
      }),
    );
    int ordre = 0;
    for (final Fiche fiche in fiches) {
      final StringBuffer b = StringBuffer('---\n')
        ..writeln('id: ${ulid(n++)}')
        ..writeln('type: ${fiche.type}')
        ..writeln('titre: ${yaml(fiche.titre)}');
      if (fiche.type == 'chapitre') b.writeln('ordre: ${++ordre}');
      fiche.champs.forEach(
        (String k, Object? v) => b.writeln('$k: ${yaml(v)}'),
      );
      if (fiche.relations.isNotEmpty) {
        b.writeln('relations:');
        for (final (String type, String nomCible) in fiche.relations) {
          b.writeln('  - { type: $type, cible: ${yaml('[[$nomCible]]')} }');
        }
      }
      b
        ..writeln('---')
        ..write(fiche.corps.toString().trim())
        ..writeln();
      final String prefixe = fiche.type == 'chapitre'
          ? '${ordre.toString().padLeft(2, '0')} - '
          : '';
      final String dossier = '${coffre.path}/${dossiers[fiche.type]}';
      File('$dossier/$prefixe${nomFichier(fiche.titre)}.md')
          .writeAsStringSync(b.toString());
    }
    stdout.writeln(
      '${coffre.path} : ${fiches.length} fiches '
      '(${fiches.where((Fiche f) => f.type == 'chapitre').length} chapitres)',
    );
  }
}

(String, String, List<Fiche>) lire(File f) {
  String nom = '';
  String description = '';
  final List<Fiche> fiches = <Fiche>[];
  Fiche? courante;
  bool enTete = false;
  final RegExp debut = RegExp(r'^# (\w+) (.+)$');
  final RegExp champ = RegExp(r'^([a-z_]+): (.*)$');
  for (final String ligne in f.readAsLinesSync()) {
    final RegExpMatch? m = debut.firstMatch(ligne);
    if (m != null && dossiers.containsKey(m[1])) {
      courante = Fiche(m[1]!, m[2]!.trim());
      fiches.add(courante);
      enTete = true;
      continue;
    }
    if (courante == null) {
      final RegExpMatch? c = champ.firstMatch(ligne);
      if (c?[1] == 'coffre') nom = c![2]!.trim();
      if (c?[1] == 'description') description = c![2]!.trim();
      continue;
    }
    if (enTete) {
      final RegExpMatch? c = champ.firstMatch(ligne);
      if (c != null) {
        ajouterChamp(courante, c[1]!, c[2]!.trim());
        continue;
      }
      enTete = false;
      if (ligne.trim().isEmpty) continue;
    }
    courante.corps.writeln(ligne);
  }
  return (nom, description, fiches);
}

void ajouterChamp(Fiche f, String cle, String valeur) {
  if (cle == 'relations') {
    for (final String r in valeur.split(';')) {
      final String t = r.trim();
      final int espace = t.indexOf(' ');
      if (espace > 0) {
        f.relations.add((
          t.substring(0, espace),
          t.substring(espace + 1).trim(),
        ));
      }
    }
    return;
  }
  String enLien(String v) => liens.contains(cle) ? '[[$v]]' : v;
  if (listes.contains(cle)) {
    f.champs[cle] = <String>[
      for (final String v in valeur.split(','))
        if (v.trim().isNotEmpty) enLien(v.trim()),
    ];
  } else {
    f.champs[cle] = enLien(valeur);
  }
}
