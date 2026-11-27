/// Vingt fiches variées pour les tests d'aller-retour : fiches écrites
/// par l'appli et fiches écrites à la main « façon Obsidian ».
///
/// Clé : chemin relatif au coffre ; valeur : texte exact du fichier.
const Map<String, String> fichesExemples = <String, String>{
  // 1. Fiche complète, telle que l'appli l'écrit.
  'Personnages/Monkey D. Luffy.md':
      '---\n'
      'id: 01JD3Q8Z5K7M2N4P6R8T0V2X4Y\n'
      'type: personnage\n'
      'titre: Monkey D. Luffy\n'
      'alias:\n'
      '  - Luffy\n'
      '  - Chapeau de paille\n'
      'statut: vivant\n'
      'age: 19\n'
      'origine: "[[Village de Fuchsia]]"\n'
      'relations:\n'
      '  - type: allie_de\n'
      '    cible: "[[Roronoa Zoro]]"\n'
      'tags:\n'
      '  - arc/elbaph\n'
      '---\n'
      'Capitaine de l’équipage. Ami de [[Roronoa Zoro]].\n',
  // 2. Listes en flux et commentaires (écrite à la main).
  'Personnages/Nami.md':
      '---\n'
      '# Fiche écrite dans Obsidian\n'
      'id: 01JD3Q8Z5K7M2N4P6R8T0V2X4Z\n'
      'type: personnage\n'
      'titre: Nami\n'
      'alias: [La Chatte voleuse]   # surnom\n'
      'tags: [equipage, navigatrice]\n'
      '---\n'
      '# Nami\n\nNavigatrice.\n',
  // 3. Convention Obsidian : `aliases`, pas de titre, pas de type.
  'Lieux/Wano.md':
      '---\n'
      'aliases:\n'
      '  - Pays des Wa\n'
      'tags: pays, samouraïs\n'
      '---\n'
      'Pays fermé, gouverné par [[Kaido]].\n',
  // 4. Aucune en-tête : simple note Markdown.
  'Notes/Idées en vrac.md':
      '# Idées\n\n- un royaume sous la mer\n- [[Wano]] après la guerre\n',
  // 5. Fins de ligne Windows.
  'Factions/Marine.md':
      '---\r\n'
      'id: 01JD3Q8Z5K7M2N4P6R8T0V2X50\r\n'
      'type: faction\r\n'
      'titre: Marine\r\n'
      'chef: "[[Sengoku]]"\r\n'
      '---\r\n'
      'Force armée du Gouvernement mondial.\r\n',
  // 6. BOM UTF-8 en tête de fichier.
  'Notes/Avec BOM.md':
      '﻿---\n'
      'id: 01JD3Q8Z5K7M2N4P6R8T0V2X51\n'
      'type: note\n'
      '---\n'
      'Texte.\n',
  // 7. Texte multiligne en bloc littéral.
  'Evenements/Bataille de Kirina.md':
      '---\n'
      'id: 01JD3Q8Z5K7M2N4P6R8T0V2X52\n'
      'type: evenement\n'
      'titre: Bataille de Kirina\n'
      'date: "1235"\n'
      'importance: cruciale\n'
      'deroulement: |\n'
      '  Les armées se font face.\n'
      '  Soumaoro est vaincu.\n'
      'participants:\n'
      '  - "[[Soundiata Keïta]]"\n'
      '  - "[[Soumaoro Kanté]]"\n'
      '---\n'
      'Fondation de l’empire du Mali.\n',
  // 8. Clés inconnues imbriquées (plugin Obsidian).
  'Objets/Arc de Soundiata.md':
      '---\n'
      'id: 01JD3Q8Z5K7M2N4P6R8T0V2X53\n'
      'type: objet\n'
      'cssclasses: [large]\n'
      'dataview:\n'
      '  poids: 2.5\n'
      '  matieres: [bois, cuivre]\n'
      'publie: false\n'
      '---\n'
      'Arc légendaire.\n',
  // 9. Front-matter vide.
  'Notes/Vide.md': '---\n---\nRien dans l’en-tête.\n',
  // 10. Corps vide.
  'Especes/Gnomes.md':
      '---\n'
      'id: 01JD3Q8Z5K7M2N4P6R8T0V2X54\n'
      'type: espece\n'
      'titre: Gnomes\n'
      '---\n',
  // 11. Délimiteur de fin YAML « ... ».
  'Notes/Fin en points.md':
      '---\n'
      'titre: Fin en points\n'
      '...\n'
      'Corps.\n',
  // 12. Valeurs typées : nombres, booléens, null, dates en texte.
  'Pouvoirs/Haki.md':
      '---\n'
      'id: 01JD3Q8Z5K7M2N4P6R8T0V2X55\n'
      'type: pouvoir\n'
      'niveau: 3\n'
      'puissance: 9.5\n'
      'cache: true\n'
      'inconnu: null\n'
      'decouvert: 2024-05-01\n'
      '---\n'
      'Volonté.\n',
  // 13. Chaînes nécessitant des guillemets.
  'Notes/Citations.md':
      '---\n'
      'titre: "Citation : « deux points »"\n'
      "devise: 'Qui ose, gagne'\n"
      'symbole: "#"\n'
      '---\n'
      '> Une citation.\n',
  // 14. Tirets dans le corps (ne doivent pas couper le front-matter).
  'Notes/Séparateurs.md':
      '---\n'
      'titre: Séparateurs\n'
      '---\n'
      'Avant\n\n---\n\nAprès\n',
  // 15. Type personnalisé.
  'Dynasties/Keïta.md':
      '---\n'
      'id: 01JD3Q8Z5K7M2N4P6R8T0V2X56\n'
      'type: dynastie\n'
      'titre: Keïta\n'
      'fondateur: "[[Soundiata Keïta]]"\n'
      '---\n'
      'Dynastie du Mandé.\n',
  // 16. Tags avec `#` et hiérarchie.
  'Notes/Tags.md':
      '---\n'
      'tags: ["#arc/elbaph", "#monde/ciel"]\n'
      '---\n'
      'Corps.\n',
  // 17. Emojis et écritures diverses.
  'Personnages/Ọba.md':
      '---\n'
      'id: 01JD3Q8Z5K7M2N4P6R8T0V2X57\n'
      'type: personnage\n'
      'titre: Ọba Ẹ̀wúarẹ ✨\n'
      'alias: [ߊߓߊ]\n'
      '---\n'
      'Roi du [[Bénin]] 🦁.\n',
  // 18. Lien avec alias et section.
  'Lieux/Tombouctou.md':
      '---\n'
      'id: 01JD3Q8Z5K7M2N4P6R8T0V2X58\n'
      'type: lieu\n'
      'situe_dans: "[[Empire du Mali#Nord|le Mali]]"\n'
      '---\n'
      'Ville de savoir.\n',
  // 19. Indentation à 4 espaces et ordre inhabituel.
  'Factions/Griots.md':
      '---\n'
      'tags:\n'
      '    - tradition\n'
      'titre: Griots\n'
      'type: faction\n'
      'id: 01JD3Q8Z5K7M2N4P6R8T0V2X59\n'
      '---\n'
      'Gardiens de la mémoire.\n',
  // 20. Image et galerie.
  'Lieux/Djenné.md':
      '---\n'
      'id: 01JD3Q8Z5K7M2N4P6R8T0V2X5A\n'
      'type: lieu\n'
      'titre: Djenné\n'
      'image: Medias/djenne.jpg\n'
      'galerie:\n'
      '  - Medias/mosquee.jpg\n'
      '  - Medias/marche.jpg\n'
      '---\n'
      'Grande mosquée de terre.\n',
};
