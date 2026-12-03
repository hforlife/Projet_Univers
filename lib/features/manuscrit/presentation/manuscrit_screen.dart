import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/core/widgets/etat_vide.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/application/manuscrit_service.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/dialogues_fiche.dart';
import 'package:projet_univers/features/manuscrit/data/manuscrit_repository.dart';
import 'package:projet_univers/features/manuscrit/domain/journal_ecriture.dart';
import 'package:projet_univers/features/manuscrit/domain/statut_chapitre.dart';
import 'package:projet_univers/features/manuscrit/presentation/bandeau_ecriture.dart';
import 'package:projet_univers/features/manuscrit/presentation/dialogues_manuscrit.dart';
import 'package:projet_univers/features/manuscrit/presentation/lecture_screen.dart';
import 'package:projet_univers/features/manuscrit/presentation/libelles_manuscrit.dart';
import 'package:projet_univers/features/manuscrit/presentation/versions_screen.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';

enum _Vue { liste, tableau }

enum _Action { ouvrir, objectif, versions, lire }

/// Manuscrit : statistiques d'écriture, chapitres ordonnés (liste ou
/// tableau de liège, glisser-déposer), statuts, objectifs et export.
class ManuscritScreen extends ConsumerStatefulWidget {
  const new({this.avecBarre = true, super.key});

  /// Barre de titre propre ; masquée quand l'écran est une section de
  /// l'espace de travail.
  final bool avecBarre;

  @override
  ConsumerState<ManuscritScreen> createState() => _ManuscritScreenState();
}

class _ManuscritScreenState extends ConsumerState<ManuscritScreen> {
  List<Chapitre>? _chapitres;
  Failure? _erreur;
  EtatManuscrit? _etat;
  _Vue _vue = _Vue.liste;

  ManuscritService? get _service => ref.read(manuscritServiceProvider);

  @override
  void initState() {
    super.initState();
    unawaited(_charger());
  }

  Future<void> _charger() async {
    final ManuscritService? service = _service;
    if (service == null) return;
    final Result<List<Chapitre>> r = await service.lister();
    EtatManuscrit? etat;
    if (r case Succes<List<Chapitre>>(:final List<Chapitre> valeur)) {
      // Le journal prend acte du texte écrit ailleurs (Obsidian).
      etat =
          (await service.synchroniserJournal(valeur)).valeurOuNull ??
          (await service.donnees.lire()).valeurOuNull;
    }
    if (!mounted) return;
    setState(() {
      _chapitres = r.valeurOuNull;
      _erreur = r.failureOuNull;
      _etat = etat ?? _etat;
    });
  }

  Future<void> _deplacer(int ancien, int nouveau) async {
    final List<Chapitre>? actuels = _chapitres;
    final ManuscritService? service = _service;
    if (actuels == null || service == null || ancien == nouveau) return;
    final List<Chapitre> ordre = <Chapitre>[...actuels];
    // Indice d'arrivée APRÈS retrait de l'élément déplacé.
    ordre.insert(nouveau, ordre.removeAt(ancien));
    setState(() => _chapitres = ordre);
    final Result<List<Chapitre>> r = await service.reordonner(ordre);
    if (!mounted) return;
    switch (r) {
      case Succes<List<Chapitre>>(:final List<Chapitre> valeur):
        setState(() => _chapitres = valeur);
      case Echec<List<Chapitre>>(:final Failure failure):
        afficherEchec(context, failure);
        await _charger();
    }
  }

  void _remplacer(Chapitre c) {
    final List<Chapitre>? actuels = _chapitres;
    if (actuels == null) return;
    setState(() {
      _chapitres = <Chapitre>[
        for (final Chapitre x in actuels)
          if (x.chemin == c.chemin) c else x,
      ];
    });
  }

  Future<void> _modifier(
    Chapitre c, {
    StatutChapitre? statut,
    int? Function()? objectif,
  }) async {
    final ManuscritService? service = _service;
    if (service == null) return;
    final Result<Chapitre> r = await service.modifier(
      c,
      statut: statut,
      objectif: objectif,
    );
    if (!mounted) return;
    switch (r) {
      case Succes<Chapitre>(:final Chapitre valeur):
        _remplacer(valeur);
      case Echec<Chapitre>(:final Failure failure):
        afficherEchec(context, failure);
    }
  }

