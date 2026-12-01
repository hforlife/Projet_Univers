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
//
// En-tête, en plus de coffre et description :
//   calendrier: { …JSON d'un calendrier inventé… }
//   relation: conjoint_de | Conjoint de | conjoint_de
//
// Dates (date_debut, date_fin, naissance, mort) :
//   date_debut: kalaba/ae/1522/3/12     (calendrier/ère/année[/mois[/jour]])
//   date_debut: kalaba/ao/300~          (« ~ » : approximative)
//
// Chaque coffre reçoit aussi deux toiles, construites depuis les
// relations : « Alliances » (factions et membres, alliés, ennemis) et,
// s'il y a des liens de parenté, « Généalogie ».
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

/// Champs de date (`calendrier/ère/année[/mois[/jour]][~]`).
const Set<String> dates = <String>{
  'date_debut',
  'date_fin',
  'naissance',
  'mort',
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
  final Map<String, Object?> m => '{${m.entries.map(_paire).join(', ')}}',
  final String s => jsonEncode(s),
  _ => '$v',
};

String _paire(MapEntry<String, Object?> e) => '${e.key}: ${yaml(e.value)}';

class Fiche {
  new(this.type, this.titre);
  final String type;
  final String titre;
  String id = '';
  String get chemin => '${dossiers[type]}/${nomFichier(titre)}.md';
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
    final Demo demo = lire(f);
    final String nom = demo.nom;
    final String description = demo.description;
    final List<Fiche> fiches = demo.fiches;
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
        'champsPersonnalises': <String, Object?>{},
        'typesRelation': demo.typesRelation,
        'calendriers': demo.calendriers,
      }),
    );
    Directory('${coffre.path}/Toiles').createSync();
    int ordre = 0;
    for (final Fiche fiche in fiches) {
      fiche.id = ulid(n++);
      final StringBuffer b = StringBuffer('---\n')
        ..writeln('id: ${fiche.id}')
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
    final int toiles = ecrireToiles(coffre.path, fiches);
    stdout.writeln(
      '${coffre.path} : ${fiches.length} fiches, $toiles toiles '
      '(${fiches.where((Fiche f) => f.type == 'chapitre').length} chapitres)',
    );
  }
}

class Demo {
  String nom = '';
  String description = '';
  final List<Fiche> fiches = <Fiche>[];
  final List<Object?> calendriers = <Object?>[];
  final List<Object?> typesRelation = <Object?>[];
}

