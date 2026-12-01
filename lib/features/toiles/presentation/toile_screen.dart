import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/core/widgets/decor_univers.dart';
import 'package:projet_univers/features/calendriers/application/calendriers_providers.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/application/surveillance_coffre.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/relation.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';
import 'package:projet_univers/features/entites/presentation/widgets/panneaux_liens.dart';
import 'package:projet_univers/features/export/application/export_visuel.dart';
import 'package:projet_univers/features/export/application/preparation_pdf.dart';
import 'package:projet_univers/features/toiles/application/editeur_toile.dart';
import 'package:projet_univers/features/toiles/application/generateur_toiles.dart';
import 'package:projet_univers/features/toiles/application/relations_toile_service.dart';
import 'package:projet_univers/features/toiles/application/toiles_providers.dart';
import 'package:projet_univers/features/toiles/application/toiles_service.dart';
import 'package:projet_univers/features/toiles/data/svg_toile.dart';
import 'package:projet_univers/features/toiles/domain/connexion_toile.dart';
import 'package:projet_univers/features/toiles/domain/donnees_carte_fiche.dart';
import 'package:projet_univers/features/toiles/domain/element_toile.dart';
import 'package:projet_univers/features/toiles/domain/generation_toile.dart';
import 'package:projet_univers/features/toiles/domain/geometrie_toile.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';
import 'package:projet_univers/features/toiles/presentation/editeur_toile_vue.dart';
import 'package:projet_univers/features/toiles/presentation/ressources_toile.dart';
import 'package:projet_univers/features/toiles/presentation/toiles_vue.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesToileEcran {
  static const Key panneauFiches = Key('toile.panneauFiches');
  static Key fiche(String chemin) => Key('toile.fiche.$chemin');
  static const Key relationSimple = Key('toile.relationSimple');
  static Key relation(String code) => Key('toile.relation.$code');
}

/// Écran d'une toile : l'éditeur de tableau blanc (enregistré
/// automatiquement 2 s après la dernière modification) et, sur grand
/// écran, le panneau des fiches à glisser sur la toile.
class ToileScreen extends ConsumerStatefulWidget {
  const new({required this.chemin, super.key});

  /// Chemin relatif du `.canvas`.
  final String chemin;

  /// Largeur à partir de laquelle le panneau des fiches est affiché.
  static const double largeurPanneau = 1000;

  @override
  ConsumerState<ToileScreen> createState() => _ToileScreenState();
}

class _ToileScreenState extends ConsumerState<ToileScreen> {
  EditeurToile? _editeur;
  RessourcesToile? _ressources;
  Failure? _erreur;
  final GlobalKey<EditeurToileVueState> _vue =
      GlobalKey<EditeurToileVueState>();

  @override
  void initState() {
    super.initState();
    unawaited(_charger());
  }

  @override
  void dispose() {
    // Les modifications en attente sont écrites par le contrôleur.
    _editeur?.dispose();
    _ressources?.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    final ToilesService? service = ref.read(toilesServiceProvider);
    if (service == null) return;
    final Result<Toile> r = await service.lire(widget.chemin);
    if (!mounted) return;
    setState(() {
      switch (r) {
        case Succes<Toile>(:final Toile valeur):
          _editeur = EditeurToile(
            toile: valeur,
            enregistrer: (Toile t) => service.enregistrer(widget.chemin, t),
          );
          _ressources = RessourcesToile(absolu: service.depot.absolu);
        case Echec<Toile>(:final Failure failure):
          _erreur = failure;
      }
    });
  }

  /// Toile modifiée hors de l'appli : relue si rien n'attend d'être
  /// enregistré ici.
  Future<void> _verifierExterne() async {
    final EditeurToile? e = _editeur;
    final ToilesService? service = ref.read(toilesServiceProvider);
    if (e == null || service == null || e.modifiee) return;
    final Result<Toile> r = await service.lire(widget.chemin);
    if (r case Succes<Toile>(:final Toile valeur)
        when valeur.source?.texte != e.toile.source?.texte) {
      e.remplacer(valeur);
    }
  }

