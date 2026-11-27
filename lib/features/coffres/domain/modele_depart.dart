/// Modèle de départ proposé par l'assistant de création.
///
/// Tous les modèles créent l'arborescence standard ; ils diffèrent par
/// les notes d'accompagnement déposées dans `Notes/`.
enum ModeleDepart {
  /// Arborescence seule, aucune fiche.
  vide(code: 'vide'),

  /// Univers original : notes « Bienvenue » et « Vision de l'univers ».
  monUnivers(code: 'mon_univers'),

  /// Cartographie d'un univers existant (usage personnel) : note
  /// « Œuvre d'origine ».
  universExistant(code: 'univers_existant')
  ;

  const ModeleDepart({required this.code});

  /// Valeur enregistrée dans `config.json`.
  final String code;

  static ModeleDepart? depuisCode(String? code) {
    for (final ModeleDepart modele in ModeleDepart.values) {
      if (modele.code == code) return modele;
    }
    return null;
  }
}