Demo lire(File f) {
  final Demo demo = Demo();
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
      if (c?[1] == 'calendrier') demo.calendriers.add(jsonDecode(c![2]!));
      if (c?[1] == 'relation') {
        final List<String> p = c![2]!
            .split('|')
            .map((String x) => x.trim())
            .toList();
        demo.typesRelation.add(<String, Object?>{
          'code': p[0],
          'libelle': p[1],
          if (p.length > 2) 'inverse': p[2],
        });
      }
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
  return demo
    ..nom = nom
    ..description = description
    ..fiches.addAll(fiches);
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
  if (dates.contains(cle)) {
    final bool vers = valeur.endsWith('~');
    final List<String> p = valeur.replaceAll('~', '').split('/');
    f.champs[cle] = <String, Object?>{
      'calendrier': p[0],
      'ere': p[1],
      'annee': int.parse(p[2]),
      if (p.length > 3) 'mois': int.parse(p[3]),
      if (p.length > 4) 'jour': int.parse(p[4]),
      if (vers) 'precision': 'approximative',
    };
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

/// Libellés des relations dessinées sur les toiles.
const Map<String, String> libellesRelations = <String, String>{
  'allie_de': 'allié de',
  'ennemi_de': 'ennemi de',
  'membre_de': 'membre de',
  'parent_de': 'parent de',
  'conjoint_de': 'conjoint de',
};

/// Écrit les toiles « Alliances » et « Généalogie » ; renvoie leur nombre.
int ecrireToiles(String coffre, List<Fiche> fiches) {
  final Map<String, Fiche> parTitre = <String, Fiche>{
    for (final Fiche f in fiches) f.titre: f,
  };
  int n = 0;
  String id() => (n++).toRadixString(16).padLeft(16, '0');
  Map<String, Object?> carte(Fiche f, num x, num y) => <String, Object?>{
    'id': 'c${f.id.substring(10).toLowerCase()}',
    'type': 'file',
    'file': f.chemin,
    'x': x.round(),
    'y': y.round(),
    'width': 300,
    'height': 130,
    'univers_entite_id': f.id,
  };
  void ecrire(String titre, List<Object?> noeuds, List<Object?> aretes) {
    final String json = const JsonEncoder.withIndent('\t')
        .convert(<String, Object?>{'nodes': noeuds, 'edges': aretes});
    File('$coffre/Toiles/$titre.canvas').writeAsStringSync('$json\n');
  }

  int ecrites = 0;
  // 1. Alliances : une colonne (un groupe) par faction, ses membres
  //    dessous ; alliés et ennemis reliés.
  final List<Fiche> factions = <Fiche>[
    for (final Fiche f in fiches)
      if (f.type == 'faction') f,
  ];
  final Map<String, List<Fiche>> membres = <String, List<Fiche>>{};
  for (final Fiche f in fiches) {
    for (final (String type, String cible) in f.relations) {
      if (type == 'membre_de' && parTitre[cible]?.type == 'faction') {
        (membres[cible] ??= <Fiche>[]).add(f);
      }
    }
  }
  final List<Fiche> colonnes =
      <Fiche>[
        for (final Fiche f in factions)
          if ((membres[f.titre] ?? <Fiche>[]).isNotEmpty) f,
      ]..sort(
        (Fiche a, Fiche b) =>
            membres[b.titre]!.length.compareTo(membres[a.titre]!.length),
      );
  if (colonnes.isNotEmpty) {
    final List<Object?> noeuds = <Object?>[];
    final Map<String, String> idCarte = <String, String>{};
    final Set<String> places = <String>{};
    final List<String> couleurs = <String>['4', '6', '2', '5', '3', '1'];
    for (final (int i, Fiche fa) in colonnes.take(6).indexed) {
      final List<Fiche> m = <Fiche>[
        for (final Fiche x in membres[fa.titre]!)
          if (!places.contains(x.titre)) x,
      ].take(7).toList();
      final double x = i * 440.0;
      noeuds.add(<String, Object?>{
        'id': id(),
        'type': 'group',
        'label': fa.titre,
        'x': x - 40,
        'y': -60,
        'width': 380,
        'height': 220 + m.length * 170,
        'color': couleurs[i % couleurs.length],
      });
      final Map<String, Object?> cf = carte(fa, x, 0);
      noeuds.add(cf);
      idCarte[fa.titre] = cf['id']! as String;
      places.add(fa.titre);
      for (final (int k, Fiche p) in m.indexed) {
        final Map<String, Object?> cp = carte(p, x, 200 + k * 170);
        noeuds.add(cp);
        idCarte[p.titre] = cp['id']! as String;
        places.add(p.titre);
      }
    }
    final List<Object?> aretes = <Object?>[];
    final Set<String> vues = <String>{};
    for (final Fiche f in fiches) {
      for (final (String type, String cible) in f.relations) {
        if (type != 'allie_de' && type != 'ennemi_de') continue;
        final String? a = idCarte[f.titre];
        final String? b = idCarte[cible];
        final String cle = (<String>[f.titre, cible]..sort()).join('|');
        if (a == null || b == null || !vues.add('$type|$cle')) continue;
        aretes.add(<String, Object?>{
          'id': id(),
          'fromNode': a,
          'toNode': b,
          'label': libellesRelations[type],
          'color': type == 'allie_de' ? '4' : '1',
          'univers_relation': type,
        });
      }
    }
    ecrire('Alliances', noeuds, aretes);
    ecrites++;
  }

  // 2. Généalogie : générations alignées (parents au-dessus).
  final Map<String, Set<String>> parents = <String, Set<String>>{};
  final List<(String, String)> couples = <(String, String)>[];
  for (final Fiche f in fiches) {
    for (final (String type, String cible) in f.relations) {
      if (parTitre[cible]?.type != 'personnage' || f.type != 'personnage') {
        continue;
      }
      if (type == 'parent_de') (parents[cible] ??= <String>{}).add(f.titre);
      if (type == 'enfant_de') (parents[f.titre] ??= <String>{}).add(cible);
      if (type == 'conjoint_de') couples.add((f.titre, cible));
    }
  }
  final Set<String> famille = <String>{
    ...parents.keys,
    for (final Set<String> p in parents.values) ...p,
    for (final (String a, String b) in couples) ...<String>[a, b],
  };
  if (famille.length >= 3) {
    final Map<String, int> gen = <String, int>{
      for (final String p in famille) p: 0,
    };
    for (int tour = 0; tour < famille.length; tour++) {
      bool change = false;
      for (final String p in famille) {
        int g = gen[p]!;
        for (final String q in parents[p] ?? <String>{}) {
          g = max(g, gen[q]! + 1);
        }
        for (final (String a, String b) in couples) {
          if (a == p) g = max(g, gen[b]!);
          if (b == p) g = max(g, gen[a]!);
        }
        if (g != gen[p]) {
          gen[p] = g;
          change = true;
        }
      }
      if (!change) break;
    }
    final Map<int, List<String>> parGen = <int, List<String>>{};
    for (final String p in famille) {
      (parGen[gen[p]!] ??= <String>[]).add(p);
    }
    final List<Object?> noeuds = <Object?>[];
    final Map<String, int> xCarte = <String, int>{};
    final Map<String, String> idCarte = <String, String>{};
    for (final MapEntry<int, List<String>> e in parGen.entries) {
      // Les couples côte à côte.
      final List<String> rang = <String>[];
      for (final String p in e.value) {
        if (rang.contains(p)) continue;
        rang.add(p);
        for (final (String a, String b) in couples) {
          if (a == p && e.value.contains(b) && !rang.contains(b)) rang.add(b);
          if (b == p && e.value.contains(a) && !rang.contains(a)) rang.add(a);
        }
      }
      for (final (int k, String p) in rang.indexed) {
        final Map<String, Object?> c = carte(
          parTitre[p]!,
          k * 440,
          e.key * 280,
        );
        noeuds.add(c);
        idCarte[p] = c['id']! as String;
        xCarte[p] = k * 440;
      }
    }
    final List<Object?> aretes = <Object?>[
      for (final MapEntry<String, Set<String>> e in parents.entries)
        for (final String p in e.value)
          if (idCarte[p] != null && idCarte[e.key] != null)
            <String, Object?>{
              'id': id(),
              'fromNode': idCarte[p],
              'toNode': idCarte[e.key],
              'fromSide': 'bottom',
              'toSide': 'top',
              'label': libellesRelations['parent_de'],
              'univers_relation': 'parent_de',
            },
      // Un couple : du conjoint de gauche vers celui de droite.
      for (final (String a, String b) in couples.toSet())
        if (idCarte[a] != null && idCarte[b] != null && xCarte[a]! < xCarte[b]!)
          <String, Object?>{
            'id': id(),
            'fromNode': idCarte[a],
            'toNode': idCarte[b],
            'fromSide': 'right',
            'toSide': 'left',
            'toEnd': 'none',
            'label': libellesRelations['conjoint_de'],
            'color': '6',
            'univers_relation': 'conjoint_de',
          },
    ];
    ecrire('Généalogie', noeuds, aretes);
    ecrites++;
  }
  return ecrites;
}
