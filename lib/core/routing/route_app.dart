/// Routes de l'application : un seul endroit où les chemins sont écrits.
enum RouteApp {
  accueil(chemin: '/'),
  espace(chemin: '/espace'),
  nouveauCoffre(chemin: '/coffres/nouveau'),
  parametres(chemin: '/parametres')
  ;

  const RouteApp({required this.chemin});

  /// Chemin go_router de la route.
  final String chemin;
}
