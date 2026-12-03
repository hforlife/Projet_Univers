import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/widgets/etat_vide.dart';
import 'package:projet_univers/features/cartes/application/cartes_providers.dart';
import 'package:projet_univers/features/cartes/data/carte_repository.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/cartes/editeur/presentation/editeur_carte_screen.dart';
import 'package:projet_univers/features/cartes/editeur/presentation/nouvelle_carte.dart';
import 'package:projet_univers/features/cartes/presentation/dialogues_carte.dart';
import 'package:projet_univers/features/cartes/presentation/visionneuse_carte.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/corbeille/data/corbeille_repository.dart';
import 'package:projet_univers/features/espace/application/onglets_controleur.dart';

/// Clés des tests.
abstract final class ClesCartes {
  static const Key importer = Key('cartes.importer');
  static const Key dessiner = Key('cartes.dessiner');
  static const Key modifierDessin = Key('cartes.modifierDessin');
  static const Key filAriane = Key('cartes.filAriane');
  static const Key toutes = Key('cartes.toutes');
  static const Key menu = Key('cartes.menu');
  static Key carte(String chemin) => Key('cartes.carte.$chemin');
  static Key ariane(String chemin) => Key('cartes.ariane.$chemin');
}

/// Actions sur les cartes.
abstract final class ActionsCartes {
  /// Ouvre la carte [chemin] en plein écran (mini-carte d'une fiche).
  static void ouvrirEcran(BuildContext context, String chemin) => unawaited(
    context.push(
      Uri(
        path: RouteApp.carte.chemin,
        queryParameters: <String, String>{RouteApp.parametreChemin: chemin},
      ).toString(),
    ),
  );

  /// Choisit une image puis la découpe en tuiles (avec une attente
  /// visible) ; renvoie la carte créée.
  static Future<Carte?> importer(
    BuildContext context,
    WidgetRef ref, {
    String? parent,
  }) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final CarteRepository? depot = ref.read(carteRepositoryProvider);
    if (depot == null) return null;
    final String? image = await ref
        .read(plateformeCoffresProvider)
        .choisirImage();
    if (image == null || !context.mounted) return null;
    final String? titre = await dialogueTexte(
      context,
      titre: l10n.carteNouvelleTitre,
      libelle: l10n.carteNom,
      initial: p.basenameWithoutExtension(image),
    );
    if (titre == null || titre.isEmpty || !context.mounted) return null;
    final Result<Carte> r = await _avecAttente(
      context,
      l10n.carteImportEnCours,
      depot.importer(image: image, titre: titre, parent: parent),
    );
    ref.invalidate(cartesProvider);
    switch (r) {
      case Succes<Carte>(:final Carte valeur):
        return valeur;
      case Echec<Carte>(:final failure):
        if (context.mounted) afficherEchec(context, failure);
        return null;
    }
  }

  /// Ajoute à [carte] un fond daté (autre image, même cadrage).
  static Future<void> ajouterVersion(
    BuildContext context,
    WidgetRef ref,
    Carte carte,
  ) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final CarteRepository? depot = ref.read(carteRepositoryProvider);
    if (depot == null) return;
    final String? image = await ref
        .read(plateformeCoffresProvider)
        .choisirImage();
    if (image == null || !context.mounted) return;
    final String? date = await dialogueTexte(
      context,
      titre: l10n.carteAjouterVersion,
      libelle: l10n.carteVersionDate,
    );
    if (date == null || date.isEmpty || !context.mounted) return;
    final Result<Carte> r = await _avecAttente(
      context,
      l10n.carteImportEnCours,
      depot.ajouterVersion(
        carte,
        image: image,
        epoque: int.tryParse(date) ?? date,
        libelle: date,
      ),
    );
    ref.invalidate(cartesProvider);
    if (r case Echec<Carte>(:final failure) when context.mounted) {
      afficherEchec(context, failure);
    }
  }

  static Future<T> _avecAttente<T>(
    BuildContext context,
    String message,
    Future<T> travail,
  ) async {
    final NavigatorState nav = Navigator.of(context);
    // ignore: unnecessary_unawaited, attente fermée dans le finally.
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) => AlertDialog(
          content: Row(
            children: <Widget>[
              const SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(),
              ),
              const SizedBox(width: Espacements.l),
              Expanded(child: Text(message)),
            ],
          ),
        ),
      ),
    );
    try {
      return await travail;
    } finally {
      nav.pop();
    }
  }
}