  Future<void> _objectif(Chapitre c) async {
    final ({int? valeur})? choix = await DialoguesManuscrit.objectifChapitre(
      context,
      actuel: c.objectif,
    );
    if (choix == null || !mounted) return;
    await _modifier(c, objectif: () => choix.valeur);
  }

  Future<void> _reglages() async {
    final ManuscritService? service = _service;
    if (service == null) return;
    final ReglagesManuscrit actuels =
        _etat?.reglages ?? const ReglagesManuscrit();
    final ReglagesManuscrit? r = await DialoguesManuscrit.reglages(
      context,
      actuels,
      titreParDefaut: _nomCoffre,
    );
    if (r == null || r == actuels || !mounted) return;
    final Result<EtatManuscrit> e = await service.donnees.enregistrerReglages(
      r,
    );
    if (!mounted) return;
    switch (e) {
      case Succes<EtatManuscrit>(:final EtatManuscrit valeur):
        setState(() => _etat = valeur);
      case Echec<EtatManuscrit>(:final Failure failure):
        afficherEchec(context, failure);
    }
  }

  String get _nomCoffre =>
      ref.read(coffreOuvertControleurProvider)?.coffre.nom ?? '';

  Future<void> _ouvrir(Chapitre c) async {
    await ActionsFiches.ouvrir(context, c.chemin);
    await _charger();
  }

  Future<void> _action(Chapitre c, _Action a) async {
    switch (a) {
      case _Action.ouvrir:
        await _ouvrir(c);
      case _Action.objectif:
        await _objectif(c);
      case _Action.versions:
        final bool restauree = await VersionsScreen.ouvrir(context, c.chemin);
        if (restauree) await _charger();
      case _Action.lire:
        await ActionsLecture.lire(context, c.chemin);
        await _charger();
    }
  }

