import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/core/widgets/decor_univers.dart';
import 'package:projet_univers/features/calendriers/application/calendriers_providers.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/cartes/application/cartes_providers.dart';
import 'package:projet_univers/features/cartes/presentation/mini_carte.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/application/surveillance_coffre.dart';
import 'package:projet_univers/features/coffres/domain/config_coffre.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/corbeille/data/corbeille_repository.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/application/renommage_service.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/relation.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';
import 'package:projet_univers/features/entites/presentation/dialogues_fiche.dart';
import 'package:projet_univers/features/entites/presentation/editeur/editeur_markdown.dart';
import 'package:projet_univers/features/entites/presentation/widgets/apercu_fiche_lien.dart';
import 'package:projet_univers/features/entites/presentation/widgets/champ_formulaire.dart';
import 'package:projet_univers/features/entites/presentation/widgets/graphe_local_mini.dart';
import 'package:projet_univers/features/entites/presentation/widgets/images_fiche.dart';
import 'package:projet_univers/features/entites/presentation/widgets/panneau_questions.dart';
import 'package:projet_univers/features/entites/presentation/widgets/panneaux_liens.dart';
import 'package:projet_univers/features/espace/application/onglets_controleur.dart';
import 'package:projet_univers/features/export/application/preparation_pdf.dart';
import 'package:projet_univers/features/export/presentation/actions_export.dart';
import 'package:projet_univers/features/historique/domain/commande.dart';
import 'package:projet_univers/features/historique/presentation/actions_historique.dart';
import 'package:projet_univers/features/manuscrit/presentation/carte_partage.dart';
import 'package:projet_univers/features/manuscrit/presentation/lecture_screen.dart';
import 'package:projet_univers/features/manuscrit/presentation/versions_screen.dart';
import 'package:projet_univers/features/parametres/application/preferences_providers.dart';
import 'package:projet_univers/features/parametres/domain/mode_interface.dart';
import 'package:projet_univers/features/parametres/domain/preferences_app.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';
import 'package:projet_univers/features/toiles/application/toiles_providers.dart';
import 'package:projet_univers/features/toiles/domain/resume_toile.dart';
import 'package:projet_univers/features/toiles/presentation/toiles_vue.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesFicheEcran {
  static const Key titre = Key('fiche.titre');
  static const Key alias = Key('fiche.alias');
  static const Key tags = Key('fiche.tags');
  static const Key concentration = Key('fiche.concentration');
  static const Key enregistrer = Key('fiche.enregistrer');
  static const Key conflitExterne = Key('fiche.conflitExterne');
  static const Key exporterPdf = Key('fiche.exporterPdf');
  static const Key lire = Key('fiche.lire');
  static const Key versions = Key('fiche.versions');
  static const Key cartePartage = Key('fiche.cartePartage');
  static const Key toiles = Key('fiche.toiles');
  static const Key apercu = Key('fiche.apercu');
  static const Key profondeurGraphe = Key('fiche.profondeurGraphe');
  static const Key completer = Key('fiche.completer');
  static Key champ(String cle) => Key('fiche.champ.$cle');
}

/// Édition d'une fiche : formulaire généré depuis le schéma de son type.
class FicheScreen extends ConsumerStatefulWidget {
  const new({required this.chemin, this.enOnglet = false, super.key});

  /// Chemin de la fiche, relatif au coffre.
  final String chemin;

  /// Affichée dans un onglet de l'espace (ordinateur) plutôt que comme un
  /// écran à part : fermer ferme l'onglet.
  final bool enOnglet;

  @override
  ConsumerState<FicheScreen> createState() => _FicheScreenState();
}

class _FicheScreenState extends ConsumerState<FicheScreen> {
  /// Délai de la sauvegarde automatique après la dernière frappe.
  static const Duration delaiSauvegarde = Duration(seconds: 2);

  /// Largeur à partir de laquelle la colonne de droite (graphe local,
  /// relations, rétroliens) s'affiche.
  static const double largeurDeuxColonnes = 1000;
  static const double largeurColonneDroite = 320;

  Entite? _fiche;
  Failure? _erreur;
  bool _enregistrement = false;
  bool _concentration = false;

  /// L'utilisateur a choisi de quitter sans enregistrer (après un échec).
  bool _abandon = false;

  /// Le fichier a été modifié hors de l'appli alors que la fiche avait
  /// des modifications pas encore enregistrées : l'utilisateur choisit.
  bool _conflitExterne = false;

  /// Change à chaque rechargement : recrée les champs de saisie.
  int _generation = 0;

  Timer? _minuteur;

  /// L'éditeur est déplacé (pas recréé) quand on change de disposition
  /// ou de mode concentration ; nouvelle clé à chaque rechargement.
  GlobalKey _cleEditeur = GlobalKey(debugLabel: 'editeur');

  EntiteService? get _service => ref.read(entiteServiceProvider);

  /// Service capturé au chargement : `ref` n'est plus utilisable dans
  /// `dispose`.
  EntiteService? _serviceCapture;

  @override
  void initState() {
    super.initState();
    // Petite fiche : lue tout de suite, affichée dès la première image.
    final EntiteService? service = _service;
    final Entite? immediate = service?.lireImmediat(widget.chemin);
    if (immediate != null) {
      _serviceCapture = service;
      _fiche = immediate;
      _generation++;
      _cleEditeur = GlobalKey(debugLabel: 'editeur-$_generation');
    } else {
      unawaited(_charger());
    }
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    // Onglet fermé ou écran quitté avec des frappes pas encore
    // enregistrées : on les enregistre (sans attendre).
    final Entite? f = _fiche;
    final EntiteService? service = _serviceCapture;
    if (f != null && service != null && f.estModifiee && !_abandon) {
      unawaited(service.enregistrer(f));
    }
    super.dispose();
  }

  /// Quitte l'écran : ferme l'onglet, ou revient à l'écran précédent.
  void _fermerEcran() {
    if (widget.enOnglet) {
      ref.read(ongletsProvider.notifier).fermer(widget.chemin);
    } else {
      context.pop();
    }
  }

  Future<void> _charger() async {
    final EntiteService? service = _service;
    _serviceCapture = service;
    if (service == null) return;
    final Result<Entite> r = await service.lire(widget.chemin);
    if (!mounted) return;
    setState(() {
      _fiche = r.valeurOuNull;
      _erreur = r.failureOuNull;
      _generation++;
      _cleEditeur = GlobalKey(debugLabel: 'editeur-$_generation');
    });
  }

