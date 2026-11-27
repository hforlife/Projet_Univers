import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/domain/config_coffre.dart';
import 'package:projet_univers/features/coffres/domain/structure_coffre.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';
import 'package:projet_univers/features/entites/presentation/dialogues_fiche.dart';
import 'package:projet_univers/features/entites/presentation/widgets/champ_formulaire.dart';
import 'package:projet_univers/features/entites/presentation/widgets/images_fiche.dart';
import 'package:projet_univers/features/entites/presentation/widgets/panneau_questions.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesFicheEcran {
  static const Key titre = Key('fiche.titre');
  static const Key alias = Key('fiche.alias');
  static const Key tags = Key('fiche.tags');
  static const Key corps = Key('fiche.corps');
  static const Key enregistrer = Key('fiche.enregistrer');
  static Key champ(String cle) => Key('fiche.champ.$cle');
}

/// Édition d'une fiche : formulaire généré depuis le schéma de son type.
class FicheScreen extends ConsumerStatefulWidget {
  const new({required this.chemin, super.key});

  /// Chemin de la fiche, relatif au coffre.
  final String chemin;

  @override
  ConsumerState<FicheScreen> createState() => _FicheScreenState();
}

class _FicheScreenState extends ConsumerState<FicheScreen> {
  Entite? _fiche;
  Failure? _erreur;
  bool _enregistrement = false;

  /// L'utilisateur a choisi de quitter sans enregistrer.
  bool _abandon = false;

  /// Change à chaque rechargement : recrée les champs de saisie.
  int _generation = 0;

  EntiteService? get _service => ref.read(entiteServiceProvider);

  @override
  void initState() {
    super.initState();
    unawaited(_charger());
  }

  Future<void> _charger() async {
    final EntiteService? service = _service;
    if (service == null) return;
    final Result<Entite> r = await service.lire(widget.chemin);
    if (!mounted) return;
    setState(() {
      _fiche = r.valeurOuNull;
      _erreur = r.failureOuNull;
      _generation++;
    });
  }

  void _modifier(Entite Function(Entite f) modification) {
    final Entite? f = _fiche;
    if (f != null) setState(() => _fiche = modification(f));
  }