  Future<void> _creer() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ManuscritService? service = _service;
    if (service == null) return;
    final String? titre = await DialoguesFiche.demanderTexte(
      context,
      titre: l10n.manuscritNouveau,
      libelle: l10n.ficheTitre,
      messageVide: l10n.ficheTitreVide,
    );
    if (titre == null || !mounted) return;
    final Result<Entite> r = await service.creer(
      titre,
      _chapitres ?? const <Chapitre>[],
    );
    if (!mounted) return;
    switch (r) {
      case Succes<Entite>(:final Entite valeur):
        await ActionsFiches.ouvrir(context, valeur.chemin!);
        await _charger();
      case Echec<Entite>(:final Failure failure):
        afficherEchec(context, failure);
    }
  }

  Widget _menu(Chapitre c) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return PopupMenuButton<_Action>(
      key: ClesManuscrit.menu(c.chemin),
      onSelected: (_Action a) => unawaited(_action(c, a)),
      itemBuilder: (BuildContext _) => <PopupMenuEntry<_Action>>[
        PopupMenuItem<_Action>(
          value: _Action.ouvrir,
          child: Text(l10n.manuscritOuvrir),
        ),
        PopupMenuItem<_Action>(
          value: _Action.lire,
          child: Text(l10n.manuscritLire),
        ),
        PopupMenuItem<_Action>(
          value: _Action.objectif,
          child: Text(l10n.manuscritObjectifChapitre),
        ),
        PopupMenuItem<_Action>(
          value: _Action.versions,
          child: Text(l10n.manuscritVersions),
        ),
      ],
    );
  }

  Widget _pastille(Chapitre c) => PastilleStatut(
    cle: ClesManuscrit.statut(c.chemin),
    statut: c.statut,
    surChoix: (StatutChapitre s) {
      if (s != c.statut) unawaited(_modifier(c, statut: s));
    },
  );

  Widget _barreOutils(List<Chapitre> liste) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Espacements.m,
        Espacements.m,
        Espacements.m,
        Espacements.s,
      ),
      child: Wrap(
        spacing: Espacements.s,
        runSpacing: Espacements.s,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          SegmentedButton<_Vue>(
            showSelectedIcon: false,
            segments: <ButtonSegment<_Vue>>[
              ButtonSegment<_Vue>(
                value: _Vue.liste,
                icon: const Icon(
                  Icons.view_list_outlined,
                  key: ClesManuscrit.vueListe,
                ),
                label: Text(l10n.manuscritVueListe),
              ),
              ButtonSegment<_Vue>(
                value: _Vue.tableau,
                icon: const Icon(
                  Icons.dashboard_outlined,
                  key: ClesManuscrit.vueTableau,
                ),
                label: Text(l10n.manuscritVueTableau),
              ),
            ],
            selected: <_Vue>{_vue},
            onSelectionChanged: (Set<_Vue> v) =>
                setState(() => _vue = v.single),
          ),
          OutlinedButton.icon(
            key: ClesManuscrit.lire,
            onPressed: () async {
              await ActionsLecture.lire(context, liste.first.chemin);
              await _charger();
            },
            icon: const Icon(Icons.auto_stories_outlined),
            label: Text(l10n.manuscritLire),
          ),
          OutlinedButton.icon(
            key: ClesManuscrit.exporter,
            onPressed: () => DialoguesManuscrit.exporter(
              context,
              ref,
              chapitres: liste,
              reglages: _etat?.reglages ?? const ReglagesManuscrit(),
            ),
            icon: const Icon(Icons.ios_share_outlined),
            label: Text(l10n.manuscritExporter),
          ),
          IconButton(
            key: ClesManuscrit.reglages,
            tooltip: l10n.manuscritReglages,
            onPressed: _reglages,
            icon: const Icon(Icons.flag_outlined),
          ),
        ],
      ),
    );
  }

  Widget _liste(List<Chapitre> liste) => ReorderableListView.builder(
    padding: const EdgeInsets.only(bottom: Espacements.xxl * 2),
    buildDefaultDragHandles: false,
    itemCount: liste.length,
    onReorderItem: (int a, int b) => unawaited(_deplacer(a, b)),
    itemBuilder: (BuildContext context, int i) {
      final Chapitre c = liste[i];
      return ReorderableDelayedDragStartListener(
        key: ValueKey<String>(c.chemin),
        index: i,
        child: ListTile(
          leading: ReorderableDragStartListener(
            index: i,
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: CircleAvatar(child: Text('${i + 1}')),
            ),
          ),
          title: Text(c.titre),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: Espacements.m,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                _pastille(c),
                MotsChapitre(mots: c.mots, objectif: c.objectif),
              ],
            ),
          ),
          trailing: _menu(c),
          onTap: () => unawaited(_ouvrir(c)),
        ),
      );
    },
  );

  Widget _tableau(List<Chapitre> liste) {
    final bool tactile = switch (Theme.of(context).platform) {
      TargetPlatform.android || TargetPlatform.iOS => true,
      _ => false,
    };
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        Espacements.m,
        0,
        Espacements.m,
        Espacements.xxl * 2,
      ),
      child: Wrap(
        spacing: Espacements.m,
        runSpacing: Espacements.m,
        children: <Widget>[
          for (int i = 0; i < liste.length; i++)
            DragTarget<int>(
              key: ValueKey<String>(liste[i].chemin),
              onWillAcceptWithDetails: (DragTargetDetails<int> d) =>
                  d.data != i,
              onAcceptWithDetails: (DragTargetDetails<int> d) =>
                  unawaited(_deplacer(d.data, i)),
              builder:
                  (
                    BuildContext context,
                    List<int?> candidats,
                    List<Object?> _,
                  ) {
                    final Widget carte = _CarteChapitre(
                      numero: i + 1,
                      chapitre: liste[i],
                      survolee: candidats.isNotEmpty,
                      pastille: _pastille(liste[i]),
                      menu: _menu(liste[i]),
                      surAppui: () => unawaited(_ouvrir(liste[i])),
                    );
                    final Widget fantome = Material(
                      color: Colors.transparent,
                      child: Opacity(opacity: 0.85, child: carte),
                    );
                    final Widget place = Opacity(opacity: 0.3, child: carte);
                    return tactile
                        ? LongPressDraggable<int>(
                            data: i,
                            feedback: fantome,
                            childWhenDragging: place,
                            child: carte,
                          )
                        : Draggable<int>(
                            data: i,
                            feedback: fantome,
                            childWhenDragging: place,
                            child: carte,
                          );
                  },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final List<Chapitre>? chapitres = _chapitres;
    final Failure? erreur = _erreur;
    final EtatManuscrit? etat = _etat;
    final int total = <int>[
      for (final Chapitre c in chapitres ?? const <Chapitre>[]) c.mots,
    ].fold<int>(0, (int a, int b) => a + b);

    return Scaffold(
      appBar: widget.avecBarre
          ? AppBar(title: Text(l10n.manuscritTitre))
          : null,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _creer,
        icon: const Icon(Icons.add),
        label: Text(l10n.manuscritNouveau),
      ),
      body: switch ((chapitres, erreur)) {
        (_, final Failure e) => Center(child: Text(messageEchec(l10n, e))),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final List<Chapitre> liste, _) when liste.isEmpty => EtatVide(
          icone: Icons.menu_book_outlined,
          titre: l10n.manuscritAucun,
          detail: l10n.manuscritAucunDetail,
          action: FilledButton.icon(
            onPressed: _creer,
            icon: const Icon(Icons.add),
            label: Text(l10n.manuscritNouveau),
          ),
        ),
        (final List<Chapitre> liste, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (etat != null)
              BandeauEcriture(
                journal: etat.journal,
                reglages: etat.reglages,
                total: total,
                chapitres: liste.length,
                aujourdhui: DateTime.now(),
                avance: PorteeModeInterface.avance(context),
              ),
            _barreOutils(liste),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Espacements.m,
                0,
                Espacements.m,
                Espacements.s,
              ),
              child: Text(switch (_vue) {
                _Vue.liste => l10n.manuscritAideOrdre,
                _Vue.tableau => l10n.manuscritAideTableau,
              }, style: theme.textTheme.bodySmall),
            ),
            Expanded(
              child: switch (_vue) {
                _Vue.liste => _liste(liste),
                _Vue.tableau => _tableau(liste),
              },
            ),
          ],
        ),
      },
    );
  }
}