  /// Mode lecture (frappes en attente enregistrées d'abord).
  Future<void> _lire() async {
    if (!await _enregistrer() || !mounted) return;
    await ActionsLecture.lire(context, widget.chemin);
  }

  /// Versions du chapitre ; le texte est relu si une version a été
  /// restaurée.
  Future<void> _versions() async {
    if (!await _enregistrer() || !mounted) return;
    if (await VersionsScreen.ouvrir(context, widget.chemin)) {
      await _charger();
    }
  }

  /// Le fichier de la fiche a changé sur le disque (autre éditeur).
  Future<void> _verifierModificationExterne() async {
    final EntiteService? service = _service;
    final Entite? f = _fiche;
    if (service == null || f == null || _enregistrement) return;
    final Result<Entite> r = await service.lire(widget.chemin);
    if (!mounted) return;
    final String? texte = r.valeurOuNull?.source?.texte;
    // Fichier supprimé, illisible, ou écrit par l'appli elle-même.
    final Entite? actuelle = _fiche;
    if (texte == null || actuelle == null) return;
    if (texte == actuelle.source?.texte) return;
    if (actuelle.estModifiee) {
      setState(() => _conflitExterne = true);
      return;
    }
    await _charger();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context).ficheRechargeeExterne),
      ),
    );
  }

  /// Conflit : abandonne les frappes locales et relit le fichier.
  Future<void> _rechargerVersionExterne() async {
    _minuteur?.cancel();
    setState(() => _conflitExterne = false);
    await _charger();
  }

  void _modifier(Entite Function(Entite f) modification) {
    final Entite? f = _fiche;
    if (f == null) return;
    setState(() => _fiche = modification(f));
    _planifierSauvegarde();
  }

  /// Frappe dans le texte : l'éditeur affiche déjà le texte, l'écran
  /// n'est reconstruit que si l'état « modifiée » change (sinon chaque
  /// frappe reconstruisait tout l'écran, lot V3-1).
  void _modifierCorps(String corps) {
    final Entite? f = _fiche;
    if (f == null) return;
    final Entite nouvelle = f.avecCorps(corps);
    if (nouvelle.estModifiee != f.estModifiee) {
      setState(() => _fiche = nouvelle);
    } else {
      _fiche = nouvelle;
    }
    _planifierSauvegarde();
  }

  /// Sauvegarde automatique 2 s après la dernière modification.
  void _planifierSauvegarde() {
    _minuteur?.cancel();
    _minuteur = Timer(delaiSauvegarde, () => unawaited(_enregistrer()));
  }

  /// Enregistre la fiche si elle est modifiée. [confirmer] affiche un
  /// message de réussite (enregistrement manuel).
  Future<bool> _enregistrer({bool confirmer = false}) async {
    _minuteur?.cancel();
    final Entite? f = _fiche;
    final EntiteService? service = _service;
    if (f == null || service == null) return false;
    if (!f.estModifiee) return true;
    if (_enregistrement) {
      // Un enregistrement est en cours : on réessaiera juste après.
      _minuteur = Timer(delaiSauvegarde, () => unawaited(_enregistrer()));
      return false;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (f.titre.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.ficheTitreVide)));
      return false;
    }
    setState(() => _enregistrement = true);
    final Result<Entite> r = await service.enregistrer(f);
    if (!mounted) return false;
    setState(() => _enregistrement = false);
    switch (r) {
      case Succes<Entite>(:final Entite valeur):
        setState(() {
          final Entite? courante = _fiche;
          // Frappes pendant l'enregistrement : on les garde, en prenant
          // le fichier écrit comme nouvelle référence.
          _fiche = identical(courante, f) || courante == null
              ? valeur
              : courante.avecSource(valeur.source);
        });
        if (_fiche?.estModifiee ?? false) {
          _minuteur = Timer(delaiSauvegarde, () => unawaited(_enregistrer()));
        }
        if (confirmer) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(l10n.ficheEnregistree)));
        }
        return true;
      case Echec<Entite>(:final Failure failure):
        afficherEchec(context, failure);
        return false;
    }
  }

  Future<void> _quitter() async {
    if (await _enregistrer()) {
      if (mounted) _fermerEcran();
      return;
    }
    if (!mounted) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool quitter = await DialoguesFiche.confirmer(
      context,
      titre: l10n.ficheModificationsNonEnregistrees,
      message: l10n.ficheQuitterSansEnregistrer,
      action: l10n.ficheAbandonner,
    );
    if (quitter && mounted) {
      setState(() => _abandon = true);
      _fermerEcran();
    }
  }

  Future<void> _supprimer() async {
    final Entite? f = _fiche;
    final EntiteService? service = _service;
    if (f == null || service == null) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    // Pas de confirmation : la fiche va à la corbeille, et « Annuler »
    // (message, Ctrl+Z) la ramène.
    _minuteur?.cancel();
    final Result<ElementCorbeille?> r = await service.supprimer(f);
    if (!mounted) return;
    switch (r) {
      case Succes<ElementCorbeille?>(:final ElementCorbeille? valeur):
        if (valeur != null) {
          ActionsHistorique.enregistrer(ref, CommandeSuppression(valeur));
        }
        // Le message survit à la fermeture de la fiche.
        final VoidCallback annuler = ActionsHistorique.annulerPlusTard(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.ficheMiseCorbeille(f.titre)),
            action: SnackBarAction(
              label: l10n.historiqueAnnuler,
              onPressed: annuler,
            ),
          ),
        );
        setState(() => _abandon = true);
        _fermerEcran();
      case Echec<ElementCorbeille?>(:final Failure failure):
        afficherEchec(context, failure);
    }
  }

  Future<void> _renommer() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (!await _enregistrer() || !mounted) return;
    final Entite? f = _fiche;
    final RenommageService? service = ref.read(renommageServiceProvider);
    if (f == null || service == null) return;
    final String? titre = await DialoguesFiche.demanderTexte(
      context,
      titre: l10n.ficheRenommerTitre,
      libelle: l10n.ficheTitre,
      messageVide: l10n.ficheTitreVide,
      valeurInitiale: f.titre,
      action: l10n.ficheRenommerAction,
      aide: l10n.ficheRenommerAide,
    );
    if (titre == null || titre == f.titre || !mounted) return;
    final Result<ResultatRenommage> r = await service.renommer(f, titre);
    if (!mounted) return;
    switch (r) {
      case Succes<ResultatRenommage>(:final ResultatRenommage valeur):
        ActionsHistorique.enregistrer(
          ref,
          CommandeRenommage(
            chemin: valeur.fiche.chemin!,
            ancienTitre: f.titre,
            nouveauTitre: valeur.fiche.titre,
          ),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l10n.ficheRenommee(valeur.liensReecrits, valeur.fichiersModifies),
            ),
          ),
        );
        if (widget.enOnglet) {
          ref
              .read(ongletsProvider.notifier)
              .remplacer(widget.chemin, valeur.fiche.chemin!);
        } else {
          context.pushReplacement(
            Uri(
              path: RouteApp.fiche.chemin,
              queryParameters: <String, String>{
                RouteApp.parametreChemin: valeur.fiche.chemin!,
              },
            ).toString(),
          );
        }
      case Echec<ResultatRenommage>(failure: EchecValidation(champ: 'titre')):
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.ficheRenommerTitreExiste)));
      case Echec<ResultatRenommage>(:final Failure failure):
        afficherEchec(context, failure);
    }
  }

  Future<void> _deplacer(RegistreTypes registre) async {
    if (!await _enregistrer() || !mounted) return;
    final Entite? f = _fiche;
    final EntiteService? service = _service;
    if (f == null || service == null) return;
    final List<String> dossiers = <String>{
      ...StructureCoffre.dossiersStandard.where(
        (String d) =>
            d != StructureCoffre.dossierMedias &&
            d != StructureCoffre.dossierToiles,
      ),
      for (final TypeFiche t in registre.types) t.dossier,
    }.toList();
    final String? dossier = await DialoguesFiche.choisirDossier(
      context,
      dossiers,
    );
    if (dossier == null || !mounted) return;
    final Result<Entite> r = await service.deplacer(f, dossier);
    if (!mounted) return;
    switch (r) {
      case Succes<Entite>(:final Entite valeur):
        if (valeur.chemin != f.chemin) {
          ActionsHistorique.enregistrer(
            ref,
            CommandeDeplacement(
              avant: f.chemin!,
              apres: valeur.chemin!,
              titre: valeur.titre,
            ),
          );
        }
        setState(() => _fiche = valeur);
        if (widget.enOnglet) {
          ref
              .read(ongletsProvider.notifier)
              .remplacer(widget.chemin, valeur.chemin!);
        }
      case Echec<Entite>(:final Failure failure):
        afficherEchec(context, failure);
    }
  }

  Future<String?> _importerImage() async {
    final String? image = await ref
        .read(plateformeCoffresProvider)
        .choisirImage();
    final EntiteService? service = _service;
    if (image == null || service == null) return null;
    final Result<String> r = await service.importerMedia(image);
    if (r case Echec<String>(:final Failure failure) when mounted) {
      afficherEchec(context, failure);
    }
    return r.valeurOuNull;
  }

  Future<void> _ajouterChamp(TypeFiche type) async {
    final DefinitionChamp? champ = await DialoguesFiche.nouveauChamp(
      context,
      type,
    );
    if (champ == null) return;
    final Result<Object?> r = await ref
        .read(coffreOuvertControleurProvider.notifier)
        .modifierConfig((ConfigCoffre c) {
          final Object? existants = c.champsPersonnalises[type.code];
          return c.copyWith(
            champsPersonnalises: <String, Object?>{
              ...c.champsPersonnalises,
              type.code: <Object?>[
                if (existants is List<Object?>) ...existants,
                champ.versJson(),
              ],
            },
          );
        });
    if (r case Echec<Object?>(:final Failure failure) when mounted) {
      afficherEchec(context, failure);
    }
  }

  Future<void> _ouvrirLien(String nom) async {
    // Le lien quitte la fiche : on enregistre d'abord.
    await _enregistrer();
    if (mounted) await ActionsFiches.ouvrirParNom(context, ref, nom);
  }

  Widget _etatSauvegarde(AppLocalizations l10n, Entite fiche) {
    final (IconData icone, String texte) = _enregistrement
        ? (Icons.sync, l10n.editeurSauvegardeEnCours)
        : fiche.estModifiee
        ? (Icons.edit_note, l10n.editeurModifie)
        : (Icons.cloud_done_outlined, l10n.editeurSauvegardeAuto);
    final ThemeData theme = Theme.of(context);
    return Tooltip(
      message: texte,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Espacements.s),
        child: Row(
          key: const Key('fiche.etat'),
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icone, size: 16, color: theme.colorScheme.onSurfaceVariant),
            if (MediaQuery.sizeOf(context).width >= 600) ...<Widget>[
              const SizedBox(width: Espacements.xs),
              Text(
                texte,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// « Répondre » à une question guide : elle devient un intertitre à la
  /// fin du texte, et l'onglet « Histoire » s'affiche.
  void _repondre(String question) {
    _modifier((Entite f) {
      final String corps = f.corps.trimRight();
      return f.avecCorps(
        '${corps.isEmpty ? '' : '$corps\n\n'}## $question\n\n',
      );
    });
    setState(() {
      _cleEditeur = GlobalKey(debugLabel: 'editeur');
      _ongletDemande = 0;
      _generationOnglets++;
    });
  }

  /// Change à chaque demande d'onglet (« Répondre », « Compléter ») :
  /// les onglets vont sur [_ongletDemande].
  int _generationOnglets = 0;
  int _ongletDemande = 0;

  /// Aperçu du texte à côté de l'éditeur (grand écran), masquable.
  /// `null` tant que l'utilisateur n'a rien choisi : masqué en Mode
  /// Simple, affiché en Mode Avancé.
  bool? _apercuChoisi;

  bool get _apercu =>
      _apercuChoisi ??
      ref.watch(
            preferencesControleurProvider.select(
              (PreferencesApp p) => p.modeInterface,
            ),
          ) ==
          ModeInterface.avance;

  void _allerOnglet(int i) => setState(() {
    _ongletDemande = i;
    _generationOnglets++;
  });

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    ref.listen(changementsExternesProvider, (
      AsyncValue<LotChangements>? _,
      AsyncValue<LotChangements> lot,
    ) {
      if (lot.value?.chemins.contains(widget.chemin) ?? false) {
        unawaited(_verifierModificationExterne());
      }
    });
    final RegistreTypes registre = ref.watch(registreTypesProvider);
    // Fiches et toiles : un lien peut viser l'une ou l'autre.
    final List<NomFiche> noms = ref.watch(nomsLiablesProvider);
    final Entite? fiche = _fiche;
    final Failure? erreur = _erreur;

    if (fiche == null) {
      return Scaffold(
        appBar: widget.enOnglet ? null : AppBar(),
        body: Center(
          child: erreur == null
              ? const CircularProgressIndicator()
              : Padding(
                  padding: const EdgeInsets.all(Espacements.l),
                  child: Text(messageEchec(l10n, erreur)),
                ),
        ),
      );
    }

    final TypeFiche type = registre.typePourFiche(
      code: fiche.codeType,
      cheminRelatif: fiche.chemin,
    );
    final bool modifiee = fiche.estModifiee;
    bool existe(String nom) => ActionsFiches.cheminPourNom(noms, nom) != null;
    String absolu(String relatif) => _service?.depot.absolu(relatif) ?? relatif;

    Widget editeur(DispositionEditeur disposition) => EditeurMarkdown(
      key: _cleEditeur,
      texteInitial: fiche.corps,
      noms: noms,
      existe: existe,
      surLien: (String nom) => unawaited(_ouvrirLien(nom)),
      apercuLien: (String nom) => ApercuFicheLien(nom: nom),
      disposition: disposition,
      surChangement: _modifierCorps,
    );

    final List<Widget> actions = <Widget>[
      IconButton(
        key: ClesFicheEcran.enregistrer,
        tooltip: l10n.ficheEnregistrer,
        icon: const Icon(Icons.save_outlined),
        onPressed: modifiee && !_enregistrement
            ? () => _enregistrer(confirmer: true)
            : null,
      ),
      IconButton(
        key: ClesFicheEcran.concentration,
        tooltip: _concentration
            ? l10n.ficheQuitterConcentration
            : l10n.ficheConcentration,
        icon: Icon(
          _concentration ? Icons.fullscreen_exit : Icons.center_focus_strong,
        ),
        onPressed: () => setState(() => _concentration = !_concentration),
      ),
      if (!_concentration)
        PopupMenuButton<VoidCallback>(
          onSelected: (VoidCallback action) => action(),
          itemBuilder: (BuildContext context) => <PopupMenuEntry<VoidCallback>>[
            PopupMenuItem<VoidCallback>(
              value: _renommer,
              child: Text(l10n.ficheRenommer),
            ),
            if (fiche.id case final String id)
              PopupMenuItem<VoidCallback>(
                value: () => unawaited(
                  context.push(
                    Uri(
                      path: RouteApp.graphe.chemin,
                      queryParameters: <String, String>{
                        RouteApp.parametreCentre: id,
                      },
                    ).toString(),
                  ),
                ),
                child: Text(l10n.grapheVoirDans),
              ),
            PopupMenuItem<VoidCallback>(
              value: () => _deplacer(registre),
              child: Text(l10n.ficheDeplacer),
            ),
            PopupMenuItem<VoidCallback>(
              key: ClesFicheEcran.lire,
              value: () => unawaited(_lire()),
              child: Text(l10n.ficheLire),
            ),
            if (p.posix.split(widget.chemin).first ==
                StructureCoffre.dossierChapitres)
              PopupMenuItem<VoidCallback>(
                key: ClesFicheEcran.versions,
                value: () => unawaited(_versions()),
                child: Text(l10n.ficheVersions),
              ),
            PopupMenuItem<VoidCallback>(
              key: ClesFicheEcran.cartePartage,
              value: () => unawaited(CartePartage.ouvrir(context, ref, fiche)),
              child: Text(l10n.ficheCartePartage),
            ),
            PopupMenuItem<VoidCallback>(
              key: ClesFicheEcran.exporterPdf,
              value: () => unawaited(
                ActionsExport.exporterFichePdf(context, ref, fiche),
              ),
              child: Text(l10n.ficheExporterPdf),
            ),
            PopupMenuItem<VoidCallback>(
              value: _supprimer,
              child: Text(l10n.ficheSupprimer),
            ),
          ],
        ),
    ];

    // Les champs longs (apparence, personnalité…) ont chacun leur onglet.
    final List<DefinitionChamp> longs = <DefinitionChamp>[
      for (final DefinitionChamp c in type.champs)
        if (c.type == TypeChamp.texteLong) c,
    ];

    Widget formulaire() => _Formulaire(
      key: ValueKey<int>(_generation),
      fiche: fiche,
      type: type,
      surModification: _modifier,
      surImporterImage: _importerImage,
      surAjouterChamp: () => _ajouterChamp(type),
      cheminAbsolu: absolu,
    );

    final Widget corps = _concentration
        ? CallbackShortcuts(
            bindings: <ShortcutActivator, VoidCallback>{
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  setState(() => _concentration = false),
            },
            child: editeur(DispositionEditeur.concentration),
          )
        : LayoutBuilder(
            builder: (BuildContext context, BoxConstraints c) {
              final bool large = c.maxWidth >= largeurDeuxColonnes;
              final double largeurCentre = large
                  ? c.maxWidth - largeurColonneDroite
                  : c.maxWidth;
              final bool coteACotePossible =
                  largeurCentre - 2 * Espacements.l >=
                  EditeurMarkdown.largeurCoteACote;
              final List<(String, Widget)> onglets = <(String, Widget)>[
                (
                  l10n.ficheHistoire,
                  editeur(
                    coteACotePossible && _apercu
                        ? DispositionEditeur.coteACote
                        : DispositionEditeur.onglets,
                  ),
                ),
                for (final DefinitionChamp d in longs)
                  (
                    ApparenceFiche.libelleChamp(l10n, d),
                    _ChampLong(
                      key: ValueKey<String>('long-${d.cle}-$_generation'),
                      definition: d,
                      valeur: fiche.valeur(d.cle),
                      surChangement: (Object? v) =>
                          _modifier((Entite f) => f.avecValeur(d.cle, v)),
                    ),
                  ),
                (l10n.ficheChamps, formulaire()),
                if (!large)
                  (
                    l10n.relationsTitre,
                    _Liens(fiche: fiche, surModification: _modifier),
                  ),
              ];
              final double hauteurOnglets = math.max(
                480,
                c.maxHeight - Espacements.l * 2,
              );
              final Widget centre = CustomScrollView(
                slivers: <Widget>[
                  SliverPadding(
                    padding: EdgeInsets.all(
                      large ? Espacements.l : Espacements.m,
                    ),
                    sliver: SliverList.list(
                      children: <Widget>[
                        _EnTeteFiche(
                          fiche: fiche,
                          type: type,
                          imageAbsolue: fiche.image == null
                              ? null
                              : absolu(fiche.image!),
                          surModification: _modifier,
                          actions: widget.enOnglet ? actions : null,
                        ),
                        const SizedBox(height: Espacements.m),
                        _CartesChamps(
                          fiche: fiche,
                          type: type,
                          // « Fiche » : après Histoire et les champs longs.
                          surCompleter: () => _allerOnglet(1 + longs.length),
                        ),
                        PanneauQuestions(type: type, surRepondre: _repondre),
                        const SizedBox(height: Espacements.m),
                        SizedBox(
                          height: hauteurOnglets,
                          child: _CarteOnglets(
                            onglets: onglets,
                            demande: (_ongletDemande, _generationOnglets),
                            etat: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                if (coteACotePossible)
                                  IconButton(
                                    key: ClesFicheEcran.apercu,
                                    tooltip: _apercu
                                        ? l10n.ficheMasquerApercu
                                        : l10n.ficheAfficherApercu,
                                    visualDensity: VisualDensity.compact,
                                    isSelected: _apercu,
                                    icon: const Icon(
                                      Icons.vertical_split_outlined,
                                      size: 18,
                                    ),
                                    onPressed: () => setState(
                                      () => _apercuChoisi = !_apercu,
                                    ),
                                  ),
                                _etatSauvegarde(l10n, fiche),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
              if (!large) return centre;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(child: centre),
                  SizedBox(
                    width: largeurColonneDroite,
                    // Une image plus tard : le texte s'affiche d'abord.
                    child: _Differe(
                      child: _ColonneDroite(
                        fiche: fiche,
                        surModification: _modifier,
                      ),
                    ),
                  ),
                ],
              );
            },
          );

    final Widget contenu = _conflitExterne
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              MaterialBanner(
                key: ClesFicheEcran.conflitExterne,
                leading: const Icon(Icons.sync_problem_outlined),
                content: Text(l10n.ficheConflitExterne),
                actions: <Widget>[
                  TextButton(
                    onPressed: () => setState(() => _conflitExterne = false),
                    child: Text(l10n.ficheGarderMaVersion),
                  ),
                  TextButton(
                    onPressed: _rechargerVersionExterne,
                    child: Text(l10n.ficheRechargerVersionExterne),
                  ),
                ],
              ),
              Expanded(child: corps),
            ],
          )
        : corps;

    return PopScope(
      // En onglet, il n'y a pas d'écran à quitter.
      canPop: widget.enOnglet || !modifiee || _abandon,
      onPopInvokedWithResult: (bool fait, Object? _) {
        if (!fait && !widget.enOnglet) unawaited(_quitter());
      },
      child: Scaffold(
        // En onglet (ordinateur) : les actions sont dans l'en-tête ; en
        // concentration, une barre minimale permet d'en sortir.
        appBar: widget.enOnglet && !_concentration
            ? null
            : AppBar(
                automaticallyImplyLeading: !widget.enOnglet,
                title: Text(_concentration ? '' : fiche.titre),
                actions: <Widget>[_etatSauvegarde(l10n, fiche), ...actions],
              ),
        body: FondUnivers(child: contenu),
      ),
    );
  }
}

/// Carte à titre en petites capitales (colonne de droite, panneaux).
///
/// L'en-tête n'est jamais tronqué : quand la place manque, la suite et
/// le complément passent à la ligne sous le titre.
class CarteSection extends StatelessWidget {
  const new({
    required this.titre,
    required this.child,
    this.suite,
    this.complement,
    this.action,
    super.key,
  });

  final String titre;
  final Widget child;

  /// Texte discret après le titre (« 12 »).
  final String? suite;

  /// Petit contrôle après le titre (sélecteur de profondeur…).
  final Widget? complement;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final StyleUnivers style = StyleUnivers.de(context);
    final String? texteSuite = suite;
    return Card(
      margin: const EdgeInsets.only(bottom: Espacements.m),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Espacements.m,
          Espacements.s + 4,
          Espacements.m,
          Espacements.m,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Wrap(
                    spacing: Espacements.s,
                    runSpacing: Espacements.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text(
                        titre,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (texteSuite != null)
                        Text(
                          texteSuite,
                          style: style.titreSection.copyWith(letterSpacing: 0),
                        ),
                      ?complement,
                    ],
                  ),
                ),
                ?action,
              ],
            ),
            const SizedBox(height: Espacements.s),
            child,
          ],
        ),
      ),
    );
  }
}

