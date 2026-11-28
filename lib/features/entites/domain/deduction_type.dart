/// Mots qui désignent un type de fiche natif dans un coffre venu
/// d'ailleurs (Obsidian) : noms de dossiers, valeurs de `type:`, tags.
///
/// Les mots sont comparés après [DeductionType.normaliser] (minuscules,
/// sans accents, sans « s » ou « x » final) : « Personnages »,
/// « personnage » et « PERSONNAGE » se valent.
abstract final class DeductionType {
  static const Map<String, List<String>> _synonymes = <String, List<String>>{
    'personnage': <String>[
      'personnage',
      'perso',
      'pnj',
      'pj',
      'character',
      'npc',
      'people',
      'protagoniste',
      'heros',
    ],
    'lieu': <String>[
      'lieu',
      'place',
      'location',
      'endroit',
      'region',
      'ville',
      'city',
      'pays',
      'geographie',
      'geography',
    ],
    'faction': <String>[
      'faction',
      'organisation',
      'organization',
      'groupe',
      'group',
      'guilde',
      'guild',
      'clan',
      'royaume',
      'kingdom',
      'empire',
      'nation',
    ],
    'evenement': <String>[
      'evenement',
      'event',
      'chronologie',
      'timeline',
      'bataille',
      'battle',
    ],
    'pouvoir': <String>[
      'pouvoir',
      'power',
      'magie',
      'magic',
      'spell',
      'capacite',
      'ability',
      'abilitie',
    ],
    'objet': <String>[
      'objet',
      'item',
      'object',
      'artefact',
      'artifact',
      'arme',
      'weapon',
      'equipement',
      'equipment',
    ],
    'espece': <String>[
      'espece',
      'specie',
      'species',
      'race',
      'creature',
      'bestiaire',
      'bestiary',
      'peuple',
      'monstre',
      'monster',
    ],
    'note': <String>['note', 'idee', 'idea', 'brouillon', 'draft', 'inbox'],
  };

  /// Mot normalisé → code du type natif.
  static final Map<String, String> synonymes = <String, String>{
    for (final MapEntry<String, List<String>> e in _synonymes.entries)
      for (final String mot in e.value) normaliser(mot): e.key,
  };

  static const Map<String, String> _accents = <String, String>{
    'à': 'a',
    'â': 'a',
    'ä': 'a',
    'á': 'a',
    'ç': 'c',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'î': 'i',
    'ï': 'i',
    'í': 'i',
    'ô': 'o',
    'ö': 'o',
    'ó': 'o',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ú': 'u',
    'ÿ': 'y',
    'ñ': 'n',
    'œ': 'oe',
    'æ': 'ae',
  };

  /// Clé de comparaison : minuscules, sans accents ni espaces autour,
  /// `_`/`-` en espaces, et sans la marque du pluriel (« s » ou « x »
  /// final) pour les mots de plus de trois lettres.
  static String normaliser(String mot) {
    final StringBuffer b = StringBuffer();
    for (final int r in mot.trim().toLowerCase().runes) {
      final String c = String.fromCharCode(r);
      b.write(_accents[c] ?? (c == '_' || c == '-' ? ' ' : c));
    }
    String n = b.toString().trim();
    if (n.length > 3 && (n.endsWith('s') || n.endsWith('x'))) {
      n = n.substring(0, n.length - 1);
    }
    return n;
  }
}
