import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/core/erreurs/journal_erreurs.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/widgets/decor_univers.dart';
import 'package:projet_univers/core/widgets/etat_vide.dart';
import 'package:projet_univers/features/calendriers/application/calendriers_providers.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/edition_groupee.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';
import 'package:projet_univers/features/entites/presentation/dialogues_fiche.dart';
import 'package:projet_univers/features/espace/application/onglets_controleur.dart';
import 'package:projet_univers/features/espace/domain/explorateur.dart';
import 'package:projet_univers/features/espace/domain/vue_ensemble.dart';
import 'package:projet_univers/features/espace/presentation/coque_espace.dart';
import 'package:projet_univers/features/espace/presentation/vue_fiches.dart';
import 'package:projet_univers/features/historique/domain/commande.dart';
import 'package:projet_univers/features/historique/presentation/actions_historique.dart';
import 'package:projet_univers/features/import/application/adoption_notes.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';
import 'package:projet_univers/features/recherche/application/recherche_providers.dart';

/// Section « Fiches » : explorateur par type ou par dossier, tri, filtres,
/// glisser-déposer d'une fiche sur un dossier pour l'y déplacer.
/// Clés des widgets, pour les tests.
abstract final class ClesExplorateur {
  static const Key sansIdentifiant = Key('explorateur.sansIdentifiant');
  static const Key vide = Key('explorateur.vide');
  static const Key barreSelection = Key('explorateur.selection');
  static const Key statutGroupe = Key('explorateur.selection.statut');
  static const Key affiliationGroupe = Key('explorateur.selection.affiliation');
  static const Key tagGroupe = Key('explorateur.selection.tag');
}

class ExplorateurVue extends ConsumerStatefulWidget {
  const new({this.entete, super.key});

  /// Contenu affiché au-dessus des fiches (présentation du coffre).
  final Widget? entete;

  @override
  ConsumerState<ExplorateurVue> createState() => _ExplorateurVueState();
}

class _ExplorateurVueState extends ConsumerState<ExplorateurVue> {
  VueFiches _vue = VueFiches.cartes;

  /// Lignes montrées par les vues non paresseuses (tableau, par type) :
  /// un grand coffre se déroule par paquets.
  static const int paquet = 200;
  int _limite = paquet;

  /// `null` : tri par complétude (les moins complètes d'abord).
  TriFiches? _tri = TriFiches.titre;

  /// Filtre venu du panneau « Santé de l'univers ».
  FiltreSante? _sante;
  String _filtre = '';
  final Set<String> _types = <String>{};

  /// Fiches cochées dans le tableau (chemins).
  Set<String> _selection = <String>{};

