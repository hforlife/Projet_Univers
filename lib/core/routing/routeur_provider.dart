import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:projet_univers/core/routing/page_introuvable.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/features/accueil/presentation/accueil_screen.dart';
import 'package:projet_univers/features/aide/presentation/guide_screen.dart';
import 'package:projet_univers/features/cartes/editeur/presentation/editeur_carte_screen.dart';
import 'package:projet_univers/features/cartes/presentation/cartes_vue.dart';
import 'package:projet_univers/features/coffres/presentation/assistant_creation_screen.dart';
import 'package:projet_univers/features/corbeille/presentation/corbeille_screen.dart';
import 'package:projet_univers/features/entites/presentation/fiche_screen.dart';
import 'package:projet_univers/features/espace/presentation/espace_screen.dart';
import 'package:projet_univers/features/graphe/presentation/graphe_screen.dart';
import 'package:projet_univers/features/manuscrit/presentation/lecture_screen.dart';
import 'package:projet_univers/features/manuscrit/presentation/manuscrit_screen.dart';
import 'package:projet_univers/features/parametres/presentation/parametres_screen.dart';
import 'package:projet_univers/features/sauvegardes/presentation/sauvegardes_screen.dart';
import 'package:projet_univers/features/toiles/presentation/toile_screen.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'routeur_provider.g.dart';

/// Routeur de l'application, créé une seule fois.
@Riverpod(keepAlive: true)
GoRouter routeur(Ref ref) {
  final GoRouter routeur = GoRouter(
    initialLocation: RouteApp.accueil.chemin,
    routes: <RouteBase>[
      GoRoute(
        path: RouteApp.accueil.chemin,
        name: RouteApp.accueil.name,
        builder: (BuildContext context, GoRouterState state) =>
            const AccueilScreen(),
      ),
      GoRoute(
        path: RouteApp.espace.chemin,
        name: RouteApp.espace.name,
        builder: (BuildContext context, GoRouterState state) =>
            const EspaceScreen(),
      ),
      GoRoute(
        path: RouteApp.nouveauCoffre.chemin,
        name: RouteApp.nouveauCoffre.name,
        builder: (BuildContext context, GoRouterState state) =>
            const AssistantCreationScreen(),
      ),
      GoRoute(
        path: RouteApp.fiche.chemin,
        name: RouteApp.fiche.name,
        builder: (BuildContext context, GoRouterState state) => FicheScreen(
          chemin: state.uri.queryParameters[RouteApp.parametreChemin] ?? '',
        ),
      ),
      GoRoute(
        path: RouteApp.manuscrit.chemin,
        name: RouteApp.manuscrit.name,
        builder: (BuildContext context, GoRouterState state) =>
            const ManuscritScreen(),
      ),
      GoRoute(
        path: RouteApp.lecture.chemin,
        name: RouteApp.lecture.name,
        builder: (BuildContext context, GoRouterState state) => LectureScreen(
          chemin: state.uri.queryParameters[RouteApp.parametreChemin] ?? '',
          mode: ModeLecture.depuis(
            state.uri.queryParameters[RouteApp.parametreMode],
          ),
        ),
      ),
      GoRoute(
        path: RouteApp.graphe.chemin,
        name: RouteApp.graphe.name,
        builder: (BuildContext context, GoRouterState state) => GrapheScreen(
          centre: state.uri.queryParameters[RouteApp.parametreCentre],
        ),
      ),
      GoRoute(
        path: RouteApp.toile.chemin,
        name: RouteApp.toile.name,
        builder: (BuildContext context, GoRouterState state) => ToileScreen(
          chemin: state.uri.queryParameters[RouteApp.parametreChemin] ?? '',
        ),
      ),
      GoRoute(
        path: RouteApp.carte.chemin,
        name: RouteApp.carte.name,
        builder: (BuildContext context, GoRouterState state) => CarteScreen(
          chemin: state.uri.queryParameters[RouteApp.parametreChemin] ?? '',
        ),
      ),
      GoRoute(
        path: RouteApp.editeurCarte.chemin,
        name: RouteApp.editeurCarte.name,
        builder: (BuildContext context, GoRouterState state) =>
            EditeurCarteScreen(
              chemin: state.uri.queryParameters[RouteApp.parametreChemin] ?? '',
            ),
      ),
      GoRoute(
        path: RouteApp.sauvegardes.chemin,
        name: RouteApp.sauvegardes.name,
        builder: (BuildContext context, GoRouterState state) =>
            const SauvegardesScreen(),
      ),
      GoRoute(
        path: RouteApp.corbeille.chemin,
        name: RouteApp.corbeille.name,
        builder: (BuildContext context, GoRouterState state) =>
            const CorbeilleScreen(),
      ),
      GoRoute(
        path: RouteApp.guide.chemin,
        name: RouteApp.guide.name,
        builder: (BuildContext context, GoRouterState state) =>
            const GuideScreen(),
      ),
      GoRoute(
        path: RouteApp.parametres.chemin,
        name: RouteApp.parametres.name,
        builder: (BuildContext context, GoRouterState state) =>
            const ParametresScreen(),
      ),
    ],
    errorBuilder: (BuildContext context, GoRouterState state) =>
        PageIntrouvable(chemin: state.uri.toString()),
  );
  ref.onDispose(routeur.dispose);
  return routeur;
}
