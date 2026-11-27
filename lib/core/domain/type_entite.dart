/// Les huit types de fiches de la V1.
///
/// [code] est la valeur écrite dans le champ `type:` du front-matter ;
/// [dossier] est le dossier par défaut de ce type dans un coffre.
/// Ces deux valeurs font partie du format de fichier : ne jamais les
/// renommer sans migration.
enum TypeEntite {
  personnage(code: 'personnage', dossier: 'Personnages'),
  lieu(code: 'lieu', dossier: 'Lieux'),
  faction(code: 'faction', dossier: 'Factions'),
  evenement(code: 'evenement', dossier: 'Evenements'),
  pouvoir(code: 'pouvoir', dossier: 'Pouvoirs'),
  objet(code: 'objet', dossier: 'Objets'),
  espece(code: 'espece', dossier: 'Especes'),
  note(code: 'note', dossier: 'Notes')
  ;

  const TypeEntite({required this.code, required this.dossier});

  /// Valeur du champ `type:` dans le front-matter YAML.
  final String code;

  /// Nom du dossier par défaut dans le coffre.
  final String dossier;

  /// Retrouve un type à partir de son [code], sans tenir compte de la casse
  /// ni des espaces autour. Renvoie `null` si le code est inconnu (type
  /// personnalisé ou fichier Obsidian sans type).
  static TypeEntite? depuisCode(String code) {
    final String normalise = code.trim().toLowerCase();
    for (final TypeEntite type in TypeEntite.values) {
      if (type.code == normalise) return type;
    }
    return null;
  }
}
