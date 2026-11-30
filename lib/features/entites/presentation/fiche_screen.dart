import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/core/widgets/decor_univers.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/application/surveillance_coffre.dart';
import 'package:projet_univers/features/coffres/domain/config_coffre.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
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
import 'package:projet_univers/features/entites/presentation/widgets/champ_formulaire.dart';
import 'package:projet_univers/features/entites/presentation/widgets/images_fiche.dart';
import 'package:projet_univers/features/entites/presentation/widgets/panneau_questions.dart';
import 'package:projet_univers/features/entites/presentation/widgets/panneaux_liens.dart';
import 'package:projet_univers/features/espace/application/onglets_controleur.dart';
import 'package:projet_univers/features/export/presentation/actions_export.dart';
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
  static const Key toiles = Key('fiche.toiles');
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

  /// Largeur à partir de laquelle formulaire et éditeur sont côte à côte.
  static const double largeurDeuxColonnes = 1100;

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
    unawaited(_charger());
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
    // Sauvegarde automatique 2 s après la dernière modification.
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
    final bool ok = await DialoguesFiche.confirmer(
      context,
      titre: l10n.ficheSupprimer,
      message: l10n.ficheSupprimerConfirmation,
      action: l10n.ficheSupprimer,
    );
    if (!ok || !mounted) return;
    _minuteur?.cancel();
    final Result<void> r = await service.supprimer(f);
    if (!mounted) return;
    switch (r) {
      case Succes<void>():
        setState(() => _abandon = true);
        _fermerEcran();
      case Echec<void>(:final Failure failure):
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
    return Tooltip(
      message: texte,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Espacements.s),
        child: Icon(icone, key: const Key('fiche.etat')),
      ),
    );
  }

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
    final List<NomFiche> noms =
        ref.watch(nomsFichesProvider).value ?? const <NomFiche>[];
    final Entite? fiche = _fiche;
    final Failure? erreur = _erreur;

    if (fiche == null) {
      return Scaffold(
        appBar: AppBar(),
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

    Widget editeur(DispositionEditeur disposition) => EditeurMarkdown(
      key: _cleEditeur,
      texteInitial: fiche.corps,
      noms: noms,
      existe: existe,
      surLien: (String nom) => unawaited(_ouvrirLien(nom)),
      disposition: disposition,
      surChangement: (String v) => _modifier((Entite f) => f.avecCorps(v)),
    );

    Widget formulaire({required bool avecLiens}) => _Formulaire(
      key: ValueKey<int>(_generation),
      fiche: fiche,
      type: type,
      avecLiens: avecLiens,
      surModification: _modifier,
      surImporterImage: _importerImage,
      surAjouterChamp: () => _ajouterChamp(type),
      cheminAbsolu: (String relatif) =>
          _service?.depot.absolu(relatif) ?? relatif,
    );

    final List<Widget> actions = <Widget>[
      _etatSauvegarde(l10n, fiche),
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
              if (c.maxWidth >= largeurDeuxColonnes) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    SizedBox(width: 440, child: formulaire(avecLiens: true)),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: editeur(
                        c.maxWidth - 440 >= EditeurMarkdown.largeurCoteACote
                            ? DispositionEditeur.coteACote
                            : DispositionEditeur.onglets,
                      ),
                    ),
                  ],
                );
              }
              return DefaultTabController(
                length: 3,
                child: Column(
                  children: <Widget>[
                    TabBar(
                      tabs: <Widget>[
                        Tab(text: l10n.ficheTexte),
                        Tab(text: l10n.ficheChamps),
                        Tab(text: l10n.relationsTitre),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        // Glisser sert à sélectionner du texte, pas à
                        // changer d'onglet.
                        physics: const NeverScrollableScrollPhysics(),
                        children: <Widget>[
                          editeur(DispositionEditeur.onglets),
                          formulaire(avecLiens: false),
                          _Liens(fiche: fiche, surModification: _modifier),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          );

    return PopScope(
      // En onglet, il n'y a pas d'écran à quitter.
      canPop: widget.enOnglet || !modifiee || _abandon,
      onPopInvokedWithResult: (bool fait, Object? _) {
        if (!fait && !widget.enOnglet) unawaited(_quitter());
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: !widget.enOnglet,
          title: Text(_concentration ? '' : fiche.titre),
          actions: actions,
        ),
        body: FondUnivers(
          intensite: 0.5,
          child: _conflitExterne
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    MaterialBanner(
                      key: ClesFicheEcran.conflitExterne,
                      leading: const Icon(Icons.sync_problem_outlined),
                      content: Text(l10n.ficheConflitExterne),
                      actions: <Widget>[
                        TextButton(
                          onPressed: () =>
                              setState(() => _conflitExterne = false),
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
              : corps,
        ),
      ),
    );
  }
}

/// Relations et rétroliens d'une fiche.
class _Liens extends StatelessWidget {
  const new({required this.fiche, required this.surModification});

  final Entite fiche;
  final void Function(Entite Function(Entite f) modification) surModification;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final String? id = fiche.id;
    return ListView(
      padding: const EdgeInsets.all(Espacements.l),
      children: <Widget>[
        _SectionLiens(
          fiche: fiche,
          surModification: surModification,
          titre: theme.textTheme.titleMedium,
          l10n: l10n,
          id: id,
        ),
      ],
    );
  }
}

class _SectionLiens extends StatelessWidget {
  const new({
    required this.fiche,
    required this.surModification,
    required this.titre,
    required this.l10n,
    required this.id,
  });

  final Entite fiche;
  final void Function(Entite Function(Entite f) modification) surModification;
  final TextStyle? titre;
  final AppLocalizations l10n;
  final String? id;

  @override
  Widget build(BuildContext context) {
    final String? identifiant = id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TitreSection(l10n.relationsTitre),
        PanneauRelations(
          relations: fiche.relations,
          surChangement: (List<RelationFiche> r) =>
              surModification((Entite f) => f.avecRelations(r)),
        ),
        if (identifiant != null) ...<Widget>[
          TitreSection(l10n.retroliensTitre),
          PanneauRetroliens(id: identifiant),
          _PresenteDansToiles(id: identifiant),
        ],
      ],
    );
  }
}

class _Formulaire extends StatelessWidget {
  const new({
    required this.fiche,
    required this.type,
    required this.avecLiens,
    required this.surModification,
    required this.surImporterImage,
    required this.surAjouterChamp,
    required this.cheminAbsolu,
    super.key,
  });

  final Entite fiche;
  final TypeFiche type;

  /// Relations et rétroliens affichés sous le formulaire (grand écran).
  final bool avecLiens;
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

    Widget titreSection(String texte) => TitreSection(texte);

    return ListView(
      padding: const EdgeInsets.all(Espacements.l),
      children: <Widget>[
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Largeurs.contenuMax),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _EnTeteFiche(
                  fiche: fiche,
                  type: type,
                  imageAbsolue: image == null ? null : cheminAbsolu(image),
                  surModification: surModification,
                  surImporterImage: surImporterImage,
                ),
                const SizedBox(height: Espacements.m),
                PanneauQuestions(type: type),
                titreSection(l10n.ficheChamps),
                for (final DefinitionChamp c in type.champs)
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
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: surAjouterChamp,
                    icon: const Icon(Icons.add),
                    label: Text(l10n.ficheAjouterChamp),
                  ),
                ),
                if (autres.isNotEmpty) ...<Widget>[
                  titreSection(l10n.ficheAutresChamps),
                  CarteBordee(
                    couleur: theme.colorScheme.outline,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        for (final MapEntry<String, Object?> e in autres)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: Espacements.xs,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  e.key,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                                SelectableText('${e.value}'),
                              ],
                            ),
                          ),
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
                    helperText: l10n.ficheTagsAide,
                    prefixIcon: const Icon(Icons.sell_outlined),
                  ),
                  onChanged: (String v) =>
                      surModification((Entite f) => f.avecTags(_decouper(v))),
                ),
                titreSection(l10n.ficheGalerie),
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
                    (Entite f) =>
                        f.avecGalerie(<String>[...f.galerie]..removeAt(i)),
                  ),
                ),
                if (avecLiens) ...<Widget>[
                  const SizedBox(height: Espacements.l),
                  _SectionLiens(
                    fiche: fiche,
                    surModification: surModification,
                    titre: theme.textTheme.titleMedium,
                    l10n: l10n,
                    id: fiche.id,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// En-tête d'une fiche, façon codex : médaillon (ou image), type en
/// capitales gravées, grand titre, alias en italique ; liseré de la
/// couleur du type.
class _EnTeteFiche extends StatelessWidget {
  const new({
    required this.fiche,
    required this.type,
    required this.imageAbsolue,
    required this.surModification,
    required this.surImporterImage,
  });

  final Entite fiche;
  final TypeFiche type;
  final String? imageAbsolue;
  final void Function(Entite Function(Entite f) modification) surModification;
  final Future<String?> Function() surImporterImage;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final StyleUnivers style = StyleUnivers.de(context);
    final Color couleur = ApparenceFiche.couleur(context, type);
    final String? image = imageAbsolue;
    const InputDecoration sansCadre = InputDecoration(
      filled: false,
      isDense: true,
      contentPadding: EdgeInsets.symmetric(vertical: Espacements.xs),
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
    );

    return CarteBordee(
      couleur: couleur,
      padding: const EdgeInsets.all(Espacements.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (image != null)
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: style.palette.or, width: 3),
                    image: DecorationImage(
                      image: FileImage(File(image)),
                      fit: BoxFit.cover,
                    ),
                  ),
                )
              else
                Medaillon(
                  couleur: couleur,
                  icone: ApparenceFiche.icone(type),
                  taille: 84,
                ),
              const SizedBox(width: Espacements.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      ApparenceFiche.libelleType(l10n, type),
                      style: style.titreSection.copyWith(color: couleur),
                    ),
                    TextFormField(
                      key: ClesFicheEcran.titre,
                      initialValue: fiche.titre,
                      style: style.titreFiche.copyWith(fontSize: 32),
                      maxLines: null,
                      decoration: sansCadre.copyWith(hintText: l10n.ficheTitre),
                      onChanged: (String v) =>
                          surModification((Entite f) => f.avecTitre(v)),
                    ),
                    TextFormField(
                      key: ClesFicheEcran.alias,
                      initialValue: fiche.alias.join(', '),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontFamily: Polices.titres,
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.w400,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      decoration: sansCadre.copyWith(
                        hintText: l10n.ficheAlias,
                        helperText: l10n.ficheAliasAide,
                      ),
                      onChanged: (String v) => surModification(
                        (Entite f) => f.avecAlias(_Formulaire._decouper(v)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Espacements.m),
          const Center(child: Ornement()),
          const SizedBox(height: Espacements.s),
          SectionImagePrincipale(
            cheminAbsolu: image,
            surChoisir: () async {
              final String? m = await surImporterImage();
              if (m != null) {
                surModification((Entite f) => f.avecImage(m));
              }
            },
            surRetirer: () => surModification((Entite f) => f.avecImage(null)),
          ),
        ],
      ),
    );
  }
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