  /// Applique [transformation] aux fiches cochées, en une seule action
  /// annulable.
  Future<void> _modifierSelection(
    Entite Function(Entite fiche) transformation,
  ) async {
    final EntiteService? service = ref.read(entiteServiceProvider);
    if (service == null || _selection.isEmpty) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Result<List<ChangementFiche>> r = await EditionGroupee(service)
        .modifier(_selection, transformation);
    if (!mounted) return;
    switch (r) {
      case Succes<List<ChangementFiche>>(:final List<ChangementFiche> valeur):
        if (valeur.isNotEmpty) {
          ActionsHistorique.enregistrer(ref, CommandeEditionGroupee(valeur));
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.tableauModifiees(valeur.length)),
            action: valeur.isEmpty
                ? null
                : SnackBarAction(
                    label: l10n.historiqueAnnuler,
                    onPressed: ActionsHistorique.annulerPlusTard(context),
                  ),
          ),
        );
      case Echec<List<ChangementFiche>>(:final Failure failure):
        afficherEchec(context, failure);
    }
  }

  /// Le type de [e] a-t-il le champ [cle] ?
  bool _aLeChamp(Entite e, String cle) =>
      ref
          .read(registreTypesProvider)
          .typePourFiche(code: e.codeType, cheminRelatif: e.chemin)
          .champ(cle) !=
      null;

  Future<void> _changerStatut(
    List<FicheDetaillee> cochees,
    TypeFiche Function(FicheDetaillee) typeDe,
  ) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final List<String> options = <String>{
      for (final FicheDetaillee f in cochees)
        ...?typeDe(f).champ(CarteFicheResume.cleStatut)?.options,
    }.toList();
    if (options.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.tableauAucunStatut)));
      return;
    }
    // `''` : vider le statut ; `null` : annulé.
    final String? choix = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => SimpleDialog(
        title: Text(l10n.tableauStatutTitre),
        children: <Widget>[
          for (final String o in options)
            SimpleDialogOption(
              key: ValueKey<String>('tableau.statut.$o'),
              onPressed: () => Navigator.of(context).pop(o),
              child: Text(ApparenceFiche.libelleOption(l10n, o)),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(''),
            child: Text(l10n.tableauStatutAucun),
          ),
        ],
      ),
    );
    if (choix == null || !mounted) return;
    await _modifierSelection(
      (Entite e) => _aLeChamp(e, CarteFicheResume.cleStatut)
          ? EditionGroupee.champ(
              CarteFicheResume.cleStatut,
              choix.isEmpty ? null : choix,
            )(e)
          : e,
    );
  }

  Future<void> _ajouterAffiliation() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? nom = await DialoguesFiche.demanderTexte(
      context,
      titre: l10n.tableauAffiliationTitre,
      libelle: l10n.tableauAffiliationChamp,
      messageVide: l10n.tableauValeurVide,
    );
    if (nom == null || !mounted) return;
    const String cle = 'affiliation';
    await _modifierSelection(
      (Entite e) => _aLeChamp(e, cle)
          ? EditionGroupee.ajouterALaListe(cle, Wikilien.envelopper(nom))(e)
          : e,
    );
  }

  Future<void> _tag({required bool retirer}) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? tag = await DialoguesFiche.demanderTexte(
      context,
      titre: retirer ? l10n.tableauRetirerTag : l10n.tableauAjouterTag,
      libelle: l10n.tableauTagChamp,
      messageVide: l10n.tableauValeurVide,
    );
    if (tag == null || !mounted) return;
    await _modifierSelection(EditionGroupee.tag(tag, retirer: retirer));
  }

  Widget _barreSelection(
    AppLocalizations l10n,
    List<FicheDetaillee> visibles,
    TypeFiche Function(FicheDetaillee) typeDe,
  ) {
    final List<FicheDetaillee> cochees = <FicheDetaillee>[
      for (final FicheDetaillee f in visibles)
        if (_selection.contains(f.chemin)) f,
    ];
    return Card(
      key: ClesExplorateur.barreSelection,
      color: Theme.of(context).colorScheme.secondaryContainer,
      margin: const EdgeInsets.only(bottom: Espacements.s),
      child: Padding(
        padding: const EdgeInsets.all(Espacements.s),
        child: Wrap(
          spacing: Espacements.s,
          runSpacing: Espacements.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Espacements.s),
              child: Text(
                l10n.tableauSelection(cochees.length),
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            FilledButton.tonalIcon(
              key: ClesExplorateur.statutGroupe,
              onPressed: () => _changerStatut(cochees, typeDe),
              icon: const Icon(Icons.flag_outlined),
              label: Text(l10n.tableauChangerStatut),
            ),
            FilledButton.tonalIcon(
              key: ClesExplorateur.affiliationGroupe,
              onPressed: _ajouterAffiliation,
              icon: const Icon(Icons.groups_outlined),
              label: Text(l10n.tableauAjouterAffiliation),
            ),
            FilledButton.tonalIcon(
              key: ClesExplorateur.tagGroupe,
              onPressed: () => _tag(retirer: false),
              icon: const Icon(Icons.sell_outlined),
              label: Text(l10n.tableauAjouterTag),
            ),
            TextButton(
              onPressed: () => _tag(retirer: true),
              child: Text(l10n.tableauRetirerTag),
            ),
            TextButton(
              onPressed: () => setState(() => _selection = <String>{}),
              child: Text(l10n.tableauDeselectionner),
            ),
          ],
        ),
      ),
    );
  }

  /// Appui long sur mobile, glisser direct à la souris.
  bool get _appuiLong =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  Future<void> _deplacer(ResumeFiche fiche, String dossier) async {
    if (fiche.dossier == dossier) return;
    final EntiteService? service = ref.read(entiteServiceProvider);
    if (service == null) return;
    final Result<Entite> lue = await service.lire(fiche.chemin);
    final Result<Entite> r = await lue.flatMapAsync(
      (Entite e) => service.deplacer(e, dossier),
    );
    if (!mounted) return;
    switch (r) {
      case Succes<Entite>(:final Entite valeur):
        ActionsHistorique.enregistrer(
          ref,
          CommandeDeplacement(
            avant: fiche.chemin,
            apres: valeur.chemin!,
            titre: valeur.titre,
          ),
        );
        ref
            .read(ongletsProvider.notifier)
            .remplacer(fiche.chemin, valeur.chemin!);
      case Echec<Entite>(:final Failure failure):
        afficherEchec(context, failure);
    }
  }

  /// Ajoute `id:` et `type:` aux notes qui n'en ont pas (coffre
  /// Obsidian ouvert tel quel), puis resynchronise l'index.
  Future<void> _adopter() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final EntiteService? service = ref.read(entiteServiceProvider);
    if (service == null) return;
    final bool ok = await DialoguesFiche.confirmer(
      context,
      titre: l10n.adoptionTitre,
      message: l10n.adoptionMessage,
      action: l10n.adoptionAction,
    );
    if (!ok || !mounted) return;
    final ScaffoldMessengerState messager = ScaffoldMessenger.of(context);
    try {
      final BilanAdoption bilan = await AdoptionNotes(
        ref.read(registreTypesProvider),
      ).adopter(service.depot);
      ref.invalidate(synchronisationFichesProvider);
      messager.showSnackBar(
        SnackBar(content: Text(l10n.adoptionTerminee(bilan.modifiees))),
      );
    } on Object catch (erreur, pile) {
      final Failure echec = EchecFichier(
        message: 'Intégration des notes impossible.',
        chemin: service.depot.racine,
        cause: erreur,
        pileAppels: pile,
      );
      JournalErreurs.consigner(echec);
      if (mounted) afficherEchec(context, echec);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final RegistreTypes registre = ref.watch(registreTypesProvider);
    final CatalogueCalendriers calendriers = ref.watch(
      catalogueCalendriersProvider,
    );
    final AsyncValue<BilanSynchronisation?> synchro = ref.watch(
      synchronisationFichesProvider,
    );
    final List<ResumeFiche> toutes =
        ref.watch(fichesIndexeesProvider).value ?? const <ResumeFiche>[];
    final List<FicheDetaillee> details =
        ref.watch(fichesDetailleesProvider).value ?? const <FicheDetaillee>[];
    final Map<String, FicheDetaillee> parId = <String, FicheDetaillee>{
      for (final FicheDetaillee d in details) d.id: d,
    };
    final int sansId = synchro.value?.sansIdentifiant ?? 0;

    TypeFiche typeDe(ResumeFiche f) =>
        registre.typePourFiche(code: f.type, cheminRelatif: f.chemin);
    TypeFiche typeDetail(FicheDetaillee f) => typeDe(f.resume);

    final SanteUnivers sante = VueEnsemble.sante(
      details,
      typeDetail,
      liensCasses: ref.watch(liensCassesProvider).value ?? 0,
    );
    final Set<String>? idsSante = switch (_sante) {
      FiltreSante.orphelines => <String>{
        for (final FicheDetaillee f in sante.orphelines) f.id,
      },
      FiltreSante.liensCasses =>
        ref.watch(fichesAvecLiensCassesProvider).value ?? const <String>{},
      FiltreSante.sansObjectif => <String>{
        for (final FicheDetaillee f in sante.sansObjectif) f.id,
      },
      FiltreSante.aCompleter => <String>{
        for (final FicheDetaillee f in sante.aCompleter) f.id,
      },
      null => null,
    };

    List<ResumeFiche> visibles = Explorateur.trier(
      Explorateur.filtrer(toutes, texte: _filtre, types: _types),
      _tri ?? TriFiches.titre,
    );
    if (idsSante != null) {
      visibles = <ResumeFiche>[
        for (final ResumeFiche f in visibles)
          if (idsSante.contains(f.id)) f,
      ];
    }
    List<FicheDetaillee> detailsVisibles = <FicheDetaillee>[
      for (final ResumeFiche f in visibles)
        parId[f.id] ?? FicheDetaillee(resume: f),
    ];
    // Une fiche cachée par un filtre n'est plus cochée : la modification
    // groupée ne touche que ce qui est visible.
    if (_selection.isNotEmpty) {
      final Set<String> chemins = <String>{
        for (final ResumeFiche f in visibles) f.chemin,
      };
      _selection.removeWhere((String c) => !chemins.contains(c));
    }
    if (_tri == _triCompletude) {
      detailsVisibles = detailsVisibles
        ..sort(
          (FicheDetaillee a, FicheDetaillee b) => VueEnsemble.completude(
            a,
            typeDetail(a),
          ).compareTo(VueEnsemble.completude(b, typeDetail(b))),
        );
    }

    // Répartition par type, dans l'ordre du registre.
    final Map<String, int> nombres = <String, int>{};
    for (final ResumeFiche f in toutes) {
      nombres[typeDe(f).code] = (nombres[typeDe(f).code] ?? 0) + 1;
    }
    final List<(TypeFiche, int)> repartition = <(TypeFiche, int)>[
      for (final TypeFiche t in registre.types)
        if (nombres[t.code] case final int n) (t, n),
    ];
    final int mots = ref.watch(statsManuscritProvider).value?.mots ?? 0;

    Widget stat(String libelle, String valeur, {bool accent = false}) =>
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: Espacements.m - 2,
            vertical: Espacements.s,
          ),
          decoration: BoxDecoration(
            color: accent
                ? theme.colorScheme.primaryContainer
                : theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(Rayons.moyen),
            border: Border.all(
              color: accent
                  ? theme.colorScheme.primary.withValues(alpha: 0.5)
                  : theme.colorScheme.outlineVariant,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                libelle,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: accent
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                valeur,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        );

    final Widget stats = Wrap(
      spacing: Espacements.s,
      runSpacing: Espacements.s,
      children: <Widget>[
        stat(l10n.statFiches, '${toutes.length}'),
        stat(
          l10n.sectionManuscrit,
          l10n.manuscritMots(NumberFormat.decimalPattern('fr').format(mots)),
        ),
        if (sante.aCompleter.isNotEmpty)
          InkWell(
            onTap: () => setState(() => _sante = FiltreSante.aCompleter),
            borderRadius: BorderRadius.circular(Rayons.moyen),
            child: stat(
              l10n.statACompleter,
              '${sante.aCompleter.length}',
              accent: true,
            ),
          ),
      ],
    );

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        final bool large = c.maxWidth >= 1050;
        final List<Widget> contenu = <Widget>[
          if (large)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: widget.entete ?? const SizedBox.shrink()),
                const SizedBox(width: Espacements.m),
                stats,
              ],
            )
          else ...<Widget>[
            ?widget.entete,
            stats,
            const SizedBox(height: Espacements.m),
          ],
          if (synchro.isLoading) const LinearProgressIndicator(),
          if (sansId > 0)
            Card(
              key: ClesExplorateur.sansIdentifiant,
              child: ListTile(
                leading: const Icon(Icons.playlist_add_check_outlined),
                title: Text(l10n.espaceFichesSansId('$sansId')),
                subtitle: Text(l10n.adoptionDetail),
                trailing: FilledButton.tonal(
                  onPressed: _adopter,
                  child: Text(l10n.adoptionAction),
                ),
              ),
            ),
          if (toutes.isEmpty && !synchro.isLoading)
            EtatVide(
              key: ClesExplorateur.vide,
              icone: Icons.note_add_outlined,
              titre: l10n.espaceAucuneFiche,
              detail: l10n.espaceAucuneFicheDetail,
              action: FilledButton.icon(
                onPressed: () => ActionsFiches.creer(context, ref),
                icon: const Icon(Icons.add),
                label: Text(l10n.ficheNouvelle),
              ),
            )
          else ...<Widget>[
            const SizedBox(height: Espacements.m),
            BarreRepartition(
              types: repartition,
              selection: _types,
              surType: (String t) => setState(() {
                final bool seul = _types.length == 1 && _types.contains(t);
                _types
                  ..clear()
                  ..addAll(seul ? const <String>[] : <String>[t]);
              }),
            ),
            const SizedBox(height: Espacements.m),
            _barreOutils(l10n),
            if (_sante case final FiltreSante f)
              Padding(
                padding: const EdgeInsets.only(top: Espacements.s),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: InputChip(
                    label: Text(
                      l10n.filtreSanteActif(switch (f) {
                        FiltreSante.orphelines => l10n.santeOrphelines(
                          sante.orphelines.length,
                        ),
                        FiltreSante.liensCasses => l10n.santeLiensCasses(
                          sante.liensCasses,
                        ),
                        FiltreSante.sansObjectif => l10n.santeSansObjectif(
                          sante.sansObjectif.length,
                        ),
                        FiltreSante.aCompleter => l10n.santeACompleter(
                          sante.aCompleter.length,
                        ),
                      }),
                    ),
                    deleteButtonTooltipMessage: l10n.filtreRetirer,
                    onDeleted: () => setState(() => _sante = null),
                  ),
                ),
              ),
            const SizedBox(height: Espacements.m),
            if (visibles.isEmpty)
              Padding(
                padding: const EdgeInsets.all(Espacements.m),
                child: Text(l10n.explorateurAucunResultat),
              )
            else
              switch (_vue) {
                // Grille paresseuse : ajoutée après, en sliver.
                VueFiches.cartes => const SizedBox.shrink(),
                VueFiches.tableau => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (_selection.isNotEmpty)
                      _barreSelection(l10n, detailsVisibles, typeDetail),
                    TableauFiches(
                      fiches: detailsVisibles,
                      typeDe: typeDetail,
                      limite: _limite,
                      // Un seul type affiché : ses champs en colonnes.
                      champs: _types.length == 1
                          ? <DefinitionChamp>[
                              for (final DefinitionChamp c
                                  in registre.type(_types.single)?.champs ??
                                      const <DefinitionChamp>[])
                                if (c.type != TypeChamp.texteLong &&
                                    c.cle != CarteFicheResume.cleStatut)
                                  c,
                            ].take(4).toList()
                          : const <DefinitionChamp>[],
                      texteChamp: (DefinitionChamp c, Object? v) =>
                          texteChamp(l10n, calendriers, c, v),
                      selection: _selection,
                      surSelection: (Set<String> s) =>
                          setState(() => _selection = s),
                    ),
                  ],
                ),
                VueFiches.parType => _VueTypes(
                  fiches: visibles.take(_limite).toList(),
                  registre: registre,
                  typeDe: typeDe,
                ),
                VueFiches.parDossier => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      l10n.explorateurGlisser,
                      style: theme.textTheme.bodySmall,
                    ),
                    _VueDossiers(
                      racine: Explorateur.arbre(
                        ref.watch(dossiersCoffreProvider),
                        visibles,
                      ),
                      typeDe: typeDe,
                      appuiLong: _appuiLong,
                      surDeposer: _deplacer,
                    ),
                  ],
                ),
              },
            if (visibles.length > _limite &&
                (_vue == VueFiches.tableau || _vue == VueFiches.parType))
              Padding(
                padding: const EdgeInsets.only(top: Espacements.m),
                child: Center(
                  child: OutlinedButton(
                    key: ClesVueFiches.voirPlus,
                    onPressed: () => setState(() => _limite += paquet),
                    child: Text(l10n.fichesVoirPlus(visibles.length - _limite)),
                  ),
                ),
              ),
          ],
          // Place pour le bouton flottant (mobile).
          const SizedBox(height: Espacements.xxl * 2),
        ];
        // Place pour le bouton flottant (mobile), toujours en bas.
        final Widget fin = contenu.removeLast();
        final bool grille =
            _vue == VueFiches.cartes &&
            visibles.isNotEmpty &&
            toutes.isNotEmpty;
        Widget boite(List<Widget> enfants) => SliverToBoxAdapter(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: Largeurs.pageMax),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: enfants,
              ),
            ),
          ),
        );
        final Widget liste = CustomScrollView(
          slivers: <Widget>[
            SliverPadding(
              padding: EdgeInsets.all(large ? Espacements.l : Espacements.m),
              sliver: SliverMainAxisGroup(
                slivers: <Widget>[
                  boite(contenu),
                  if (grille)
                    GrilleFiches.sliver(
                      fiches: detailsVisibles,
                      typeDe: typeDetail,
                      calendriers: calendriers,
                    ),
                  boite(<Widget>[fin]),
                ],
              ),
            ),
          ],
        );
        final PanneauSante panneau = PanneauSante(
          fiches: details,
          sante: sante,
          filtre: _sante,
          surFiltre: (FiltreSante? f) => setState(() => _sante = f),
        );
        if (!large) return liste;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(child: liste),
            SizedBox(width: 300, child: panneau),
          ],
        );
      },
    );
  }

  /// Tri spécial (pas dans [TriFiches]) : les fiches les moins complètes.
  static const TriFiches? _triCompletude = null;

  Widget _barreOutils(AppLocalizations l10n) => Wrap(
    spacing: Espacements.s,
    runSpacing: Espacements.s,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: <Widget>[
      SegmentedButton<VueFiches>(
        showSelectedIcon: false,
        segments: <ButtonSegment<VueFiches>>[
          ButtonSegment<VueFiches>(
            value: VueFiches.cartes,
            icon: const Icon(Icons.grid_view, size: 18),
            label: Text(l10n.vueCartes),
          ),
          ButtonSegment<VueFiches>(
            value: VueFiches.tableau,
            icon: const Icon(Icons.table_rows_outlined, size: 18),
            label: Text(l10n.vueTableau),
          ),
          ButtonSegment<VueFiches>(
            value: VueFiches.parType,
            icon: const Icon(Icons.category_outlined, size: 18),
            label: Text(l10n.explorateurParType),
          ),
          ButtonSegment<VueFiches>(
            value: VueFiches.parDossier,
            icon: const Icon(Icons.folder_outlined, size: 18),
            label: Text(l10n.explorateurParDossier),
          ),
        ],
        selected: <VueFiches>{_vue},
        onSelectionChanged: (Set<VueFiches> s) => setState(() {
          _vue = s.single;
          _limite = paquet;
        }),
      ),
      SizedBox(
        width: 220,
        child: TextField(
          key: const Key('explorateur.filtre'),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.filter_list, size: 18),
            hintText: l10n.explorateurFiltrer,
          ),
          onChanged: (String v) => setState(() => _filtre = v),
        ),
      ),
      PopupMenuButton<TriFiches?>(
        tooltip: l10n.explorateurTri,
        icon: const Icon(Icons.sort),
        initialValue: _tri,
        onSelected: (TriFiches? t) => setState(() => _tri = t),
        itemBuilder: (BuildContext context) => <PopupMenuEntry<TriFiches?>>[
          PopupMenuItem<TriFiches?>(
            value: TriFiches.titre,
            child: Text(l10n.explorateurTriTitre),
          ),
          PopupMenuItem<TriFiches?>(
            value: TriFiches.recent,
            child: Text(l10n.explorateurTriRecent),
          ),
          PopupMenuItem<TriFiches?>(
            value: TriFiches.type,
            child: Text(l10n.explorateurTriType),
          ),
          PopupMenuItem<TriFiches?>(child: Text(l10n.explorateurTriCompletude)),
        ],
      ),
    ],
  );
}