/// Carte d'un chapitre sur le tableau de liège.
class _CarteChapitre extends StatelessWidget {
  const new({
    required this.numero,
    required this.chapitre,
    required this.survolee,
    required this.pastille,
    required this.menu,
    required this.surAppui,
  });

  static const double largeur = 232;
  static const double hauteur = 196;

  final int numero;
  final Chapitre chapitre;

  /// Une autre carte est tenue au-dessus (point de dépôt).
  final bool survolee;
  final Widget pastille;
  final Widget menu;
  final VoidCallback surAppui;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    final Color c = couleurStatut(chapitre.statut);
    return SizedBox(
      key: ClesManuscrit.carte(chapitre.chemin),
      width: largeur,
      height: hauteur,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Rayons.moyen),
          side: BorderSide(
            color: survolee ? p.or : c.withValues(alpha: 0.5),
            width: survolee ? 2.5 : 1,
          ),
        ),
        child: InkWell(
          onTap: surAppui,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Container(height: 5, color: c),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Espacements.m,
                  Espacements.s,
                  0,
                  0,
                ),
                child: Row(
                  children: <Widget>[
                    Text(
                      '$numero',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: p.or,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: Espacements.s),
                    Expanded(
                      child: Text(
                        chapitre.titre,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    menu,
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Espacements.m,
                  ),
                  child: Text(
                    chapitre.resume,
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.35),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(Espacements.s),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    pastille,
                    const SizedBox(width: Espacements.s),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: MotsChapitre(
                            mots: chapitre.mots,
                            objectif: chapitre.objectif,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
