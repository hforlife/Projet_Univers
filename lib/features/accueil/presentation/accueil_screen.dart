import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/type_entite.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/theme/couleurs_entite.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/core/widgets/decor_univers.dart';
import 'package:projet_univers/features/accueil/presentation/widgets/apercu_types_fiches.dart';
import 'package:projet_univers/features/aide/presentation/guide_screen.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/presentation/actions_coffres.dart';
import 'package:projet_univers/features/coffres/presentation/widgets/section_coffres_recents.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';

/// Écran d'accueil : grande invitation (« Crée ton univers. »), actions
/// sur les coffres, coffres récents et types de fiches.
class AccueilScreen extends ConsumerWidget {
  const new({super.key});

  /// Largeur à partir de laquelle la constellation s'affiche à droite.
  static const double largeurDeuxColonnes = 980;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final StyleUnivers style = StyleUnivers.de(context);
    final PaletteUnivers p = style.palette;
    final CouleursEntite couleurs = CouleursEntite.de(context);
    final bool android = ref
        .watch(plateformeCoffresProvider)
        .coffresDansDossierAppli;

    final Widget texteHero = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(l10n.accueilAccroche, style: style.titreSection),
        const SizedBox(height: Espacements.m),
        Text.rich(
          TextSpan(
            children: <InlineSpan>[
              TextSpan(text: '${l10n.accueilTitreDebut}\n'),
              TextSpan(
                text: l10n.accueilTitreFin,
                style: TextStyle(fontStyle: FontStyle.italic, color: p.or),
              ),
            ],
          ),
          style: theme.textTheme.displayLarge?.copyWith(fontSize: 68),
        ),
        const SizedBox(height: Espacements.m),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Text(
            l10n.accueilSousTitre,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 19,
            ),
          ),
        ),
        const SizedBox(height: Espacements.xl),
        Wrap(
          spacing: Espacements.m,
          runSpacing: Espacements.m,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            FilledButton.icon(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: Espacements.xl,
                  vertical: Espacements.m + 2,
                ),
              ),
              onPressed: () => context.push(RouteApp.nouveauCoffre.chemin),
              icon: const Icon(Icons.auto_awesome_outlined),
              label: Text(
                l10n.accueilCreerCoffre(PorteeModeInterface.code(context)),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => ActionsCoffres.choisirEtOuvrir(context, ref),
              icon: const Icon(Icons.folder_open_outlined),
              label: Text(
                l10n.accueilOuvrirCoffre(PorteeModeInterface.code(context)),
              ),
            ),
          ],
        ),
        const SizedBox(height: Espacements.s),
        Wrap(
          spacing: Espacements.s,
          children: <Widget>[
            TextButton.icon(
              key: const Key('accueil.exemple'),
              onPressed: () => ActionsCoffres.ouvrirExemple(context, ref),
              icon: const Icon(Icons.travel_explore_outlined),
              label: Text(l10n.accueilExemple),
            ),
            TextButton.icon(
              key: const Key('accueil.guide'),
              onPressed: () => ouvrirGuide(context),
              icon: const Icon(Icons.menu_book_outlined),
              label: Text(l10n.guideOuvrir),
            ),
            TextButton.icon(
              onPressed: () => ActionsCoffres.importerZip(context, ref),
              icon: const Icon(Icons.unarchive_outlined),
              label: Text(
                l10n.accueilImporterZip(PorteeModeInterface.code(context)),
              ),
            ),
            // Android : pas de sélecteur de dossier libre ; un coffre
            // Obsidian s'importe en ZIP.
            if (!android)
              TextButton.icon(
                key: const Key('accueil.importerObsidian'),
                onPressed: () => ActionsCoffres.importerObsidian(context, ref),
                icon: const Icon(Icons.drive_folder_upload_outlined),
                label: Text(
                  l10n.accueilImporterObsidian(
                    PorteeModeInterface.code(context),
                  ),
                ),
              ),
          ],
        ),
      ],
    );

    return Scaffold(
      body: FondUnivers(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints c) {
              final bool large = c.maxWidth >= largeurDeuxColonnes;
              return SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: large ? Espacements.xxl : Espacements.l,
                  vertical: Espacements.m,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: Largeurs.pageMax,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _Barre(l10n: l10n),
                        SizedBox(
                          height: large ? Espacements.xxl : Espacements.l,
                        ),
                        if (large)
                          Row(
                            children: <Widget>[
                              Expanded(flex: 6, child: texteHero),
                              Expanded(
                                flex: 5,
                                child: AspectRatio(
                                  aspectRatio: 1,
                                  child: Constellation(
                                    couleurs: <Color>[
                                      for (final TypeEntite t
                                          in TypeEntite.values)
                                        couleurs.pour(t),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          )
                        else
                          texteHero,
                        const SizedBox(height: Espacements.xxl),
                        const Center(child: Ornement(largeur: 320)),
                        const SizedBox(height: Espacements.l),
                        const SectionCoffresRecents(),
                        const SizedBox(height: Espacements.xl),
                        const ApercuTypesFiches(),
                        const SizedBox(height: Espacements.xxl),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Marque (« Projet Univers » en capitales gravées) et paramètres.
class _Barre extends StatelessWidget {
  const new({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final StyleUnivers style = StyleUnivers.de(context);
    return Row(
      children: <Widget>[
        Icon(Icons.auto_stories_outlined, color: style.palette.or),
        const SizedBox(width: Espacements.s),
        Expanded(
          child: Text(
            l10n.appTitre,
            style: style.titreSection.copyWith(
              fontSize: 18,
              color: style.palette.texte,
            ),
          ),
        ),
        IconButton(
          tooltip: l10n.actionParametres,
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => context.push(RouteApp.parametres.chemin),
        ),
      ],
    );
  }
}