  /// Aperçus traduits des fiches, pour leurs cartes.
  static Map<String, ApercuCarteFiche> apercus(
    BuildContext context,
    List<DonneesCarteFiche> fiches,
    RegistreTypes registre, {
    CatalogueCalendriers calendriers = CatalogueCalendriers.defaut,
  }) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return <String, ApercuCarteFiche>{
      for (final DonneesCarteFiche f in fiches)
        f.chemin: () {
          final TypeFiche t = registre.typePourFiche(
            code: f.type,
            cheminRelatif: f.chemin,
          );
          final Object? image = f.champs['image'];
          return ApercuCarteFiche(
            titre: f.titre,
            libelleType: ApparenceFiche.libelleType(l10n, t),
            couleur: ApparenceFiche.couleur(context, t),
            icone: ApparenceFiche.icone(t),
            image: image is String && image.trim().isNotEmpty ? image : null,
            champs: <(String, String)>[
              for (final DefinitionChamp c in t.champsCles)
                if (PreparationPdf.enTexte(
                      f.champs[c.cle],
                      option: c.type == TypeChamp.choix
                          ? (String v) => ApparenceFiche.libelleOption(l10n, v)
                          : null,
                      ouiNon: (l10n.exportOui, l10n.exportNon),
                      date: calendriers.formaterValeur,
                    )
                    case final String v when v.isNotEmpty)
                  (ApparenceFiche.libelleChamp(l10n, c), v),
            ],
          );
        }(),
    };
  }

  // --- Flèche ↔ relation -------------------------------------------------

  (ElementFichier, ElementFichier)? _fiches(ConnexionToile c) {
    final EditeurToile? e = _editeur;
    final ElementToile? a = e?.element(c.de);
    final ElementToile? b = e?.element(c.vers);
    if (a is ElementFichier &&
        b is ElementFichier &&
        _ressources?.fiche(a.fichier) != null &&
        _ressources?.fiche(b.fichier) != null) {
      return (a, b);
    }
    return null;
  }

  /// Après le tracé d'une flèche entre deux fiches : quelle relation ?
  Future<void> _proposerRelation(ConnexionToile c) async {
    final (ElementFichier, ElementFichier)? f = _fiches(c);
    final EditeurToile? editeur = _editeur;
    final RelationsToileService? relations = ref.read(
      relationsToileServiceProvider,
    );
    if (f == null || editeur == null || relations == null) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final CatalogueRelations catalogue = ref.read(catalogueRelationsProvider);
    final String de = _ressources!.fiche(f.$1.fichier)!.titre;
    final String vers = _ressources!.fiche(f.$2.fichier)!.titre;
    final String? code = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => SimpleDialog(
        title: Text(l10n.toileRelationTitre(de, vers)),
        children: <Widget>[
          SimpleDialogOption(
            key: ClesToileEcran.relationSimple,
            onPressed: () => Navigator.of(context).pop(''),
            child: Text(l10n.toileRelationSimple),
          ),
          const Divider(),
          for (final TypeRelation t in catalogue.types)
            SimpleDialogOption(
              key: ClesToileEcran.relation(t.code),
              onPressed: () => Navigator.of(context).pop(t.code),
              child: Row(
                children: <Widget>[
                  Icon(
                    c.relation == t.code
                        ? Icons.radio_button_checked
                        : Icons.share_outlined,
                    size: 18,
                  ),
                  const SizedBox(width: Espacements.m),
                  Text(libelleRelation(l10n, catalogue, t.code)),
                ],
              ),
            ),
        ],
      ),
    );
    if (code == null || code.isEmpty || code == c.relation || !mounted) return;
    final String libelle = libelleRelation(l10n, catalogue, code);
    final String? ancienne = c.relation;
    editeur.modifierConnexion(
      c.id,
      (ConnexionToile x) => x.avec(relation: code, libelle: libelle),
    );
    if (ancienne != null) {
      await relations.supprimer(
        source: f.$1.fichier,
        cible: f.$2.fichier,
        type: ancienne,
      );
    }
    final Result<Object?> r = await relations.creer(
      source: f.$1.fichier,
      cible: f.$2.fichier,
      type: code,
    );
    if (!mounted) return;
    switch (r) {
      case Succes<Object?>():
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.toileRelationCreee(de))));
      case Echec<Object?>(:final Failure failure):
        afficherEchec(context, failure);
    }
  }

  /// Avant de supprimer une flèche-relation : garder ou supprimer la
  /// relation ? `false` : on ne supprime rien.
  Future<bool> _avantSuppression(ConnexionToile c) async {
    final String? type = c.relation;
    final (ElementFichier, ElementFichier)? f = _fiches(c);
    final RelationsToileService? relations = ref.read(
      relationsToileServiceProvider,
    );
    if (type == null || f == null || relations == null) return true;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final CatalogueRelations catalogue = ref.read(catalogueRelationsProvider);
    final String? choix = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(l10n.toileSuppressionRelationTitre),
        content: Text(
          l10n.toileSuppressionRelationMessage(
            libelleRelation(l10n, catalogue, type),
            _ressources!.fiche(f.$1.fichier)!.titre,
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop('garder'),
            child: Text(l10n.toileGarderRelation),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop('supprimer'),
            child: Text(l10n.toileSupprimerRelation),
          ),
        ],
      ),
    );
    if (choix == null) return false;
    if (choix == 'supprimer') {
      final Result<Object?> r = await relations.supprimer(
        source: f.$1.fichier,
        cible: f.$2.fichier,
        type: type,
      );
      if (r case Echec<Object?>(:final Failure failure) when mounted) {
        afficherEchec(context, failure);
        return false;
      }
    }
    return true;
  }

  /// Toile générée : relue depuis les fiches (les éléments ajoutés à la
  /// main sont gardés) ; annulable.
  Future<void> _rafraichir() async {
    final EditeurToile? e = _editeur;
    final GenerateurToiles? g = ref.read(generateurToilesProvider);
    final ParametresGeneration? p = e == null
        ? null
        : GenerationToile.parametres(e.toile);
    if (e == null || g == null || p == null) return;
    final Result<Toile> r = await g.calculer(
      p,
      libelles: ActionsToiles.libellesRelations(context, ref),
      existante: e.toile,
    );
    if (!mounted) return;
    switch (r) {
      case Succes<Toile>(:final Toile valeur):
        e.remplacerContenu(valeur);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).toileRafraichie)),
        );
      case Echec<Toile>(:final Failure failure):
        afficherEchec(context, failure);
    }
  }

  /// Export PNG, SVG ou PDF de la vue ou de toute la toile.
  Future<void> _exporter() async {
    final EditeurToile? e = _editeur;
    final EditeurToileVueState? vue = _vue.currentState;
    if (e == null || vue == null) return;
    final (FormatExport, ZoneExport)? choix = await ExportVisuel.choisir(
      context,
    );
    if (choix == null || !mounted) return;
    e.deselectionner();
    final Rect zone = vue.zoneExport(choix.$2);
    final String titre = Toile.titreDe(widget.chemin);
    final RessourcesToile? ressources = _ressources;
    final Uint8List octets = switch (choix.$1) {
      FormatExport.svg => Uint8List.fromList(
        utf8.encode(
          SvgToile.generer(
            e.toile,
            zone: zone,
            palette: StyleUnivers.de(context).palette,
            fiche: ressources?.fiche,
            // Chemins des images relatifs au coffre : le SVG les retrouve
            // s'il est enregistré à la racine du coffre.
            cheminImage: (String f) => f,
          ),
        ),
      ),
      FormatExport.png => await vue.png(zone),
      FormatExport.pdf => await ExportVisuel.pdf(
        await vue.png(zone),
        zone.size,
        titre: titre,
      ),
    };
    if (!mounted) return;
    await ExportVisuel.enregistrer(
      context,
      ref,
      nom: titre,
      format: choix.$1,
      octets: octets,
    );
  }

  // --- Ajouts -------------------------------------------------------------

  void _poserFiche(ResumeFiche f, Offset monde) {
    final ApercuCarteFiche? apercu = _ressources?.fiche(f.chemin);
    _editeur?.ajouterFichier(
      f.chemin,
      monde,
      entiteId: f.id,
      // Hauteur selon le contenu : pas de grand vide sous 2 champs.
      hauteur: apercu == null
          ? 220
          : GeometrieToile.hauteurCarteFiche(
              champs: apercu.champs.length,
              image: apercu.image != null,
            ),
    );
  }

  Future<void> _choisirFiche() async {
    final ResumeFiche? f = await showModalBottomSheet<ResumeFiche>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: _PanneauFiches(
          surChoisir: (ResumeFiche f) => Navigator.of(context).pop(f),
        ),
      ),
    );
    final Offset? centre = _vue.currentState?.centreMonde;
    if (f != null && centre != null) _poserFiche(f, centre);
  }

  Future<void> _ajouterImage(Offset centre) async {
    final String? source = await ref
        .read(plateformeCoffresProvider)
        .choisirImage();
    final EntiteService? fiches = ref.read(entiteServiceProvider);
    if (source == null || fiches == null) return;
    switch (await fiches.importerMedia(source)) {
      case Succes<String>(:final String valeur):
        _editeur?.ajouterImage(valeur, centre);
      case Echec<String>(:final Failure failure):
        if (mounted) afficherEchec(context, failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    ref.listen(changementsExternesProvider, (
      AsyncValue<LotChangements>? _,
      AsyncValue<LotChangements> lot,
    ) {
      if (lot.value?.chemins.contains(widget.chemin) ?? false) {
        unawaited(_verifierExterne());
      }
    });
    final List<DonneesCarteFiche> donnees =
        ref.watch(donneesCartesFichesProvider).value ??
        const <DonneesCarteFiche>[];
    final RegistreTypes registre = ref.watch(registreTypesProvider);
    _ressources?.remplacerFiches(
      apercus(
        context,
        donnees,
        registre,
        calendriers: ref.read(catalogueCalendriersProvider),
      ),
    );

    final EditeurToile? e = _editeur;
    final Failure? erreur = _erreur;
    final bool large =
        MediaQuery.sizeOf(context).width >= ToileScreen.largeurPanneau;
    return Scaffold(
      appBar: AppBar(
        title: Text(Toile.titreDe(widget.chemin)),
        actions: <Widget>[
          if (e != null) _EtatSauvegarde(editeur: e),
          if (e != null)
            IconButton(
              key: const Key('toile.exporter'),
              tooltip: l10n.exportVisuelMenu,
              icon: const Icon(Icons.ios_share),
              onPressed: () => unawaited(_exporter()),
            ),
        ],
      ),
      body: FondUnivers(
        intensite: 0.4,
        child: switch ((e, erreur)) {
          (null, null) => const Center(child: CircularProgressIndicator()),
          (null, final Failure f) => Center(
            child: Padding(
              padding: const EdgeInsets.all(Espacements.l),
              child: Text(messageEchec(l10n, f)),
            ),
          ),
          (final EditeurToile ed, _) => Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: Stack(
                  children: <Widget>[
                    Positioned.fill(
                      child: DragTarget<ResumeFiche>(
                        onAcceptWithDetails:
                            (DragTargetDetails<ResumeFiche> d) {
                              final EditeurToileVueState? v = _vue.currentState;
                              if (v == null) return;
                              _poserFiche(
                                d.data,
                                v.versMondeGlobal(
                                  d.offset + const Offset(120, 30),
                                ),
                              );
                            },
                        builder: (BuildContext _, List<ResumeFiche?> _, _) =>
                            EditeurToileVue(
                              key: _vue,
                              editeur: ed,
                              ressources: _ressources,
                              surOuvrirFichier: (String fichier) => unawaited(
                                ActionsFiches.ouvrir(context, fichier),
                              ),
                              surNouvelleFleche: _proposerRelation,
                              demanderSuppressionFleche: _avantSuppression,
                              surAjouterFiche: large ? null : _choisirFiche,
                              surAjouterImage: _ajouterImage,
                              surRafraichir: () => unawaited(_rafraichir()),
                            ),
                      ),
                    ),
                    Positioned(
                      left: Espacements.m,
                      bottom: Espacements.m,
                      right: 240,
                      child: IgnorePointer(
                        child: Text(
                          l10n.toileAide,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (large) ...<Widget>[
                const VerticalDivider(width: 1),
                SizedBox(
                  width: 300,
                  child: Material(
                    key: ClesToileEcran.panneauFiches,
                    color: theme.colorScheme.surfaceContainerLowest,
                    child: _PanneauFiches(
                      surChoisir: (ResumeFiche f) {
                        final Offset? c = _vue.currentState?.centreMonde;
                        if (c != null) _poserFiche(f, c);
                      },
                      glissable: true,
                    ),
                  ),
                ),
              ],
            ],
          ),
        },
      ),
    );
  }
}

class _EtatSauvegarde extends StatelessWidget {
  const new({required this.editeur});

  final EditeurToile editeur;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: editeur,
      builder: (BuildContext context, Widget? _) {
        final (IconData icone, String texte) = switch (editeur.etatSauvegarde) {
          EtatSauvegardeToile.aJour => (
            Icons.cloud_done_outlined,
            l10n.toileEtatAJour,
          ),
          EtatSauvegardeToile.enAttente => (
            Icons.edit_note,
            l10n.toileEtatEnAttente,
          ),
          EtatSauvegardeToile.enCours => (Icons.sync, l10n.toileEtatEnCours),
          EtatSauvegardeToile.echec => (
            Icons.error_outline,
            l10n.toileEtatEchec,
          ),
        };
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: Espacements.m),
          child: Tooltip(
            message: editeur.echec == null
                ? texte
                : '$texte : ${messageEchec(l10n, editeur.echec!)}',
            child: Icon(icone, key: const Key('toile.etat')),
          ),
        );
      },
    );
  }
}

