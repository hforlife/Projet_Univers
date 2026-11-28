import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/core/widgets/decor_univers.dart';
import 'package:projet_univers/core/widgets/etat_vide.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/plateforme_coffres.dart';
import 'package:projet_univers/features/coffres/domain/coffre.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/fiche_screen.dart';
import 'package:projet_univers/features/entites/presentation/manuscrit_screen.dart';
import 'package:projet_univers/features/espace/application/onglets_controleur.dart';
import 'package:projet_univers/features/espace/domain/section_espace.dart';
import 'package:projet_univers/features/espace/presentation/explorateur_vue.dart';
import 'package:projet_univers/features/espace/presentation/palette_commandes.dart';
import 'package:projet_univers/features/graphe/presentation/graphe_vue.dart';
import 'package:projet_univers/features/recherche/presentation/recherche_vue.dart';
import 'package:projet_univers/features/sauvegardes/application/sauvegardes_providers.dart';
import 'package:projet_univers/features/tags/presentation/arbre_tags_vue.dart';
import 'package:projet_univers/features/toiles/presentation/toiles_vue.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesEspace {
  static const Key palette = Key('espace.palette');
  static const Key barreOnglets = Key('espace.onglets');
  static Key onglet(String chemin) => Key('espace.onglet.$chemin');
  static Key fermerOnglet(String chemin) => Key('espace.fermer.$chemin');
}

/// Espace de travail du coffre ouvert.
///
/// - Grand écran : rail des sections à gauche, ONGLETS de fiches ouvertes
///   au-dessus du contenu.
/// - Petit écran (mobile) : barre de navigation en bas ; une fiche s'ouvre
///   dans un écran à part.
///
/// Ctrl+K (Cmd+K sur macOS) ouvre la palette de commandes ; Ctrl+W ferme
/// l'onglet actif.
class EspaceScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<EspaceScreen> createState() => _EspaceScreenState();
}

class _EspaceScreenState extends ConsumerState<EspaceScreen> {
  SectionEspace _section = SectionEspace.fiches;

  void _choisirSection(SectionEspace s) {
    setState(() => _section = s);
    ref.read(ongletsProvider.notifier).afficherSection();
  }

  List<ActionPalette> _actions(AppLocalizations l10n, Coffre coffre) =>
      <ActionPalette>[
        ActionPalette(
          libelle: l10n.ficheNouvelle,
          icone: Icons.add,
          lancer: () => unawaited(ActionsFiches.creer(context, ref)),
        ),
        ActionPalette(
          libelle: l10n.sectionRecherche,
          icone: Icons.search,
          lancer: () => _choisirSection(SectionEspace.recherche),
        ),
        ActionPalette(
          libelle: l10n.sectionTags,
          icone: Icons.sell_outlined,
          lancer: () => _choisirSection(SectionEspace.tags),
        ),
        ActionPalette(
          libelle: l10n.sectionGraphe,
          icone: Icons.hub_outlined,
          lancer: () => _choisirSection(SectionEspace.graphe),
        ),
        ActionPalette(
          libelle: l10n.sectionManuscrit,
          icone: Icons.menu_book_outlined,
          lancer: () => _choisirSection(SectionEspace.manuscrit),
        ),
        ActionPalette(
          libelle: l10n.espaceExporter,
          icone: Icons.archive_outlined,
          lancer: () => unawaited(_exporter(coffre)),
        ),
        ActionPalette(
          libelle: l10n.sauvegardesTitre,
          icone: Icons.history_outlined,
          lancer: () => unawaited(context.push(RouteApp.sauvegardes.chemin)),
        ),
        ActionPalette(
          libelle: l10n.espaceReconstruireIndex,
          icone: Icons.manage_search_outlined,
          lancer: () => unawaited(_reconstruireIndex()),
        ),
        ActionPalette(
          libelle: l10n.actionParametres,
          icone: Icons.settings_outlined,
          lancer: () => unawaited(context.push(RouteApp.parametres.chemin)),
        ),
        ActionPalette(
          libelle: l10n.espaceFermer,
          icone: Icons.logout,
          lancer: () => unawaited(_fermerCoffre()),
        ),
      ];