/// Section « Cartes » : la liste des cartes, ou la carte ouverte.
class CartesVue extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? ouverte = ref.watch(carteOuverteProvider);
    if (ouverte != null) {
      return NavigateurCarte(
        chemin: ouverte,
        surChemin: (String? c) =>
            ref.read(carteOuverteProvider.notifier).ouvrir(c),
        surFiche: (String c) => ref.read(ongletsProvider.notifier).ouvrir(c),
      );
    }
    return const _ListeCartes();
  }
}

class _ListeCartes extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final List<Carte>? cartes = ref.watch(cartesProvider).value;
    final CarteRepository? depot = ref.watch(carteRepositoryProvider);
    if (cartes == null || depot == null) {
      return const Center(child: CircularProgressIndicator());
    }
    Future<void> importer() async {
      final Carte? c = await ActionsCartes.importer(context, ref);
      if (c != null) ref.read(carteOuverteProvider.notifier).ouvrir(c.chemin);
    }

    Future<void> dessiner() async {
      final Carte? c = await creerCarteDessinee(context, ref);
      if (c == null || !context.mounted) return;
      ref.read(carteOuverteProvider.notifier).ouvrir(c.chemin);
      ouvrirEditeurCarte(context, c.chemin);
    }

    final Widget bouton = Wrap(
      spacing: Espacements.s,
      runSpacing: Espacements.s,
      alignment: WrapAlignment.center,
      children: <Widget>[
        FilledButton.icon(
          key: ClesCartes.dessiner,
          onPressed: () => unawaited(dessiner()),
          icon: const Icon(Icons.draw_outlined),
          label: Text(l10n.carteDessiner),
        ),
        OutlinedButton.icon(
          key: ClesCartes.importer,
          onPressed: () => unawaited(importer()),
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(l10n.carteImporter),
        ),
      ],
    );
    if (cartes.isEmpty) {
      return EtatVide(
        icone: Icons.map_outlined,
        titre: l10n.cartesVideTitre,
        detail: l10n.cartesVideDetail,
        action: bouton,
      );
    }
    // Les cartes du haut d'abord (les sous-cartes s'ouvrent depuis elles).
    final List<Carte> tri = <Carte>[
      ...cartes.where((Carte c) => c.parent == null),
      ...cartes.where((Carte c) => c.parent != null),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(Espacements.m),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  l10n.sectionCartes,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              bouton,
            ],
          ),
        ),
        Expanded(
          child: GridView.extent(
            padding: const EdgeInsets.all(Espacements.m),
            maxCrossAxisExtent: 280,
            mainAxisSpacing: Espacements.m,
            crossAxisSpacing: Espacements.m,
            childAspectRatio: 4 / 3,
            children: <Widget>[
              for (final Carte c in tri)
                Card(
                  key: ClesCartes.carte(c.chemin),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => ref
                        .read(carteOuverteProvider.notifier)
                        .ouvrir(c.chemin),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Expanded(
                          child: Image.file(
                            File(depot.apercu(c)),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const Icon(Icons.map_outlined, size: 48),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(Espacements.s),
                          child: Text(
                            c.titre,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Une carte avec son fil d'Ariane (Monde › Alabasta › Alubarna) et ses
/// actions.
class NavigateurCarte extends ConsumerWidget {
  const new({
    required this.chemin,
    required this.surChemin,
    this.surFiche,
    super.key,
  });

  final String chemin;

  /// Ouvre une autre carte ; `null` : retour à la liste.
  final ValueChanged<String?> surChemin;
  final ValueChanged<String>? surFiche;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final List<Carte>? cartes = ref.watch(cartesProvider).value;
    if (cartes == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final Map<String, Carte> parChemin = <String, Carte>{
      for (final Carte c in cartes) c.chemin: c,
    };
    final Carte? carte = parChemin[chemin];
    if (carte == null) {
      return EtatVide(
        icone: Icons.map_outlined,
        titre: l10n.carteIntrouvable,
        action: TextButton(
          onPressed: () => surChemin(null),
          child: Text(l10n.carteToutes),
        ),
      );
    }
    // Chaîne des parents, sans boucle.
    final List<Carte> fil = <Carte>[carte];
    for (
      Carte? c = parChemin[carte.parent];
      c != null && !fil.contains(c) && fil.length < 12;
      c = parChemin[c.parent]
    ) {
      fil.insert(0, c);
    }
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Espacements.s,
            vertical: Espacements.xs,
          ),
          child: Row(
            key: ClesCartes.filAriane,
            children: <Widget>[
              TextButton.icon(
                key: ClesCartes.toutes,
                onPressed: () => surChemin(null),
                icon: const Icon(Icons.map_outlined, size: 18),
                label: Text(l10n.carteToutes),
              ),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      for (final Carte c in fil) ...<Widget>[
                        const Icon(Icons.chevron_right, size: 18),
                        TextButton(
                          key: ClesCartes.ariane(c.chemin),
                          onPressed: c == carte
                              ? null
                              : () => surChemin(c.chemin),
                          child: Text(
                            c.titre,
                            style: c == carte
                                ? theme.textTheme.titleSmall
                                : null,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              PopupMenuButton<VoidCallback>(
                key: ClesCartes.menu,
                onSelected: (VoidCallback f) => f(),
                itemBuilder: (BuildContext context) =>
                    <PopupMenuEntry<VoidCallback>>[
                      if (carte.dessin != null)
                        PopupMenuItem<VoidCallback>(
                          key: ClesCartes.modifierDessin,
                          value: () =>
                              ouvrirEditeurCarte(context, carte.chemin),
                          child: Text(l10n.carteModifierDessin),
                        ),
                      PopupMenuItem<VoidCallback>(
                        value: () => unawaited(() async {
                          final Carte? c = await creerCarteDessinee(
                            context,
                            ref,
                            parent: carte.chemin,
                          );
                          if (c != null) surChemin(c.chemin);
                        }()),
                        child: Text(l10n.carteDessinerSousCarte),
                      ),
                      PopupMenuItem<VoidCallback>(
                        value: () => unawaited(() async {
                          final Carte? c = await ActionsCartes.importer(
                            context,
                            ref,
                            parent: carte.chemin,
                          );
                          if (c != null) surChemin(c.chemin);
                        }()),
                        child: Text(l10n.carteImporterSousCarte),
                      ),
                      if (carte.dessin == null)
                        PopupMenuItem<VoidCallback>(
                          value: () => unawaited(
                            ActionsCartes.ajouterVersion(context, ref, carte),
                          ),
                          child: Text(l10n.carteAjouterVersion),
                        ),
                      PopupMenuItem<VoidCallback>(
                        value: () => unawaited(() async {
                          final Result<ElementCorbeille> r = await ref
                              .read(carteRepositoryProvider)!
                              .supprimer(carte);
                          ref.invalidate(cartesProvider);
                          if (!context.mounted) return;
                          switch (r) {
                            case Succes<ElementCorbeille>():
                              surChemin(carte.parent);
                            case Echec<ElementCorbeille>(:final failure):
                              afficherEchec(context, failure);
                          }
                        }()),
                        child: Text(l10n.carteSupprimer),
                      ),
                    ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: VisionneuseCarte(
            key: ValueKey<String>(carte.chemin),
            carte: carte,
            surFiche: surFiche,
            surSousCarte: surChemin,
          ),
        ),
      ],
    );
  }
}

/// Carte en plein écran (ouverte depuis la mini-carte d'une fiche).
class CarteScreen extends ConsumerStatefulWidget {
  const new({required this.chemin, super.key});

  final String chemin;

  @override
  ConsumerState<CarteScreen> createState() => _EtatCarteScreen();
}

class _EtatCarteScreen extends ConsumerState<CarteScreen> {
  late String _chemin = widget.chemin;

  void _retour() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(RouteApp.espace.chemin);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: BackButton(onPressed: _retour),
      title: Text(AppLocalizations.of(context).sectionCartes),
    ),
    body: NavigateurCarte(
      chemin: _chemin,
      surChemin: (String? c) {
        if (c == null) {
          ref.read(carteOuverteProvider.notifier).ouvrir(null);
          _retour();
        } else {
          setState(() => _chemin = c);
        }
      },
      surFiche: (String c) {
        ref.read(ongletsProvider.notifier).ouvrir(c);
        _retour();
      },
    ),
  );
}