  Future<bool> _enregistrer() async {
    final Entite? f = _fiche;
    final EntiteService? service = _service;
    if (f == null || service == null) return false;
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
        setState(() => _fiche = valeur);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.ficheEnregistree)));
        return true;
      case Echec<Entite>(:final Failure failure):
        afficherEchec(context, failure);
        return false;
    }
  }

  Future<void> _quitterSiConfirme() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool quitter = await DialoguesFiche.confirmer(
      context,
      titre: l10n.ficheModificationsNonEnregistrees,
      message: l10n.ficheQuitterSansEnregistrer,
      action: l10n.ficheAbandonner,
    );
    if (quitter && mounted) {
      setState(() => _abandon = true);
      context.pop();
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
    final Result<void> r = await service.supprimer(f);
    if (!mounted) return;
    switch (r) {
      case Succes<void>():
        setState(() => _abandon = true);
        context.pop();
      case Echec<void>(:final Failure failure):
        afficherEchec(context, failure);
    }
  }

  Future<void> _deplacer(RegistreTypes registre) async {
    final Entite? f = _fiche;
    final EntiteService? service = _service;
    if (f == null || service == null) return;
    final List<String> dossiers = <String>{
      ...StructureCoffre.dossiersStandard.where(
        (String d) => d != StructureCoffre.dossierMedias,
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
        // Les modifications en cours sont reportées sur la fiche déplacée.
        setState(
          () => _fiche = Entite(
            donnees: f.donnees,
            corps: f.corps,
            chemin: valeur.chemin,
            source: valeur.source,
          ),
        );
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

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final RegistreTypes registre = ref.watch(registreTypesProvider);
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

    return PopScope(
      canPop: !modifiee || _abandon,
      onPopInvokedWithResult: (bool fait, Object? _) {
        if (!fait) unawaited(_quitterSiConfirme());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(fiche.titre),
          actions: <Widget>[
            IconButton(
              key: ClesFicheEcran.enregistrer,
              tooltip: l10n.ficheEnregistrer,
              icon: _enregistrement
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(modifiee ? Icons.save : Icons.save_outlined),
              onPressed: modifiee && !_enregistrement ? _enregistrer : null,
            ),
            PopupMenuButton<VoidCallback>(
              onSelected: (VoidCallback action) => action(),
              itemBuilder: (BuildContext context) =>
                  <PopupMenuEntry<VoidCallback>>[
                    PopupMenuItem<VoidCallback>(
                      value: () => _deplacer(registre),
                      child: Text(l10n.ficheDeplacer),
                    ),
                    PopupMenuItem<VoidCallback>(
                      value: _supprimer,
                      child: Text(l10n.ficheSupprimer),
                    ),
                  ],
            ),
          ],
        ),
        body: _Formulaire(
          key: ValueKey<int>(_generation),
          fiche: fiche,
          type: type,
          surModification: _modifier,
          surImporterImage: _importerImage,
          surAjouterChamp: () => _ajouterChamp(type),
          cheminAbsolu: (String relatif) =>
              _service?.depot.absolu(relatif) ?? relatif,
        ),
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

    Widget titreSection(String texte) => Padding(
      padding: const EdgeInsets.only(top: Espacements.l, bottom: Espacements.s),
      child: Text(texte, style: theme.textTheme.titleMedium),
    );

    return ListView(
      padding: const EdgeInsets.all(Espacements.l),
      children: <Widget>[
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Largeurs.contenuMax),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Chip(
                    avatar: Icon(
                      ApparenceFiche.icone(type),
                      color: ApparenceFiche.couleur(context, type),
                    ),
                    label: Text(ApparenceFiche.libelleType(l10n, type)),
                  ),
                ),
                const SizedBox(height: Espacements.m),
                SectionImagePrincipale(
                  cheminAbsolu: image == null ? null : cheminAbsolu(image),
                  surChoisir: () async {
                    final String? m = await surImporterImage();
                    if (m != null) {
                      surModification((Entite f) => f.avecImage(m));
                    }
                  },
                  surRetirer: () =>
                      surModification((Entite f) => f.avecImage(null)),
                ),
                const SizedBox(height: Espacements.m),
                TextFormField(
                  key: ClesFicheEcran.titre,
                  initialValue: fiche.titre,
                  style: theme.textTheme.titleLarge,
                  decoration: InputDecoration(labelText: l10n.ficheTitre),
                  onChanged: (String v) =>
                      surModification((Entite f) => f.avecTitre(v)),
                ),
                const SizedBox(height: Espacements.m),
                TextFormField(
                  key: ClesFicheEcran.alias,
                  initialValue: fiche.alias.join(', '),
                  decoration: InputDecoration(
                    labelText: l10n.ficheAlias,
                    helperText: l10n.ficheAliasAide,
                  ),
                  onChanged: (String v) =>
                      surModification((Entite f) => f.avecAlias(_decouper(v))),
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
                  for (final MapEntry<String, Object?> e in autres)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(e.key),
                      subtitle: SelectableText('${e.value}'),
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
                titreSection(l10n.ficheTexte),
                TextFormField(
                  key: ClesFicheEcran.corps,
                  initialValue: fiche.corps,
                  minLines: 8,
                  maxLines: null,
                  keyboardType: TextInputType.multiline,
                  decoration: InputDecoration(
                    helperText: l10n.ficheTexteAide,
                    alignLabelWithHint: true,
                  ),
                  onChanged: (String v) =>
                      surModification((Entite f) => f.avecCorps(v)),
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
              ],
            ),
          ),
        ),
      ],
    );
  }
}