  Future<void> _palette(AppLocalizations l10n, Coffre coffre) async {
    final ChoixPalette? choix = await PaletteCommandes.afficher(
      context,
      _actions(l10n, coffre),
    );
    if (!mounted || choix == null) return;
    switch (choix) {
      case OuvrirFiche(:final nom):
        await ActionsFiches.ouvrir(context, nom.chemin);
      case CreerFiche(:final String titre):
        await ActionsFiches.creerAvecTitre(context, ref, titre);
      case LancerAction(:final ActionPalette action):
        action.lancer();
    }
  }

  Future<void> _fermerCoffre() async {
    await ref.read(coffreOuvertControleurProvider.notifier).fermer();
    if (mounted) context.go(RouteApp.accueil.chemin);
  }

  /// Vide l'index et le reconstruit à partir des fichiers.
  Future<void> _reconstruireIndex() async {
    final EntiteService? service = ref.read(entiteServiceProvider);
    if (service == null) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ScaffoldMessengerState messager = ScaffoldMessenger.of(context)
      ..showSnackBar(SnackBar(content: Text(l10n.espaceIndexEnCours)));
    final Result<BilanSynchronisation> r = await service.reconstruireIndex();
    if (!mounted) return;
    messager.hideCurrentSnackBar();
    switch (r) {
      case Succes<BilanSynchronisation>(:final BilanSynchronisation valeur):
        messager.showSnackBar(
          SnackBar(content: Text(l10n.espaceIndexReconstruit(valeur.indexees))),
        );
      case Echec<BilanSynchronisation>(:final failure):
        afficherEchec(context, failure);
    }
  }