/// Carte « Graphe local » : miniature, profondeur 1 ou 2, et bouton
/// « Relier à une autre fiche » quand la fiche n'a aucun voisin.
class _CarteGrapheLocal extends StatefulWidget {
  const new({required this.id, required this.surModification});

  final String id;
  final void Function(Entite Function(Entite f) modification) surModification;

  @override
  State<_CarteGrapheLocal> createState() => _CarteGrapheLocalState();
}

class _CarteGrapheLocalState extends State<_CarteGrapheLocal> {
  int _profondeur = GrapheLocalMini.profondeurMax;

  Future<void> _relier() async {
    final RelationFiche? r = await demanderRelation(context);
    if (r == null) return;
    widget.surModification(
      (Entite f) => f.avecRelations(<RelationFiche>[...f.relations, r]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return CarteSection(
      titre: l10n.ficheGrapheLocal,
      complement: SegmentedButton<int>(
        key: ClesFicheEcran.profondeurGraphe,
        showSelectedIcon: false,
        style: const ButtonStyle(
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
        segments: <ButtonSegment<int>>[
          for (int p = 1; p <= GrapheLocalMini.profondeurMax; p++)
            ButtonSegment<int>(
              value: p,
              label: Text('$p'),
              tooltip: l10n.ficheProfondeur(p),
            ),
        ],
        selected: <int>{_profondeur},
        onSelectionChanged: (Set<int> s) =>
            setState(() => _profondeur = s.single),
      ),
      action: IconButton(
        tooltip: l10n.grapheVoirDans,
        icon: const Icon(Icons.open_in_full, size: 18),
        onPressed: () => unawaited(
          context.push(
            Uri(
              path: RouteApp.graphe.chemin,
              queryParameters: <String, String>{
                RouteApp.parametreCentre: widget.id,
              },
            ).toString(),
          ),
        ),
      ),
      child: GrapheLocalMini(
        id: widget.id,
        profondeur: _profondeur,
        surRelier: () => unawaited(_relier()),
      ),
    );
  }
}

/// Colonne de droite (grand écran) : graphe local, relations,
/// rétroliens et toiles.
class _ColonneDroite extends ConsumerWidget {
  const new({required this.fiche, required this.surModification});

  final Entite fiche;
  final void Function(Entite Function(Entite f) modification) surModification;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? id = fiche.id;
    final int retroliens =
        (ref.watch(retroliensProvider(id ?? '')).value?.length ?? 0) +
        (ref.watch(relationsEntrantesProvider(id ?? '')).value?.length ?? 0);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        0,
        Espacements.l,
        Espacements.l,
        Espacements.l,
      ),
      children: <Widget>[
        if (id != null)
          _CarteGrapheLocal(id: id, surModification: surModification),
        if (id != null && ref.watch(reperesDeFicheProvider(id)).isNotEmpty)
          CarteSection(
            titre: l10n.carteSurLesCartes,
            child: MiniCarte(ficheId: id),
          ),
        CarteSection(
          titre: l10n.relationsTitre,
          child: PanneauRelations(
            relations: fiche.relations,
            surChangement: (List<RelationFiche> r) =>
                surModification((Entite f) => f.avecRelations(r)),
          ),
        ),
        if (id != null)
          CarteSection(
            titre: l10n.retroliensTitre,
            suite: '$retroliens',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                PanneauRetroliens(id: id),
                _PresenteDansToiles(id: id),
              ],
            ),
          ),
      ],
    );
  }
}

