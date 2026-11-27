// Données communes aux trois prototypes (copie identique dans chacun).

/// Fiche type : en-tête YAML + corps Markdown avec wikilinks.
const String enteteExemple = '''
---
id: 01JD8Z6Y3K4F5G6H7J8K9M0N1P
type: personnage
titre: Amina Kouyaté
alias: [Amina, La Tisseuse]
statut: vivant
relations:
  - { type: allie_de, cible: "[[Sékou le Forgeron]]" }
tags: [arc/harmattan]
---
''';

const String corpsExemple = '''
# Amina Kouyaté

Amina est née à [[Tombouctou des Sables|la cité des sables]], fille de [[Mansa Kouyaté]].

## Pouvoirs

- Tissage des vents (voir [[Système du Souffle#Niveaux]])
- **Mémoire griotte** : elle se souvient de *chaque* parole entendue.

> « Le fil ne ment jamais. »

| Arc | Rôle |
| --- | --- |
| Harmattan | Héroïne |
''';

const String ficheExemple = '$enteteExemple$corpsExemple';

/// Titres proposés par l'autocomplétion des wikilinks.
const List<String> titresExemple = <String>[
  'Amina Kouyaté',
  'Mansa Kouyaté',
  'Sékou le Forgeron',
  'Système du Souffle',
  'Tombouctou des Sables',
];

/// Document long (≈ [paragraphes] paragraphes) pour mesurer les performances.
String grandDocument(int paragraphes) {
  final StringBuffer tampon = StringBuffer(enteteExemple);
  for (int i = 0; i < paragraphes; i++) {
    if (i % 20 == 0) tampon.writeln('\n## Chapitre ${i ~/ 20}\n');
    tampon.writeln(
      'Paragraphe $i : [[Amina Kouyaté]] traverse [[Tombouctou des Sables]] '
      'avec **Sékou** et *Mansa*, sous le vent de l’harmattan.\n',
    );
  }
  return tampon.toString();
}

/// Nombre de wikilinks présents dans un texte.
int compterWikilinks(String texte) => RegExp(r'\[\[[^\]]+\]\]').allMatches(texte).length;