  Future<void> _exporter(Coffre coffre) async {
    final PlateformeCoffres plateforme = ref.read(plateformeCoffresProvider);
    final String nomZip = '${p.basename(coffre.racine)}.zip';
    final String? destination = plateforme.coffresDansDossierAppli
        ? p.join(await plateforme.dossierExports(), nomZip)
        : await plateforme.choisirDestinationZip(nomSuggere: nomZip);
    if (destination == null) return;
    final Result<String> r = await ref
        .read(coffreOuvertControleurProvider.notifier)
        .exporterZip(destination);
    if (!mounted) return;
    switch (r) {
      case Succes<String>(:final String valeur):
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).espaceExporte(valeur)),
          ),
        );
      case Echec<String>(:final failure):
        afficherEchec(context, failure);
    }
  }

  Widget _vueSection(Coffre coffre) => switch (_section) {
    SectionEspace.fiches => ExplorateurVue(
      key: const PageStorageKey<String>('section.fiches'),
      entete: _EnteteCoffre(coffre: coffre),
    ),
    SectionEspace.recherche => const RechercheVue(),
    SectionEspace.tags => const ArbreTagsVue(),
    SectionEspace.graphe => const GrapheVue(),
    SectionEspace.toiles => const ToilesVue(),
    SectionEspace.manuscrit => const ManuscritScreen(avecBarre: false),
  };

  static IconData _icone(SectionEspace s) => switch (s) {
    SectionEspace.fiches => Icons.folder_copy_outlined,
    SectionEspace.recherche => Icons.search,
    SectionEspace.tags => Icons.sell_outlined,
    SectionEspace.graphe => Icons.hub_outlined,
    SectionEspace.toiles => Icons.dashboard_outlined,
    SectionEspace.manuscrit => Icons.menu_book_outlined,
  };

  static String _libelle(AppLocalizations l10n, SectionEspace s) => switch (s) {
    SectionEspace.fiches => l10n.sectionFiches,
    SectionEspace.recherche => l10n.sectionRecherche,
    SectionEspace.tags => l10n.sectionTags,
    SectionEspace.graphe => l10n.sectionGraphe,
    SectionEspace.toiles => l10n.sectionToiles,
    SectionEspace.manuscrit => l10n.sectionManuscrit,
  };

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final CoffreOuvert? ouvert = ref.watch(coffreOuvertControleurProvider);

    if (ouvert == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.espaceTitre)),
        body: EtatVide(
          icone: Icons.inventory_2_outlined,
          titre: l10n.espaceAucunCoffre,
          detail: l10n.espaceAucunCoffreDetail,
          action: FilledButton.tonal(
            onPressed: () => context.go(RouteApp.accueil.chemin),
            child: Text(l10n.actionRetourAccueil),
          ),
        ),
      );
    }

    final Coffre coffre = ouvert.coffre;
    final EtatOnglets onglets = ref.watch(ongletsProvider);
    // Tant que l'espace est affiché : réindexation des fichiers modifiés
    // hors de l'appli, et sauvegardes automatiques.
    ref.listen(changementsExternesProvider, (_, _) {});
    ref.watch(sauvegardeAutomatiqueProvider);
    final bool grand =
        MediaQuery.sizeOf(context).width >= ActionsFiches.largeurOnglets;
    final bool sectionVisible = !grand || onglets.actif == null;

    final AppBar barre = AppBar(
      title: Text(coffre.nom),
      actions: <Widget>[
        IconButton(
          key: ClesEspace.palette,
          tooltip: l10n.paletteRaccourci,
          icon: const Icon(Icons.keyboard_command_key),
          onPressed: () => _palette(l10n, coffre),
        ),
        IconButton(
          tooltip: l10n.espaceExporter,
          icon: const Icon(Icons.archive_outlined),
          onPressed: () => _exporter(coffre),
        ),
        IconButton(
          tooltip: l10n.sauvegardesTitre,
          icon: const Icon(Icons.history_outlined),
          onPressed: () => context.push(RouteApp.sauvegardes.chemin),
        ),
        IconButton(
          tooltip: l10n.espaceFermer,
          icon: const Icon(Icons.logout),
          onPressed: _fermerCoffre,
        ),
        IconButton(
          tooltip: l10n.actionParametres,
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => context.push(RouteApp.parametres.chemin),
        ),
      ],
    );

    final Widget? bouton = sectionVisible && _section == SectionEspace.fiches
        ? FloatingActionButton.extended(
            onPressed: () => ActionsFiches.creer(context, ref),
            icon: const Icon(Icons.add),
            label: Text(l10n.ficheNouvelle),
          )
        : null;

    final Widget contenu = grand
        ? Scaffold(
            appBar: barre,
            floatingActionButton: bouton,
            body: FondUnivers(
              intensite: 0.6,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  NavigationRail(
                    selectedIndex: _section.index,
                    labelType: NavigationRailLabelType.all,
                    onDestinationSelected: (int i) =>
                        _choisirSection(SectionEspace.values[i]),
                    destinations: <NavigationRailDestination>[
                      for (final SectionEspace s in SectionEspace.values)
                        NavigationRailDestination(
                          icon: Icon(_icone(s)),
                          label: Text(_libelle(l10n, s)),
                        ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (onglets.chemins.isNotEmpty)
                          _BarreOnglets(
                            etat: onglets,
                            section: _libelle(l10n, _section),
                            iconeSection: _icone(_section),
                          ),
                        Expanded(
                          child: IndexedStack(
                            index: onglets.actif == null
                                ? 0
                                : 1 + onglets.chemins.indexOf(onglets.actif!),
                            children: <Widget>[
                              _vueSection(coffre),
                              for (final String c in onglets.chemins)
                                FicheScreen(
                                  key: ValueKey<String>('onglet-$c'),
                                  chemin: c,
                                  enOnglet: true,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          )
        : Scaffold(
            appBar: barre,
            floatingActionButton: bouton,
            body: FondUnivers(intensite: 0.6, child: _vueSection(coffre)),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _section.index,
              onDestinationSelected: (int i) =>
                  _choisirSection(SectionEspace.values[i]),
              destinations: <NavigationDestination>[
                for (final SectionEspace s in SectionEspace.values)
                  NavigationDestination(
                    icon: Icon(_icone(s)),
                    label: _libelle(l10n, s),
                  ),
              ],
            ),
          );

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            unawaited(_palette(l10n, coffre)),
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
            unawaited(_palette(l10n, coffre)),
        const SingleActivator(LogicalKeyboardKey.keyW, control: true): () {
          final String? actif = onglets.actif;
          if (actif != null) ref.read(ongletsProvider.notifier).fermer(actif);
        },
      },
      child: Focus(autofocus: true, child: contenu),
    );
  }
}

/// Onglets des fiches ouvertes, précédés de l'onglet de la section.
class _BarreOnglets extends ConsumerWidget {
  const new({
    required this.etat,
    required this.section,
    required this.iconeSection,
  });

  final EtatOnglets etat;
  final String section;
  final IconData iconeSection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final Map<String, String> titres = <String, String>{
      for (final ResumeFiche f
          in ref.watch(fichesIndexeesProvider).value ?? const <ResumeFiche>[])
        f.chemin: f.titre,
    };
    final Onglets onglets = ref.read(ongletsProvider.notifier);

    Widget onglet({
      required Key key,
      required String libelle,
      required IconData icone,
      required bool actif,
      required VoidCallback surTap,
      Widget? fermer,
    }) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: Espacements.xs),
      child: InputChip(
        key: key,
        avatar: Icon(icone, size: 18),
        label: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 180),
          child: Text(libelle, overflow: TextOverflow.ellipsis),
        ),
        selected: actif,
        showCheckmark: false,
        onPressed: surTap,
        deleteIcon: fermer,
        onDeleted: fermer == null ? null : () {},
      ),
    );

    return Material(
      key: ClesEspace.barreOnglets,
      color: theme.colorScheme.surfaceContainerLow,
      child: SizedBox(
        height: 52,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(
            horizontal: Espacements.s,
            vertical: Espacements.xs,
          ),
          children: <Widget>[
            onglet(
              key: const Key('espace.onglet.section'),
              libelle: section,
              icone: iconeSection,
              actif: etat.actif == null,
              surTap: onglets.afficherSection,
            ),
            for (final String c in etat.chemins)
              onglet(
                key: ClesEspace.onglet(c),
                libelle: titres[c] ?? p.posix.basenameWithoutExtension(c),
                icone: Icons.description_outlined,
                actif: etat.actif == c,
                surTap: () => onglets.activer(c),
                fermer: IconButton(
                  key: ClesEspace.fermerOnglet(c),
                  tooltip: l10n.ongletFermer,
                  iconSize: 16,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close),
                  onPressed: () => onglets.fermer(c),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Présentation du coffre en tête de l'explorateur.
class _EnteteCoffre extends StatelessWidget {
  const new({required this.coffre});

  final Coffre coffre;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final String? couverture = coffre.cheminCouverture;
    final bool afficherCouverture =
        couverture != null && File(couverture).existsSync();
    final StyleUnivers style = StyleUnivers.de(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Espacements.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (afficherCouverture) ...<Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(Rayons.grand),
              child: Image.file(
                File(couverture),
                height: 200,
                fit: BoxFit.cover,
                cacheHeight: 400,
              ),
            ),
            const SizedBox(height: Espacements.m),
          ],
          Text(coffre.nom, style: style.titreFiche.copyWith(fontSize: 34)),
          if (coffre.config.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Espacements.xs),
              child: Text(
                coffre.config.description,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontFamily: Polices.titres,
                  fontStyle: FontStyle.italic,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: Espacements.s),
          SelectableText(
            l10n.espaceDossier(coffre.racine),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: Espacements.m),
          const Ornement(largeur: 260),
        ],
      ),
    );
  }
}
