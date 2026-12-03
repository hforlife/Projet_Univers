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
import 'package:projet_univers/features/aide/domain/sujet_aide.dart';
import 'package:projet_univers/features/aide/presentation/aide.dart';
import 'package:projet_univers/features/calendriers/presentation/chronologie_vue.dart';
import 'package:projet_univers/features/cartes/presentation/cartes_vue.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/plateforme_coffres.dart';
import 'package:projet_univers/features/coffres/domain/coffre.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/corbeille/application/corbeille_providers.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/fiche_screen.dart';
import 'package:projet_univers/features/espace/application/onglets_controleur.dart';
import 'package:projet_univers/features/espace/domain/section_espace.dart';
import 'package:projet_univers/features/espace/presentation/coque_espace.dart';
import 'package:projet_univers/features/espace/presentation/explorateur_vue.dart';
import 'package:projet_univers/features/espace/presentation/palette_commandes.dart';
import 'package:projet_univers/features/graphe/presentation/graphe_vue.dart';
import 'package:projet_univers/features/historique/application/historique.dart';
import 'package:projet_univers/features/historique/domain/commande.dart';
import 'package:projet_univers/features/historique/presentation/actions_historique.dart';
import 'package:projet_univers/features/manuscrit/presentation/manuscrit_screen.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';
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
/// - Grand écran : barre du haut (coffre, recherche, « Nouvelle fiche »),
///   rail des sections, panneau « Explorateur » (fiches par type), puis
///   le contenu avec les ONGLETS des fiches ouvertes.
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
  /// Largeur à partir de laquelle le panneau « Explorateur » s'affiche.
  static const double largeurExplorateur = 1100;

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
          libelle: l10n.sectionToiles,
          icone: Icons.gesture,
          lancer: () => _choisirSection(SectionEspace.toiles),
        ),
        ActionPalette(
          libelle: l10n.sectionCartes,
          icone: Icons.map_outlined,
          lancer: () => _choisirSection(SectionEspace.cartes),
        ),
        ActionPalette(
          libelle: l10n.sectionChronologie,
          icone: Icons.timeline,
          lancer: () => _choisirSection(SectionEspace.chronologie),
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
          libelle: l10n.aideTitre,
          icone: Icons.help_outline,
          lancer: _aide,
        ),
        ActionPalette(
          libelle: l10n.actionParametres,
          icone: Icons.settings_outlined,
          lancer: () => unawaited(context.push(RouteApp.parametres.chemin)),
        ),
        ActionPalette(
          libelle: l10n.espaceFermer(PorteeModeInterface.code(context)),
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

  /// Sujet d'aide de la section [s].
  static SujetAide sujetSection(SectionEspace s) => switch (s) {
    SectionEspace.fiches => SujetAide.fiches,
    SectionEspace.recherche => SujetAide.recherche,
    SectionEspace.tags => SujetAide.tags,
    SectionEspace.graphe => SujetAide.graphe,
    SectionEspace.toiles => SujetAide.toiles,
    SectionEspace.cartes => SujetAide.cartes,
    SectionEspace.chronologie => SujetAide.chronologie,
    SectionEspace.manuscrit => SujetAide.manuscrit,
  };

  /// Aide de ce qui est affiché : la fiche de l'onglet actif, sinon la
  /// section.
  void _aide() => unawaited(
    ouvrirAide(
      context,
      sujet: ref.read(ongletsProvider).actif != null
          ? SujetAide.fiche
          : sujetSection(_section),
    ),
  );

  Widget _vueSection(Coffre coffre) => BulleAide(
    key: ValueKey<SectionEspace>(_section),
    sujet: sujetSection(_section),
    child: _vueSectionSeule(coffre),
  );

  Widget _vueSectionSeule(Coffre coffre) => switch (_section) {
    SectionEspace.fiches => ExplorateurVue(
      key: const PageStorageKey<String>('section.fiches'),
      entete: _EnteteCoffre(coffre: coffre),
    ),
    SectionEspace.recherche => const RechercheVue(),
    SectionEspace.tags => const ArbreTagsVue(),
    SectionEspace.graphe => const GrapheVue(),
    SectionEspace.toiles => const ToilesVue(),
    SectionEspace.cartes => const CartesVue(),
    SectionEspace.chronologie => const ChronologieVue(),
    SectionEspace.manuscrit => const ManuscritScreen(avecBarre: false),
  };

  /// Entrées du menu « ⋮ » (ordinateur et mobile).
  List<PopupMenuEntry<VoidCallback>> _menu(
    AppLocalizations l10n,
    Coffre coffre,
  ) {
    PopupMenuItem<VoidCallback> item(
      IconData icone,
      String texte,
      VoidCallback action,
    ) => PopupMenuItem<VoidCallback>(
      value: action,
      child: ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Icon(icone, size: 20),
        title: Text(texte),
      ),
    );
    final EtatHistorique historique = ref.read(historiqueProvider);
    final Commande? aAnnuler = historique.prochaineAAnnuler;
    final Commande? aRetablir = historique.prochaineARetablir;
    return <PopupMenuEntry<VoidCallback>>[
      if (aAnnuler != null)
        item(
          Icons.undo,
          l10n.historiqueAnnulerAction(aAnnuler.libelle(l10n)),
          () => unawaited(ActionsHistorique.annuler(context)),
        ),
      if (aRetablir != null)
        item(
          Icons.redo,
          l10n.historiqueRetablirAction(aRetablir.libelle(l10n)),
          () => unawaited(ActionsHistorique.retablir(context)),
        ),
      if (aAnnuler != null || aRetablir != null) const PopupMenuDivider(),
      item(
        Icons.manage_search,
        l10n.sectionRecherche,
        () => _choisirSection(SectionEspace.recherche),
      ),
      item(
        Icons.sell_outlined,
        l10n.sectionTags,
        () => _choisirSection(SectionEspace.tags),
      ),
      const PopupMenuDivider(),
      item(
        Icons.archive_outlined,
        l10n.espaceExporter,
        () => unawaited(_exporter(coffre)),
      ),
      item(
        Icons.history_outlined,
        l10n.sauvegardesTitre,
        () => unawaited(context.push(RouteApp.sauvegardes.chemin)),
      ),
      item(
        Icons.delete_outline,
        l10n.corbeilleTitre,
        () => unawaited(context.push(RouteApp.corbeille.chemin)),
      ),
      item(
        Icons.refresh,
        l10n.espaceReconstruireIndex,
        () => unawaited(_reconstruireIndex()),
      ),
      item(
        Icons.settings_outlined,
        l10n.actionParametres,
        () => unawaited(context.push(RouteApp.parametres.chemin)),
      ),
      item(Icons.help_outline, l10n.aideOuvrir, _aide),
      const PopupMenuDivider(),
      item(
        Icons.logout,
        l10n.espaceFermer(PorteeModeInterface.code(context)),
        () => unawaited(_fermerCoffre()),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final CoffreOuvert? ouvert = ref.watch(coffreOuvertControleurProvider);

    if (ouvert == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.espaceTitre)),
        body: EtatVide(
          icone: Icons.inventory_2_outlined,
          titre: l10n.espaceAucunCoffre(PorteeModeInterface.code(context)),
          detail: l10n.espaceAucunCoffreDetail(
            PorteeModeInterface.code(context),
          ),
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
    ref
      ..watch(sauvegardeAutomatiqueProvider)
      // Fiches de plus de 30 jours effacées de la corbeille.
      ..watch(purgeCorbeilleProvider);
    final double largeur = MediaQuery.sizeOf(context).width;
    final bool grand = largeur >= ActionsFiches.largeurOnglets;
    final SectionEspace? sectionRail = RailEspace.principales.contains(_section)
        ? _section
        : null;

    final Widget contenu;
    if (grand) {
      contenu = Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            BarreHaute(
              nomCoffre: coffre.nom,
              surRecherche: () => unawaited(_palette(l10n, coffre)),
              surNouvelleFiche: () =>
                  unawaited(ActionsFiches.creer(context, ref)),
              menuCoffre: <PopupMenuEntry<VoidCallback>>[
                PopupMenuItem<VoidCallback>(
                  value: () => unawaited(_fermerCoffre()),
                  child: Text(
                    l10n.coffreChanger(PorteeModeInterface.code(context)),
                  ),
                ),
                PopupMenuItem<VoidCallback>(
                  value: () => unawaited(_exporter(coffre)),
                  child: Text(l10n.espaceExporter),
                ),
              ],
              menu: _menu(l10n, coffre),
            ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  RailEspace(
                    section: sectionRail,
                    surSection: _choisirSection,
                    surReglages: () =>
                        unawaited(context.push(RouteApp.parametres.chemin)),
                  ),
                  if (largeur >= largeurExplorateur &&
                      _section == SectionEspace.fiches)
                    PanneauExplorateur(
                      surManuscrit: () =>
                          _choisirSection(SectionEspace.manuscrit),
                    ),
                  Expanded(
                    child: FondUnivers(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          if (onglets.chemins.isNotEmpty)
                            _BarreOnglets(
                              etat: onglets,
                              section: PresentationSection.libelle(
                                l10n,
                                _section,
                              ),
                              iconeSection: PresentationSection.icone(_section),
                            ),
                          Expanded(
                            child: IndexedStack(
                              index: onglets.actif == null
                                  ? 0
                                  : 1 + onglets.chemins.indexOf(onglets.actif!),
                              children: <Widget>[
                                _vueSection(coffre),
                                for (final String c in onglets.chemins)
                                  BulleAide(
                                    key: ValueKey<String>('onglet-$c'),
                                    sujet: SujetAide.fiche,
                                    child: FicheScreen(
                                      chemin: c,
                                      enOnglet: true,
                                    ),
                                  ),
                              ],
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
        ),
      );
    } else {
      final ThemeData theme = Theme.of(context);
      final int index = RailEspace.principales.indexOf(_section);
      contenu = Scaffold(
        appBar: AppBar(
          leading: sectionRail == null
              ? BackButton(
                  onPressed: () => _choisirSection(SectionEspace.fiches),
                )
              : null,
          titleSpacing: sectionRail == null ? 0 : Espacements.m,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                coffre.nom,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(PresentationSection.libelle(l10n, _section)),
            ],
          ),
          actions: <Widget>[
            IconButton(
              key: ClesEspace.palette,
              tooltip: l10n.rechercheIndice,
              icon: const Icon(Icons.search),
              onPressed: () => _palette(l10n, coffre),
            ),
            PopupMenuButton<VoidCallback>(
              tooltip: l10n.espaceMenu,
              onSelected: (VoidCallback a) => a(),
              itemBuilder: (BuildContext _) => _menu(l10n, coffre),
            ),
          ],
        ),
        floatingActionButton: _section == SectionEspace.fiches
            ? FloatingActionButton.extended(
                onPressed: () => ActionsFiches.creer(context, ref),
                icon: const Icon(Icons.add),
                label: Text(l10n.ficheNouvelle),
              )
            : null,
        body: FondUnivers(child: _vueSection(coffre)),
        bottomNavigationBar: NavigationBar(
          selectedIndex: index < 0 ? 0 : index,
          onDestinationSelected: (int i) =>
              _choisirSection(RailEspace.principales[i]),
          destinations: <NavigationDestination>[
            for (final SectionEspace s in RailEspace.principales)
              NavigationDestination(
                key: ClesCoque.section(s),
                icon: Icon(PresentationSection.icone(s)),
                label: PresentationSection.libelle(l10n, s),
              ),
          ],
        ),
      );
    }

    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.keyZ, control: true):
            IntentionHistorique.annuler,
        SingleActivator(LogicalKeyboardKey.keyZ, meta: true):
            IntentionHistorique.annuler,
        SingleActivator(LogicalKeyboardKey.keyZ, control: true, shift: true):
            IntentionHistorique.retablir,
        SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true):
            IntentionHistorique.retablir,
        SingleActivator(LogicalKeyboardKey.keyY, control: true):
            IntentionHistorique.retablir,
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          IntentionHistorique: ActionHistorique(
            (IntentionHistorique i) => unawaited(
              i.annulation
                  ? ActionsHistorique.annuler(context)
                  : ActionsHistorique.retablir(context),
            ),
          ),
        },
        child: _raccourcis(l10n, coffre, onglets, contenu),
      ),
    );
  }

  Widget _raccourcis(
    AppLocalizations l10n,
    Coffre coffre,
    EtatOnglets onglets,
    Widget contenu,
  ) {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            unawaited(_palette(l10n, coffre)),
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
            unawaited(_palette(l10n, coffre)),
        const SingleActivator(LogicalKeyboardKey.f1): _aide,
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): () =>
            unawaited(ActionsFiches.creer(context, ref)),
        const SingleActivator(LogicalKeyboardKey.keyN, meta: true): () =>
            unawaited(ActionsFiches.creer(context, ref)),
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
      color: theme.colorScheme.surface,
      shape: Border(
        bottom: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: SizedBox(
        height: 48,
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
    final ThemeData theme = Theme.of(context);
    final String? couverture = coffre.cheminCouverture;
    final bool afficherCouverture =
        couverture != null && File(couverture).existsSync();
    final StyleUnivers style = StyleUnivers.de(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Espacements.s),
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
          Text(coffre.nom, style: style.titreFiche.copyWith(fontSize: 26)),
          if (coffre.config.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Espacements.xs),
              child: Text(
                coffre.config.description,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
