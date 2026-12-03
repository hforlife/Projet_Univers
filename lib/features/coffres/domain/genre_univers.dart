/// Genre d'un univers, choisi à la création (étape 2 de l'assistant) et
/// enregistré dans `config.json`.
enum GenreUnivers {
  fantasy(code: 'fantasy'),
  scienceFiction(code: 'science_fiction'),
  historique(code: 'historique'),
  contemporain(code: 'contemporain'),
  mythes(code: 'mythes'),
  fantastique(code: 'fantastique'),
  aventure(code: 'aventure'),
  autre(code: 'autre');

  new({required this.code});

  /// Valeur enregistrée dans `config.json`.
  final String code;

  static GenreUnivers? depuisCode(String? code) {
    for (final GenreUnivers g in GenreUnivers.values) {
      if (g.code == code) return g;
    }
    return null;
  }
}