/// Affichages de la liste des fiches.
enum VueFiches { cartes, tableau, parType, parDossier }

class _TuileFiche extends StatelessWidget {
  const new({required this.fiche, required this.type, super.key});

  final ResumeFiche fiche;
  final TypeFiche type;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color couleur = ApparenceFiche.couleur(context, type);
    return Padding(
      padding: const EdgeInsets.only(bottom: Espacements.xs + 2),
      child: CarteBordee(
        couleur: couleur,
        padding: const EdgeInsets.symmetric(
          horizontal: Espacements.m,
          vertical: Espacements.s + 2,
        ),
        surTap: () => ActionsFiches.ouvrir(context, fiche.chemin),
        child: Row(
          children: <Widget>[
            Medaillon(
              couleur: couleur,
              icone: ApparenceFiche.icone(type),
              taille: 38,
            ),
            const SizedBox(width: Espacements.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    fiche.titre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(fontSize: 19),
                  ),
                  Text(
                    fiche.tags.isEmpty
                        ? fiche.chemin
                        : fiche.tags.map((String t) => '#$t').join('  '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Vue par type : une section par type, dans l'ordre du registre.
class _VueTypes extends StatelessWidget {
  const new({
    required this.fiches,
    required this.registre,
    required this.typeDe,
  });

  final List<ResumeFiche> fiches;
  final RegistreTypes registre;
  final TypeFiche Function(ResumeFiche) typeDe;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Map<String, List<ResumeFiche>> parType =
        <String, List<ResumeFiche>>{};
    for (final ResumeFiche f in fiches) {
      (parType[typeDe(f).code] ??= <ResumeFiche>[]).add(f);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final TypeFiche t in registre.types)
          if (parType[t.code] case final List<ResumeFiche> liste)
            Card(
              margin: const EdgeInsets.only(bottom: Espacements.s),
              child: ExpansionTile(
                key: PageStorageKey<String>('type-${t.code}'),
                initiallyExpanded: true,
                leading: Icon(
                  ApparenceFiche.icone(t),
                  color: ApparenceFiche.couleur(context, t),
                ),
                title: Text(
                  '${ApparenceFiche.libelleType(l10n, t)} (${liste.length})',
                ),
                children: <Widget>[
                  for (final ResumeFiche f in liste)
                    _TuileFiche(key: ValueKey<String>(f.id), fiche: f, type: t),
                ],
              ),
            ),
      ],
    );
  }
}

/// Vue par dossier : arbre des dossiers, chacun cible d'un dépôt.
class _VueDossiers extends StatelessWidget {
  const new({
    required this.racine,
    required this.typeDe,
    required this.appuiLong,
    required this.surDeposer,
  });

  final NoeudDossier racine;
  final TypeFiche Function(ResumeFiche) typeDe;
  final bool appuiLong;
  final Future<void> Function(ResumeFiche fiche, String dossier) surDeposer;

  Widget _fiche(BuildContext context, ResumeFiche f) {
    final Widget tuile = _TuileFiche(fiche: f, type: typeDe(f));
    final Widget retour = Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(Rayons.petit),
      child: SizedBox(
        width: 280,
        child: ListTile(
          leading: Icon(ApparenceFiche.icone(typeDe(f))),
          title: Text(f.titre),
        ),
      ),
    );
    return appuiLong
        ? LongPressDraggable<ResumeFiche>(
            key: ValueKey<String>('glisser-${f.id}'),
            data: f,
            feedback: retour,
            childWhenDragging: Opacity(opacity: 0.4, child: tuile),
            child: tuile,
          )
        : Draggable<ResumeFiche>(
            key: ValueKey<String>('glisser-${f.id}'),
            data: f,
            feedback: retour,
            childWhenDragging: Opacity(opacity: 0.4, child: tuile),
            child: tuile,
          );
  }

  Widget _dossier(BuildContext context, NoeudDossier d, int profondeur) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String nomRacine = l10n.explorateurRacine(
      PorteeModeInterface.code(context),
    );
    final ThemeData theme = Theme.of(context);
    return DragTarget<ResumeFiche>(
      key: ValueKey<String>('dossier-${d.chemin}'),
      onWillAcceptWithDetails: (DragTargetDetails<ResumeFiche> e) =>
          e.data.dossier != d.chemin,
      onAcceptWithDetails: (DragTargetDetails<ResumeFiche> e) =>
          surDeposer(e.data, d.chemin),
      builder:
          (
            BuildContext context,
            List<ResumeFiche?> candidats,
            List<Object?> refuses,
          ) => Material(
            // Material (et non DecoratedBox) : les tuiles gardent leurs
            // effets d'encre sur le fond de surbrillance.
            color: candidats.isNotEmpty
                ? theme.colorScheme.primaryContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(Rayons.petit),
            child: ExpansionTile(
              key: PageStorageKey<String>('dossier-${d.chemin}'),
              initiallyExpanded: profondeur == 0,
              tilePadding: EdgeInsetsDirectional.only(
                start: Espacements.m + profondeur * Espacements.m,
                end: Espacements.m,
              ),
              leading: Icon(
                candidats.isNotEmpty
                    ? Icons.folder_open
                    : Icons.folder_outlined,
              ),
              title: Text(
                '${d.chemin.isEmpty ? nomRacine : d.nom} (${d.total})',
              ),
              children: <Widget>[
                for (final NoeudDossier s in d.sousDossiers)
                  _dossier(context, s, profondeur + 1),
                for (final ResumeFiche f in d.fiches) _fiche(context, f),
              ],
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) => _dossier(context, racine, 0);
}
