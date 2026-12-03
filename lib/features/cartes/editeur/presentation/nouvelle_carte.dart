import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/cartes/application/cartes_providers.dart';
import 'package:projet_univers/features/cartes/data/carte_repository.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/cartes/editeur/data/stockage_dessin.dart';
import 'package:projet_univers/features/cartes/editeur/domain/dessin_carte.dart';
import 'package:projet_univers/features/cartes/editeur/presentation/panneaux_editeur.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';

/// Clés des tests.
abstract final class ClesNouvelleCarte {
  static const Key nom = Key('nouvelleCarte.nom');
  static const Key creer = Key('nouvelleCarte.creer');
  static Key taille(int i) => Key('nouvelleCarte.taille.$i');
  static Key style(StyleCarte s) => Key('nouvelleCarte.style.${s.name}');
  static Key depart(DepartCarte d) => Key('nouvelleCarte.depart.${d.name}');
}

/// Choix d'une nouvelle carte dessinée.
typedef ChoixNouvelleCarte = ({
  String titre,
  (int, int) taille,
  StyleCarte style,
  DepartCarte depart,
});

/// Demande nom, taille, style et point de départ, puis crée la carte
/// (génération dans un isolat). Renvoie la carte créée.
Future<Carte?> creerCarteDessinee(
  BuildContext context,
  WidgetRef ref, {
  String? parent,
}) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final CarteRepository? depot = ref.read(carteRepositoryProvider);
  if (depot == null) return null;
  final ChoixNouvelleCarte? choix = await showDialog<ChoixNouvelleCarte>(
    context: context,
    builder: (BuildContext context) => const _DialogueNouvelleCarte(),
  );
  if (choix == null || !context.mounted) return null;
  final NavigatorState nav = Navigator.of(context);
  // Fermée par nav.pop() après la création.
  // ignore: unnecessary_unawaited
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) => AlertDialog(
        content: Row(
          children: <Widget>[
            const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(),
            ),
            const SizedBox(width: Espacements.l),
            Expanded(child: Text(l10n.nouvelleCarteCreation)),
          ],
        ),
      ),
    ),
  );
  final Result<Carte> r = await StockageDessin.creer(
    depot,
    titre: choix.titre,
    dessin: DessinCarte(
      largeur: choix.taille.$1,
      hauteur: choix.taille.$2,
      style: choix.style,
      effets: EffetsCarte(
        vieillissement: choix.style == StyleCarte.parchemin ? 0.3 : 0,
      ),
    ),
    depart: choix.depart,
    graine: math.Random().nextInt(1 << 30),
  );
  nav.pop();
  ref.invalidate(cartesProvider);
  switch (r) {
    case Succes<Carte>(:final Carte valeur):
      if (parent == null) return valeur;
      final Result<Carte> avecParent = await depot.enregistrer(
        valeur.copier(parent: () => parent),
      );
      ref.invalidate(cartesProvider);
      return avecParent.valeurOuNull ?? valeur;
    case Echec<Carte>(:final failure):
      if (context.mounted) afficherEchec(context, failure);
      return null;
  }
}

class _DialogueNouvelleCarte extends StatefulWidget {
  const new();

  @override
  State<_DialogueNouvelleCarte> createState() => _EtatNouvelleCarte();
}

class _EtatNouvelleCarte extends State<_DialogueNouvelleCarte> {
  late final TextEditingController _nom = TextEditingController();
  int _taille = 0;
  StyleCarte _style = StyleCarte.parchemin;
  DepartCarte _depart = DepartCarte.ile;

  @override
  void dispose() {
    _nom.dispose();
    super.dispose();
  }

  String _libelleDepart(AppLocalizations l10n, DepartCarte d) => switch (d) {
    DepartCarte.vide => l10n.departVide,
    DepartCarte.ile => l10n.departIle,
    DepartCarte.continent => l10n.departContinent,
  };

  String _libelleTaille(AppLocalizations l10n, int i) => switch (i) {
    0 => l10n.tailleCartePetite,
    1 => l10n.tailleCarteMoyenne,
    _ => l10n.tailleCarteGrande,
  };

  void _valider() {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String nom = _nom.text.trim();
    Navigator.of(context).pop((
      titre: nom.isEmpty ? l10n.nouvelleCarteNomParDefaut : nom,
      taille: DessinCarte.tailles[_taille],
      style: _style,
      depart: _depart,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    return AlertDialog(
      title: Text(l10n.nouvelleCarteTitre),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                key: ClesNouvelleCarte.nom,
                controller: _nom,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: l10n.carteNom,
                  hintText: l10n.nouvelleCarteNomParDefaut,
                ),
                onSubmitted: (_) => _valider(),
              ),
              const SizedBox(height: Espacements.l),
              Text(l10n.nouvelleCarteDepart, style: theme.textTheme.labelLarge),
              const SizedBox(height: Espacements.xs),
              Wrap(
                spacing: Espacements.s,
                children: <Widget>[
                  for (final DepartCarte d in DepartCarte.values)
                    ChoiceChip(
                      key: ClesNouvelleCarte.depart(d),
                      label: Text(_libelleDepart(l10n, d)),
                      selected: _depart == d,
                      onSelected: (_) => setState(() => _depart = d),
                    ),
                ],
              ),
              const SizedBox(height: Espacements.m),
              Text(l10n.editeurStyle, style: theme.textTheme.labelLarge),
              const SizedBox(height: Espacements.xs),
              Wrap(
                spacing: Espacements.s,
                runSpacing: Espacements.xs,
                children: <Widget>[
                  for (final StyleCarte s in StyleCarte.values)
                    ChoiceChip(
                      key: ClesNouvelleCarte.style(s),
                      avatar: CircleAvatar(backgroundColor: s.terrains[1]),
                      label: Text(libelleStyle(l10n, s)),
                      selected: _style == s,
                      onSelected: (_) => setState(() => _style = s),
                    ),
                ],
              ),
              const SizedBox(height: Espacements.m),
              Text(l10n.nouvelleCarteTaille, style: theme.textTheme.labelLarge),
              const SizedBox(height: Espacements.xs),
              Wrap(
                spacing: Espacements.s,
                children: <Widget>[
                  for (int i = 0; i < DessinCarte.tailles.length; i++)
                    ChoiceChip(
                      key: ClesNouvelleCarte.taille(i),
                      label: Text(_libelleTaille(l10n, i)),
                      tooltip:
                          '${DessinCarte.tailles[i].$1} × '
                          '${DessinCarte.tailles[i].$2}',
                      selected: _taille == i,
                      onSelected: (_) => setState(() => _taille = i),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.carteDialogueAnnuler),
        ),
        FilledButton(
          key: ClesNouvelleCarte.creer,
          onPressed: _valider,
          child: Text(l10n.nouvelleCarteCreer),
        ),
      ],
    );
  }
}