/// Relations et rétroliens d'une fiche (onglet, petit écran).
class _Liens extends StatelessWidget {
  const new({required this.fiche, required this.surModification});

  final Entite fiche;
  final void Function(Entite Function(Entite f) modification) surModification;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? id = fiche.id;
    return ListView(
      padding: const EdgeInsets.all(Espacements.m),
      children: <Widget>[
        TitreSection(l10n.relationsTitre),
        PanneauRelations(
          relations: fiche.relations,
          surChangement: (List<RelationFiche> r) =>
              surModification((Entite f) => f.avecRelations(r)),
        ),
        if (id != null) ...<Widget>[
          TitreSection(l10n.retroliensTitre),
          PanneauRetroliens(id: id),
          _PresenteDansToiles(id: id),
          MiniCarte(ficheId: id, titre: TitreSection(l10n.carteSurLesCartes)),
        ],
      ],
    );
  }
}

/// Carte à onglets : « Histoire » (le texte), un onglet par champ long,
/// « Fiche » (les autres champs) ; l'état de la sauvegarde à droite.
///
/// Un seul contrôleur pour toute la vie de la carte : une demande
/// d'onglet ([demande]) le déplace, sans rien recréer ; chaque onglet
/// reste monté (l'éditeur garde son curseur et son historique).
class _CarteOnglets extends StatefulWidget {
  const new({required this.onglets, required this.etat, this.demande = (0, 0)});