/// Liste des fiches à poser sur la toile : recherche, toucher pour
/// ajouter au centre, ou glisser (grand écran).
class _PanneauFiches extends ConsumerStatefulWidget {
  const new({required this.surChoisir, this.glissable = false});

  final ValueChanged<ResumeFiche> surChoisir;
  final bool glissable;

  @override
  ConsumerState<_PanneauFiches> createState() => _PanneauFichesState();
}

class _PanneauFichesState extends ConsumerState<_PanneauFiches> {
  String _filtre = '';

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final RegistreTypes registre = ref.watch(registreTypesProvider);
    final String f = _filtre.trim().toLowerCase();
    final List<ResumeFiche> fiches = <ResumeFiche>[
      for (final ResumeFiche x
          in ref.watch(fichesIndexeesProvider).value ?? const <ResumeFiche>[])
        if (f.isEmpty || x.titre.toLowerCase().contains(f)) x,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Espacements.m,
            Espacements.m,
            Espacements.m,
            Espacements.xs,
          ),
          child: TitreSection(l10n.toileFichesPanneau),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Espacements.m),
          child: TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: l10n.toileFichesRecherche,
              isDense: true,
            ),
            onChanged: (String v) => setState(() => _filtre = v),
          ),
        ),
        if (widget.glissable)
          Padding(
            padding: const EdgeInsets.all(Espacements.m),
            child: Text(
              l10n.toileGlisserFiche,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        Expanded(
          child: ListView.builder(
            itemCount: fiches.length,
            itemBuilder: (BuildContext context, int i) {
              final ResumeFiche x = fiches[i];
              final TypeFiche t = registre.typePourFiche(
                code: x.type,
                cheminRelatif: x.chemin,
              );
              final Widget tuile = ListTile(
                key: ClesToileEcran.fiche(x.chemin),
                dense: true,
                leading: Icon(
                  ApparenceFiche.icone(t),
                  color: ApparenceFiche.couleur(context, t),
                ),
                title: Text(x.titre, overflow: TextOverflow.ellipsis),
                subtitle: Text(ApparenceFiche.libelleType(l10n, t)),
                onTap: () => widget.surChoisir(x),
              );
              if (!widget.glissable) return tuile;
              return Draggable<ResumeFiche>(
                data: x,
                feedback: Material(
                  elevation: 6,
                  borderRadius: BorderRadius.circular(Rayons.moyen),
                  color: theme.colorScheme.surfaceContainerHigh,
                  child: SizedBox(
                    width: 240,
                    child: ListTile(
                      leading: Icon(
                        ApparenceFiche.icone(t),
                        color: ApparenceFiche.couleur(context, t),
                      ),
                      title: Text(x.titre),
                    ),
                  ),
                ),
                child: tuile,
              );
            },
          ),
        ),
      ],
    );
  }
}
