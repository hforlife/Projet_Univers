import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/coffres/data/plateforme_coffres.dart';
import 'package:projet_univers/features/coffres/domain/modele_depart.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';

/// Clés des champs, pour les tests.
abstract final class ClesAssistant {
  static const Key nom = Key('assistant.nom');
  static const Key description = Key('assistant.description');
  static const Key creer = Key('assistant.creer');
}

/// Assistant de création d'un coffre : nom, description, modèle de
/// départ, couverture et emplacement.
class AssistantCreationScreen extends ConsumerStatefulWidget {
  const AssistantCreationScreen({super.key});

  @override
  ConsumerState<AssistantCreationScreen> createState() =>
      _AssistantCreationScreenState();
}

class _AssistantCreationScreenState
    extends ConsumerState<AssistantCreationScreen> {
  final GlobalKey<FormState> _formulaire = GlobalKey<FormState>();
  final TextEditingController _nom = TextEditingController();
  final TextEditingController _description = TextEditingController();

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

  Future<void> _creer() async {
    final String? parent = _dossierParent;
    if (parent == null || !(_formulaire.currentState?.validate() ?? false)) {
      return;
    }
    setState(() => _enCours = true);
    final Result<CoffreOuvert> r = await ref
        .read(coffreOuvertControleurProvider.notifier)
        .creer((
          dossierParent: parent,
          nom: _nom.text,
          description: _description.text,
          modele: _modele,
          imageCouverture: _couverture,
        ));
    if (!mounted) return;
    setState(() => _enCours = false);
    switch (r) {
      case Succes<CoffreOuvert>():
        context.go(RouteApp.espace.chemin);
      case Echec<CoffreOuvert>(:final failure):
        afficherEchec(context, failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final String? parent = _dossierParent;
    final String nomDossier = CoffreRepository.nomDeDossier(_nom.text);
    final String? couverture = _couverture;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.creationTitre)),
      body: SafeArea(
        child: Form(
          key: _formulaire,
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
                      TextFormField(
                        key: ClesAssistant.nom,
                        controller: _nom,
                        autofocus: true,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: l10n.creationNom,
                          helperText: l10n.creationNomAide,
                        ),
                        validator: (String? v) =>
                            CoffreRepository.nomDeDossier(v ?? '').isEmpty
                            ? l10n.creationNomVide
                            : null,
                      ),
                      const SizedBox(height: Espacements.m),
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
                      Text(
                        l10n.creationModele,
                        style: theme.textTheme.titleMedium,
                      ),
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
                      Text(
                        l10n.creationCouverture,
                        style: theme.textTheme.titleMedium,
                      ),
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
                      // Sur Android, l'emplacement est imposé (dossier de
                      // l'appli) : inutile d'en parler.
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
                          l10n.creationDossierFinal(p.join(parent, nomDossier)),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      const SizedBox(height: Espacements.l),
                      FilledButton.icon(
                        key: ClesAssistant.creer,
                        onPressed: _enCours || parent == null ? null : _creer,
                        icon: _enCours
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.check),
                        label: Text(l10n.creationCreer),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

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