  final List<(String, Widget)> onglets;
  final Widget etat;

  /// (onglet voulu, numéro de la demande).
  final (int, int) demande;

  @override
  State<_CarteOnglets> createState() => _CarteOngletsState();
}

class _CarteOngletsState extends State<_CarteOnglets>
    with TickerProviderStateMixin {
  late TabController _controleur = _nouveau(widget.demande.$1);

  TabController _nouveau(int initial) => TabController(
    length: widget.onglets.length,
    initialIndex: initial.clamp(0, widget.onglets.length - 1),
    vsync: this,
  );

  @override
  void didUpdateWidget(_CarteOnglets ancien) {
    super.didUpdateWidget(ancien);
    if (widget.onglets.length != _controleur.length) {
      final int i = _controleur.index;
      _controleur.dispose();
      _controleur = _nouveau(i);
    }
    if (widget.demande.$2 != ancien.demande.$2) {
      _controleur.animateTo(
        widget.demande.$1.clamp(0, widget.onglets.length - 1),
      );
    }
  }

  @override
  void dispose() {
    _controleur.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(
              left: Espacements.s,
              right: Espacements.s,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: TabBar(
                    controller: _controleur,
                    isScrollable: true,
                    dividerColor: Colors.transparent,
                    labelPadding: const EdgeInsets.symmetric(
                      horizontal: Espacements.s + 2,
                    ),
                    tabs: <Widget>[
                      for (final (String t, _) in widget.onglets) Tab(text: t),
                    ],
                  ),
                ),
                widget.etat,
              ],
            ),
          ),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          Expanded(
            child: TabBarView(
              controller: _controleur,
              // Glisser sert à sélectionner du texte, pas à changer
              // d'onglet.
              physics: const NeverScrollableScrollPhysics(),
              children: <Widget>[
                for (final (_, Widget w) in widget.onglets)
                  _GarderMonte(child: w),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Construit [child] à l'image suivante : l'ouverture d'une fiche
/// affiche d'abord l'en-tête et le texte, puis les panneaux secondaires
/// (graphe local, relations, rétroliens), ce qui coupe en deux la
/// première image (lot V3-1).
class _Differe extends StatefulWidget {
  const new({required this.child});

  final Widget child;

  @override
  State<_Differe> createState() => _DiffereState();
}

class _DiffereState extends State<_Differe> {
  bool _pret = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _pret = true);
    });
  }

  @override
  Widget build(BuildContext context) =>
      _pret ? widget.child : const SizedBox.shrink();
}

