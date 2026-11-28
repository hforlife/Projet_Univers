import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/erreurs/journal_erreurs.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/widgets/decor_univers.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/data/indexeur_fiches.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';
import 'package:projet_univers/features/entites/presentation/dialogues_fiche.dart';
import 'package:projet_univers/features/espace/application/onglets_controleur.dart';
import 'package:projet_univers/features/espace/domain/explorateur.dart';
import 'package:projet_univers/features/import/application/adoption_notes.dart';
import 'package:projet_univers/features/recherche/application/recherche_providers.dart';

/// Section « Fiches » : explorateur par type ou par dossier, tri, filtres,
/// glisser-déposer d'une fiche sur un dossier pour l'y déplacer.
/// Clés des widgets, pour les tests.
abstract final class ClesExplorateur {
  static const Key sansIdentifiant = Key('explorateur.sansIdentifiant');
}

class ExplorateurVue extends ConsumerStatefulWidget {
  const new({this.entete, super.key});

  /// Contenu affiché au-dessus des fiches (présentation du coffre).
  final Widget? entete;

  @override
  ConsumerState<ExplorateurVue> createState() => _ExplorateurVueState();
}

class _ExplorateurVueState extends ConsumerState<ExplorateurVue> {
  bool _parDossier = false;
  TriFiches _tri = TriFiches.titre;
  String _filtre = '';
  final Set<String> _types = <String>{};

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
    final RegistreTypes registre = ref.watch(registreTypesProvider);
    final AsyncValue<BilanSynchronisation?> synchro = ref.watch(
      synchronisationFichesProvider,
    );
    final List<ResumeFiche> toutes =
        ref.watch(fichesIndexeesProvider).value ?? const <ResumeFiche>[];
    final List<ResumeFiche> visibles = Explorateur.trier(
      Explorateur.filtrer(toutes, texte: _filtre, types: _types),
      _tri,
    );
    final Set<String> presents = <String>{
      for (final ResumeFiche f in toutes) f.type,
    };
    final int sansId = synchro.value?.sansIdentifiant ?? 0;

    TypeFiche typeDe(ResumeFiche f) =>
        registre.typePourFiche(code: f.type, cheminRelatif: f.chemin);

    final List<Widget> contenu = <Widget>[
      if (widget.entete case final Widget e) e,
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
        Card(
          child: ListTile(
            leading: const Icon(Icons.note_add_outlined),
            title: Text(l10n.espaceAucuneFiche),
            subtitle: Text(l10n.espaceAucuneFicheDetail),
          ),
        )
      else ...<Widget>[
        _barreOutils(l10n),
        const SizedBox(height: Espacements.s),
        Wrap(
          spacing: Espacements.s,
          runSpacing: Espacements.s,
          children: <Widget>[
            for (final TypeFiche t in registre.types)
              if (presents.contains(t.code))
                FilterChip(
                  avatar: Icon(
                    ApparenceFiche.icone(t),
                    color: ApparenceFiche.couleur(context, t),
                  ),
                  label: Text(ApparenceFiche.libelleType(l10n, t)),
                  selected: _types.contains(t.code),
                  onSelected: (bool oui) => setState(
                    () => oui ? _types.add(t.code) : _types.remove(t.code),
                  ),
                ),
          ],
        ),
        const SizedBox(height: Espacements.s),
        if (visibles.isEmpty)
          Padding(
            padding: const EdgeInsets.all(Espacements.m),
            child: Text(l10n.explorateurAucunResultat),
          )
        else if (_parDossier) ...<Widget>[
          Text(
            l10n.explorateurGlisser,
            style: Theme.of(context).textTheme.bodySmall,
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
        ] else
          _VueTypes(fiches: visibles, registre: registre, typeDe: typeDe),
      ],
      // Place pour le bouton flottant.
      const SizedBox(height: Espacements.xxl * 2),
    ];

    return ListView(
      padding: const EdgeInsets.all(Espacements.m),
      children: <Widget>[
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Largeurs.contenuMax),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: contenu,
            ),
          ),
        ),
      ],
    );
  }

  Widget _barreOutils(AppLocalizations l10n) => Wrap(
    spacing: Espacements.s,
    runSpacing: Espacements.s,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: <Widget>[
      SegmentedButton<bool>(
        segments: <ButtonSegment<bool>>[
          ButtonSegment<bool>(
            value: false,
            icon: const Icon(Icons.category_outlined),
            label: Text(l10n.explorateurParType),
          ),
          ButtonSegment<bool>(
            value: true,
            icon: const Icon(Icons.folder_outlined),
            label: Text(l10n.explorateurParDossier),
          ),
        ],
        selected: <bool>{_parDossier},
        onSelectionChanged: (Set<bool> s) =>
            setState(() => _parDossier = s.single),
      ),
      SizedBox(
        width: 240,
        child: TextField(
          key: const Key('explorateur.filtre'),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.filter_list),
            hintText: l10n.explorateurFiltrer,
          ),
          onChanged: (String v) => setState(() => _filtre = v),
        ),
      ),
      PopupMenuButton<TriFiches>(
        tooltip: l10n.explorateurTri,
        icon: const Icon(Icons.sort),
        initialValue: _tri,
        onSelected: (TriFiches t) => setState(() => _tri = t),
        itemBuilder: (BuildContext context) => <PopupMenuEntry<TriFiches>>[
          PopupMenuItem<TriFiches>(
            value: TriFiches.titre,
            child: Text(l10n.explorateurTriTitre),
          ),
          PopupMenuItem<TriFiches>(
            value: TriFiches.recent,
            child: Text(l10n.explorateurTriRecent),
          ),
          PopupMenuItem<TriFiches>(
            value: TriFiches.type,
            child: Text(l10n.explorateurTriType),
          ),
        ],
      ),
    ],
  );
}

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
                '${d.chemin.isEmpty ? l10n.explorateurRacine : d.nom} '
                '(${d.total})',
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
