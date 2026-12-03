import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/coffres/data/plateforme_coffres.dart';
import 'package:projet_univers/features/coffres/domain/genre_univers.dart';
import 'package:projet_univers/features/coffres/domain/modele_depart.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/espace/application/onglets_controleur.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';

/// Clés des champs, pour les tests.
abstract final class ClesAssistant {
  static const Key nom = Key('assistant.nom');
  static const Key description = Key('assistant.description');
  static const Key options = Key('assistant.options');
  static const Key suivant = Key('assistant.suivant');
  static const Key retour = Key('assistant.retour');
  static const Key personnage = Key('assistant.personnage');
  static const Key creer = Key('assistant.creer');
  static Key genre(GenreUnivers g) => Key('assistant.genre.${g.code}');
}

/// Étapes de l'assistant.
enum EtapeAssistant { nom, genre, personnage }

/// « Créer mon univers » en trois étapes : le nom, le genre, puis le
/// premier personnage (facultatif), dont la fiche s'ouvre aussitôt.
///
/// Description, modèle de départ, couverture et emplacement restent
/// accessibles sous « Plus d'options » (dépliées en Mode Avancé).
class AssistantCreationScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<AssistantCreationScreen> createState() =>
      _AssistantCreationScreenState();
}

class _AssistantCreationScreenState
    extends ConsumerState<AssistantCreationScreen> {
  final GlobalKey<FormState> _formulaireNom = GlobalKey<FormState>();
  final TextEditingController _nom = TextEditingController();
  final TextEditingController _description = TextEditingController();
  final TextEditingController _personnage = TextEditingController();

  EtapeAssistant _etape = EtapeAssistant.nom;
  GenreUnivers? _genre;
  ModeleDepart _modele = ModeleDepart.monUnivers;
  String? _couverture;
  String? _dossierParent;
  bool _enCours = false;

  @override
  void initState() {
    super.initState();
    _nom.addListener(() => setState(() {}));
    unawaited(_chargerDossierParDefaut());
  }

  @override
  void dispose() {
    _nom.dispose();
    _description.dispose();
    _personnage.dispose();
    super.dispose();
  }

  PlateformeCoffres get _plateforme => ref.read(plateformeCoffresProvider);

  Future<void> _chargerDossierParDefaut() async {
    final String dossier = await _plateforme.dossierCoffresParDefaut();
    if (mounted) setState(() => _dossierParent ??= dossier);
  }

  Future<void> _changerDossier() async {
    final String? dossier = await _plateforme.choisirDossier(
      dossierInitial: _dossierParent,
    );
    if (dossier != null && mounted) setState(() => _dossierParent = dossier);
  }

  Future<void> _choisirImage() async {
    final String? image = await _plateforme.choisirImage();
    if (image != null && mounted) setState(() => _couverture = image);
  }

  void _suivant() {
    switch (_etape) {
      case EtapeAssistant.nom:
        if (!(_formulaireNom.currentState?.validate() ?? false)) return;
        setState(() => _etape = EtapeAssistant.genre);
      case EtapeAssistant.genre:
        setState(() => _etape = EtapeAssistant.personnage);
      case EtapeAssistant.personnage:
        unawaited(_creer());
    }
  }

  void _retour() => setState(
    () => _etape = EtapeAssistant.values[math.max(0, _etape.index - 1)],
  );

  Future<void> _creer() async {
    final String? parent = _dossierParent;
    if (parent == null) return;
    setState(() => _enCours = true);
    final Result<CoffreOuvert> r = await ref
        .read(coffreOuvertControleurProvider.notifier)
        .creer((
          dossierParent: parent,
          nom: _nom.text,
          description: _description.text,
          modele: _modele,
          imageCouverture: _couverture,
          genre: _genre,
        ));
    if (!mounted) return;
    switch (r) {
      case Succes<CoffreOuvert>():
        final String? fiche = await _creerPersonnage();
        if (!mounted) return;
        _allerDansLUnivers(fiche);
      case Echec<CoffreOuvert>(:final failure):
        // Le nom pose problème (dossier existant) : on y revient.
        setState(() {
          _enCours = false;
          _etape = EtapeAssistant.nom;
        });
        afficherEchec(context, failure);
    }
  }

  /// Crée la fiche du premier personnage ; son chemin, ou `null` (pas
  /// de nom, ou échec signalé).
  Future<String?> _creerPersonnage() async {
    final String nom = _personnage.text.trim();
    if (nom.isEmpty) return null;
    final EntiteService? service = ref.read(entiteServiceProvider);
    final TypeFiche? type = ref.read(registreTypesProvider).type('personnage');
    if (service == null || type == null) return null;
    final Result<Entite> r = await service.creer(type: type, titre: nom);
    if (!mounted) return null;
    switch (r) {
      case Succes<Entite>(:final Entite valeur):
        return valeur.chemin;
      case Echec<Entite>():
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context).assistantPersonnageEchec,
            ),
          ),
        );
        return null;
    }
  }

  /// Ouvre l'espace de l'univers, avec la fiche du personnage s'il y en a
  /// une (onglet sur grand écran, écran posé dessus sinon).
  void _allerDansLUnivers(String? fiche) {
    final GoRouter routeur = GoRouter.of(context);
    final bool large =
        MediaQuery.sizeOf(context).width >= ActionsFiches.largeurOnglets;
    if (fiche != null && large) {
      ref.read(ongletsProvider.notifier).ouvrir(fiche);
    }
    routeur.go(RouteApp.espace.chemin);
    if (fiche != null && !large) {
      unawaited(
        routeur.push(
          Uri(
            path: RouteApp.fiche.chemin,
            queryParameters: <String, String>{RouteApp.parametreChemin: fiche},
          ).toString(),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final String mode = PorteeModeInterface.code(context);
    final bool derniere = _etape == EtapeAssistant.personnage;

    final Widget contenu = switch (_etape) {
      EtapeAssistant.nom => _etapeNom(l10n, theme, mode),
      EtapeAssistant.genre => _etapeGenre(l10n, theme),
      EtapeAssistant.personnage => _etapePersonnage(l10n, theme),
    };

    return Scaffold(
      appBar: AppBar(title: Text(l10n.creationTitre(mode))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Espacements.l),
          children: <Widget>[
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: Largeurs.contenuMax,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      l10n.assistantEtape(
                        _etape.index + 1,
                        EtapeAssistant.values.length,
                      ),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: Espacements.s),
                    LinearProgressIndicator(
                      value: (_etape.index + 1) / EtapeAssistant.values.length,
                      borderRadius: BorderRadius.circular(Rayons.petit),
                    ),
                    const SizedBox(height: Espacements.l),
                    contenu,
                    const SizedBox(height: Espacements.xl),
                    Row(
                      children: <Widget>[
                        if (_etape != EtapeAssistant.nom)
                          TextButton.icon(
                            key: ClesAssistant.retour,
                            onPressed: _enCours ? null : _retour,
                            icon: const Icon(Icons.arrow_back),
                            label: Text(l10n.assistantRetour),
                          ),
                        const Spacer(),
                        FilledButton.icon(
                          key: derniere
                              ? ClesAssistant.creer
                              : ClesAssistant.suivant,
                          onPressed: _enCours || _dossierParent == null
                              ? null
                              : _suivant,
                          icon: _enCours
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  derniere ? Icons.check : Icons.arrow_forward,
                                ),
                          label: Text(
                            derniere
                                ? l10n.creationCreer(mode)
                                : l10n.assistantSuivant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _titre(ThemeData theme, String titre, String aide) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Text(titre, style: theme.textTheme.headlineSmall),
      const SizedBox(height: Espacements.xs),
      Text(
        aide,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: Espacements.l),
    ],
  );

  /// Étape 1 : le nom (et, repliées, les autres options).
  Widget _etapeNom(AppLocalizations l10n, ThemeData theme, String mode) {
    final String? parent = _dossierParent;
    final String nomDossier = CoffreRepository.nomDeDossier(_nom.text);
    final String? couverture = _couverture;
    return Form(
      key: _formulaireNom,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _titre(theme, l10n.assistantNomTitre, l10n.assistantNomAide),
          TextFormField(
            key: ClesAssistant.nom,
            controller: _nom,
            autofocus: true,
            textInputAction: TextInputAction.next,
            onFieldSubmitted: (_) => _suivant(),
            decoration: InputDecoration(
              labelText: l10n.creationNom,
              hintText: l10n.assistantNomIndice,
            ),
            validator: (String? v) =>
                CoffreRepository.nomDeDossier(v ?? '').isEmpty
                ? l10n.creationNomVide
                : null,
          ),
          const SizedBox(height: Espacements.m),
          ExpansionTile(
            key: ClesAssistant.options,
            initiallyExpanded: PorteeModeInterface.avance(context),
            tilePadding: EdgeInsets.zero,
            childrenPadding: EdgeInsets.zero,
            title: Text(l10n.assistantPlusOptions),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextFormField(
                key: ClesAssistant.description,
                controller: _description,
                minLines: 2,
                maxLines: 5,
                decoration: InputDecoration(
                  labelText: l10n.creationDescription,
                ),
              ),
              const SizedBox(height: Espacements.l),
              Text(l10n.creationModele, style: theme.textTheme.titleMedium),
              RadioGroup<ModeleDepart>(
                groupValue: _modele,
                onChanged: (ModeleDepart? m) {
                  if (m != null) setState(() => _modele = m);
                },
                child: Column(
                  children: <Widget>[
                    for (final ModeleDepart m in ModeleDepart.values)
                      RadioListTile<ModeleDepart>(
                        value: m,
                        contentPadding: EdgeInsets.zero,
                        title: Text(_titreModele(l10n, m)),
                        subtitle: Text(_detailModele(l10n, m)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: Espacements.l),
              Text(l10n.creationCouverture, style: theme.textTheme.titleMedium),
              const SizedBox(height: Espacements.s),
              if (couverture != null) ...<Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(Rayons.moyen),
                  child: Image.file(
                    File(couverture),
                    height: 160,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: Espacements.s),
              ],
              Wrap(
                spacing: Espacements.s,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: _enCours ? null : _choisirImage,
                    icon: const Icon(Icons.image_outlined),
                    label: Text(l10n.creationChoisirImage),
                  ),
                  if (couverture != null)
                    TextButton(
                      onPressed: _enCours
                          ? null
                          : () => setState(() => _couverture = null),
                      child: Text(l10n.creationRetirerImage),
                    ),
                ],
              ),
              // Sur Android, l'emplacement est imposé (dossier de l'appli) :
              // inutile d'en parler.
              if (!_plateforme.coffresDansDossierAppli) ...<Widget>[
                const SizedBox(height: Espacements.l),
                Text(
                  l10n.creationEmplacement,
                  style: theme.textTheme.titleMedium,
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.folder_outlined),
                  title: Text(parent ?? '…'),
                  trailing: TextButton(
                    onPressed: _enCours ? null : _changerDossier,
                    child: Text(l10n.creationChanger),
                  ),
                ),
              ],
              if (parent != null && nomDossier.isNotEmpty)
                Text(
                  l10n.creationDossierFinal(p.join(parent, nomDossier), mode),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Étape 2 : le genre (facultatif).
  Widget _etapeGenre(AppLocalizations l10n, ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      _titre(theme, l10n.assistantGenreTitre, l10n.assistantGenreAide),
      Wrap(
        spacing: Espacements.s,
        runSpacing: Espacements.s,
        children: <Widget>[
          for (final GenreUnivers g in GenreUnivers.values)
            ChoiceChip(
              key: ClesAssistant.genre(g),
              avatar: Icon(iconeGenre(g), size: 18),
              label: Text(libelleGenre(l10n, g)),
              selected: _genre == g,
              onSelected: (bool choisi) =>
                  setState(() => _genre = choisi ? g : null),
            ),
        ],
      ),
    ],
  );

  /// Étape 3 : le premier personnage (facultatif).
  Widget _etapePersonnage(AppLocalizations l10n, ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      _titre(
        theme,
        l10n.assistantPersonnageTitre,
        l10n.assistantPersonnageAide,
      ),
      TextField(
        key: ClesAssistant.personnage,
        controller: _personnage,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _suivant(),
        decoration: InputDecoration(
          labelText: l10n.assistantPersonnageChamp,
          hintText: l10n.assistantPersonnageIndice,
        ),
      ),
    ],
  );

  static String _titreModele(AppLocalizations l10n, ModeleDepart m) =>
      switch (m) {
        ModeleDepart.vide => l10n.creationModeleVide,
        ModeleDepart.monUnivers => l10n.creationModeleMonUnivers,
        ModeleDepart.universExistant => l10n.creationModeleExistant,
      };

  static String _detailModele(AppLocalizations l10n, ModeleDepart m) =>
      switch (m) {
        ModeleDepart.vide => l10n.creationModeleVideDetail,
        ModeleDepart.monUnivers => l10n.creationModeleMonUniversDetail,
        ModeleDepart.universExistant => l10n.creationModeleExistantDetail,
      };
}

/// Libellé d'un genre.
String libelleGenre(AppLocalizations l10n, GenreUnivers g) => switch (g) {
  GenreUnivers.fantasy => l10n.genreFantasy,
  GenreUnivers.scienceFiction => l10n.genreScienceFiction,
  GenreUnivers.historique => l10n.genreHistorique,
  GenreUnivers.contemporain => l10n.genreContemporain,
  GenreUnivers.mythes => l10n.genreMythes,
  GenreUnivers.fantastique => l10n.genreFantastique,
  GenreUnivers.aventure => l10n.genreAventure,
  GenreUnivers.autre => l10n.genreAutre,
};

/// Icône d'un genre.
IconData iconeGenre(GenreUnivers g) => switch (g) {
  GenreUnivers.fantasy => Icons.castle_outlined,
  GenreUnivers.scienceFiction => Icons.rocket_launch_outlined,
  GenreUnivers.historique => Icons.history_edu_outlined,
  GenreUnivers.contemporain => Icons.location_city_outlined,
  GenreUnivers.mythes => Icons.auto_stories_outlined,
  GenreUnivers.fantastique => Icons.nights_stay_outlined,
  GenreUnivers.aventure => Icons.explore_outlined,
  GenreUnivers.autre => Icons.more_horiz,
};