/// Garde une page d'onglet montée quand on en change.
class _GarderMonte extends StatefulWidget {
  const new({required this.child});

  final Widget child;

  @override
  State<_GarderMonte> createState() => _GarderMonteState();
}

class _GarderMonteState extends State<_GarderMonte>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// Un champ long dans son propre onglet.
class _ChampLong extends StatelessWidget {
  const new({
    required this.definition,
    required this.valeur,
    required this.surChangement,
    super.key,
  });

  final DefinitionChamp definition;
  final Object? valeur;
  final ValueChanged<Object?> surChangement;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(Espacements.m),
    children: <Widget>[
      ChampFormulaire(
        key: ClesFicheEcran.champ(definition.cle),
        definition: definition,
        valeur: valeur,
        surChangement: surChangement,
      ),
    ],
  );
}

/// Les champs courts de la fiche en cartes (« Âge 24 ans »), au-dessus
/// des onglets.
class _CartesChamps extends ConsumerWidget {
  const new({
    required this.fiche,
    required this.type,
    required this.surCompleter,
  });

  final Entite fiche;
  final TypeFiche type;
  final VoidCallback surCompleter;

  /// Nombre de cartes au plus.
  static const int maxCartes = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final CatalogueCalendriers calendriers = ref.watch(
      catalogueCalendriersProvider,
    );
    String texte(DefinitionChamp c) => PreparationPdf.enTexte(
      fiche.valeur(c.cle),
      option: c.type == TypeChamp.choix
          ? (String v) => ApparenceFiche.libelleOption(l10n, v)
          : null,
      ouiNon: (l10n.exportOui, l10n.exportNon),
      date: calendriers.formaterValeur,
    );
    final List<DefinitionChamp> courts = <DefinitionChamp>[
      for (final DefinitionChamp c in type.champs)
        if (c.type != TypeChamp.texteLong && c.cle != _EnTeteFiche.cleStatut) c,
    ];
    final List<(DefinitionChamp, String)> remplis = <(DefinitionChamp, String)>[
      for (final DefinitionChamp c in courts)
        if (texte(c) case final String t when t.isNotEmpty) (c, t),
    ];
    // Seulement les champs remplis ; sinon, une invitation à compléter.
    final List<(DefinitionChamp, String)> cartes = remplis
        .take(maxCartes)
        .toList();
    final bool aCompleter = remplis.length < courts.length;
    if (cartes.isEmpty && !aCompleter) return const SizedBox.shrink();
    final Widget completer = OutlinedButton.icon(
      key: ClesFicheEcran.completer,
      onPressed: surCompleter,
      icon: const Icon(Icons.add, size: 18),
      label: Text(l10n.ficheCompleter),
    );
    if (cartes.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: Espacements.m),
        child: Align(alignment: Alignment.centerLeft, child: completer),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: Espacements.m),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints c) {
          final int n = cartes.length + (aCompleter ? 1 : 0);
          final int parLigne = c.maxWidth >= 640 ? math.max(n, 3) : 2;
          final double largeur =
              (c.maxWidth - Espacements.s * (parLigne - 1)) / parLigne;
          return Wrap(
            spacing: Espacements.s,
            runSpacing: Espacements.s,
            children: <Widget>[
              for (final (DefinitionChamp d, String v) in cartes)
                SizedBox(
                  width: largeur,
                  child: Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Espacements.m - 2,
                        vertical: Espacements.s + 4,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            ApparenceFiche.libelleChamp(l10n, d),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            v,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color:
                                  d.type == TypeChamp.lien ||
                                      d.type == TypeChamp.listeLiens
                                  ? theme.colorScheme.primary
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (aCompleter)
                SizedBox(width: largeur, height: 62, child: completer),
            ],
          );
        },
      ),
    );
  }
}

