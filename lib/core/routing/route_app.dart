/// Routes de l'application : un seul endroit où les chemins sont écrits.
enum RouteApp {
  accueil(chemin: '/'),
  espace(chemin: '/espace'),
  nouveauCoffre(chemin: '/coffres/nouveau'),
  fiche(chemin: '/fiche'),
  manuscrit(chemin: '/manuscrit'),
  parametres(chemin: '/parametres');

  new({required this.chemin});

  /// Paramètre de requête de la route [fiche] : chemin relatif de la
  /// fiche dans le coffre.
  static const String parametreChemin = 'chemin';

  /// Chemin go_router de la route.
  final String chemin;
}
