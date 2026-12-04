/// Routes de l'application : un seul endroit où les chemins sont écrits.
enum RouteApp {
  accueil(chemin: '/'),
  espace(chemin: '/espace'),
  nouveauCoffre(chemin: '/coffres/nouveau'),
  fiche(chemin: '/fiche'),
  manuscrit(chemin: '/manuscrit'),
  lecture(chemin: '/lire'),
  graphe(chemin: '/graphe'),
  toile(chemin: '/toile'),
  carte(chemin: '/carte'),
  editeurCarte(chemin: '/carte/editer'),
  sauvegardes(chemin: '/sauvegardes'),
  corbeille(chemin: '/corbeille'),
  guide(chemin: '/guide'),
  parametres(chemin: '/parametres');

  new({required this.chemin});

  /// Paramètre de requête de la route [fiche] : chemin relatif de la
  /// fiche dans le coffre.
  static const String parametreChemin = 'chemin';

  /// Paramètre de la route [graphe] : id de la fiche au centre.
  static const String parametreCentre = 'centre';

  /// Paramètre de la route [lecture] : `livre` ou `wiki`.
  static const String parametreMode = 'mode';

  /// Chemin go_router de la route.
  final String chemin;
}