class _Formulaire extends StatelessWidget {
  const new({
    required this.fiche,
    required this.type,
    required this.surModification,
    required this.surImporterImage,
    required this.surAjouterChamp,
    required this.cheminAbsolu,
    super.key,
  });

  final Entite fiche;
  final TypeFiche type;
  final void Function(Entite Function(Entite f) modification) surModification;
  final Future<String?> Function() surImporterImage;
  final VoidCallback surAjouterChamp;
  final String Function(String relatif) cheminAbsolu;

  static List<String> _decouper(String texte) => <String>[
    for (final String e in texte.split(','))
      if (e.trim().isNotEmpty) e.trim(),
  ];

  /// Clés affichées par une section dédiée (pas dans « Autres champs »).
  static const Set<String> _clesGerees = <String>{
    ClesFiche.id,
    ClesFiche.type,
    ClesFiche.titre,
    ClesFiche.alias,
    ClesFiche.aliasObsidian,
    ClesFiche.tags,
    ClesFiche.image,
    ClesFiche.galerie,
  };

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final String? image = fiche.image;
    final List<MapEntry<String, Object?>> autres = <MapEntry<String, Object?>>[
      for (final MapEntry<String, Object?> e in fiche.donnees.entries)
        if (!_clesGerees.contains(e.key) && type.champ(e.key) == null) e,
    ];

    return ListView(
      padding: const EdgeInsets.all(Espacements.m),
      children: <Widget>[
        for (final DefinitionChamp c in type.champs)
          if (c.type != TypeChamp.texteLong)
            Padding(
              padding: const EdgeInsets.only(bottom: Espacements.m),
              child: ChampFormulaire(
                key: ClesFicheEcran.champ(c.cle),
                definition: c,
                valeur: fiche.valeur(c.cle),
                surChangement: (Object? v) =>
                    surModification((Entite f) => f.avecValeur(c.cle, v)),
              ),
            ),
        // Champs personnalisés : Mode Avancé seulement.
        if (PorteeModeInterface.avance(context))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: surAjouterChamp,
              icon: const Icon(Icons.add),
              label: Text(l10n.ficheAjouterChamp),
            ),
          ),
        if (autres.isNotEmpty) ...<Widget>[
          TitreSection(l10n.ficheAutresChamps),
          for (final MapEntry<String, Object?> e in autres)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Espacements.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    e.key,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  SelectableText('${e.value}'),
                ],
              ),
            ),
        ],
        const SizedBox(height: Espacements.m),
        TextFormField(
          key: ClesFicheEcran.tags,
          initialValue: fiche.tags.join(', '),
          decoration: InputDecoration(
            labelText: l10n.ficheTags,
            hintText: l10n.ficheTagsAide,
            prefixIcon: const Icon(Icons.sell_outlined),
          ),
          onChanged: (String v) =>
              surModification((Entite f) => f.avecTags(_decouper(v))),
        ),
        TitreSection(l10n.ficheImage),
        SectionImagePrincipale(
          cheminAbsolu: image == null ? null : cheminAbsolu(image),
          surChoisir: () async {
            final String? m = await surImporterImage();
            if (m != null) surModification((Entite f) => f.avecImage(m));
          },
          surRetirer: () => surModification((Entite f) => f.avecImage(null)),
        ),
        TitreSection(l10n.ficheGalerie),
        GalerieFiche(
          cheminsAbsolus: <String>[
            for (final String g in fiche.galerie) cheminAbsolu(g),
          ],
          surAjouter: () async {
            final String? m = await surImporterImage();
            if (m != null) {
              surModification(
                (Entite f) => f.avecGalerie(<String>[...f.galerie, m]),
              );
            }
          },
          surRetirer: (int i) => surModification(
            (Entite f) => f.avecGalerie(<String>[...f.galerie]..removeAt(i)),
          ),
        ),
      ],
    );
  }
}

/// En-tête d'une fiche : bannière à motif de la couleur du type,
/// médaillon (image ou initiales), pastilles (type, statut, tags), grand
/// titre et alias ; les actions à droite (en onglet).
class _EnTeteFiche extends StatelessWidget {
  const new({
    required this.fiche,
    required this.type,
    required this.imageAbsolue,
    required this.surModification,
    this.actions,
  });

  /// Champ montré en pastille dans l'en-tête plutôt qu'en carte.
  static const String cleStatut = 'statut';

  final Entite fiche;
  final TypeFiche type;
  final String? imageAbsolue;
  final void Function(Entite Function(Entite f) modification) surModification;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final StyleUnivers style = StyleUnivers.de(context);
    final PaletteUnivers p = style.palette;
    final Color couleur = ApparenceFiche.couleur(context, type);
    final String? image = imageAbsolue;
    final bool etroit = MediaQuery.sizeOf(context).width < 600;
    final double taille = etroit ? 64 : 76;
    final Object? statut = fiche.valeur(cleStatut);
    const InputDecoration sansCadre = InputDecoration(
      filled: false,
      isDense: true,
      contentPadding: EdgeInsets.symmetric(vertical: 2),
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
    );

    Widget pastille(String texte, Color c, {bool pleine = true}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: pleine ? c.withValues(alpha: 0.16) : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.withValues(alpha: pleine ? 0.35 : 0.5)),
      ),
      child: Text(
        texte,
        style: theme.textTheme.labelSmall?.copyWith(
          color: pleine ? Color.lerp(c, p.texte, 0.15) : p.texteDiscret,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    final Widget medaillon = image != null
        ? Container(
            width: taille,
            height: taille,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(taille * 0.24),
              border: Border.all(color: p.surfaceBasse, width: 3),
              image: DecorationImage(
                image: FileImage(File(image)),
                fit: BoxFit.cover,
              ),
            ),
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(taille * 0.24 + 3),
              border: Border.all(color: p.surfaceBasse, width: 3),
            ),
            child: Medaillon(
              couleur: couleur,
              texte: fiche.titre,
              taille: taille,
            ),
          );

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            height: etroit ? 56 : 72,
            child: CustomPaint(
              painter: _PeintreBanniere(couleur: couleur, fond: p.surfaceBasse),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Espacements.l,
              0,
              Espacements.m,
              Espacements.m,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Transform.translate(
                  offset: Offset(0, -taille * 0.42),
                  child: medaillon,
                ),
                const SizedBox(width: Espacements.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const SizedBox(height: Espacements.s + 2),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: <Widget>[
                          pastille(
                            ApparenceFiche.libelleType(l10n, type),
                            couleur,
                          ),
                          if (statut is String && statut.trim().isNotEmpty)
                            pastille(
                              ApparenceFiche.libelleOption(l10n, statut.trim()),
                              switch (statut.trim()) {
                                'mort' => theme.colorScheme.error,
                                'inconnu' => p.texteDiscret,
                                _ => const Color(0xFF4CC38A),
                              },
                            ),
                          for (final String t in fiche.tags.take(3))
                            pastille('#$t', p.trait, pleine: false),
                        ],
                      ),
                      const SizedBox(height: Espacements.xs),
                      TextFormField(
                        key: ClesFicheEcran.titre,
                        initialValue: fiche.titre,
                        style: style.titreFiche.copyWith(
                          fontSize: etroit ? 24 : 30,
                        ),
                        maxLines: null,
                        decoration: sansCadre.copyWith(
                          hintText: l10n.ficheTitre,
                        ),
                        onChanged: (String v) =>
                            surModification((Entite f) => f.avecTitre(v)),
                      ),
                      TextFormField(
                        key: ClesFicheEcran.alias,
                        initialValue: fiche.alias.join(', '),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        decoration: sansCadre.copyWith(
                          // Indice gris, seulement quand le champ est vide.
                          hintText: l10n.ficheAliasIndice,
                          prefixIcon: Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Icon(
                              Icons.format_quote,
                              size: 16,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          prefixIconConstraints: const BoxConstraints(),
                        ),
                        onChanged: (String v) => surModification(
                          (Entite f) => f.avecAlias(_Formulaire._decouper(v)),
                        ),
                      ),
                    ],
                  ),
                ),
                if (actions case final List<Widget> a)
                  Padding(
                    padding: const EdgeInsets.only(top: Espacements.s),
                    child: Row(mainAxisSize: MainAxisSize.min, children: a),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bannière d'en-tête : un tissage en diagonale de la couleur du type,
/// qui s'efface vers la droite.
class _PeintreBanniere extends CustomPainter {
  new({required this.couleur, required this.fond});

  final Color couleur;
  final Color fond;

  @override
  void paint(Canvas canvas, Size taille) {
    final Rect r = Offset.zero & taille;
    canvas.drawRect(
      r,
      Paint()
        ..shader = LinearGradient(
          colors: <Color>[
            Color.alphaBlend(couleur.withValues(alpha: 0.38), fond),
            Color.alphaBlend(couleur.withValues(alpha: 0.12), fond),
          ],
        ).createShader(r),
    );
    final Paint trait = Paint()
      ..color = couleur.withValues(alpha: 0.22)
      ..strokeWidth = 5;
    const double pas = 14;
    canvas
      ..save()
      ..clipRect(r);
    for (double x = -taille.height; x < taille.width; x += pas) {
      canvas
        ..drawLine(
          Offset(x, taille.height),
          Offset(x + taille.height, 0),
          trait,
        )
        ..drawLine(
          Offset(x, 0),
          Offset(x + taille.height, taille.height),
          trait..color = couleur.withValues(alpha: 0.12),
        );
      trait.color = couleur.withValues(alpha: 0.22);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PeintreBanniere old) =>
      old.couleur != couleur || old.fond != fond;
}

/// Toiles où figure la fiche (rétroliens des toiles).
class _PresenteDansToiles extends ConsumerWidget {
  const new({required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<ResumeToile> toiles =
        ref.watch(toilesDeFicheProvider(id)).value ?? const <ResumeToile>[];
    if (toiles.isEmpty) return const SizedBox.shrink();
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Column(
      key: ClesFicheEcran.toiles,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TitreSection(l10n.toilesPresenteDans),
        for (final ResumeToile t in toiles)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.dashboard_outlined),
            title: Text(t.titre),
            subtitle: Text(t.chemin),
            onTap: () => ActionsToiles.ouvrir(context, t.chemin),
          ),
      ],
    );
  }
}
