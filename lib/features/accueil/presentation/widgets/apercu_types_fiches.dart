import 'package:flutter/material.dart';
import 'package:projet_univers/core/domain/type_entite.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/l10n/libelles_type_entite.dart';
import 'package:projet_univers/core/theme/couleurs_entite.dart';
import 'package:projet_univers/core/theme/icones_entite.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';

/// Les huit types de fiches, chacun avec sa couleur et son icône.
class ApercuTypesFiches extends StatelessWidget {
  const ApercuTypesFiches({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final CouleursEntite couleurs = CouleursEntite.de(context);
    final ThemeData theme = Theme.of(context);

    return Column(
      children: <Widget>[
        Text(l10n.accueilTypesFiches, style: theme.textTheme.titleSmall),
        const SizedBox(height: Espacements.m),
        Wrap(
          spacing: Espacements.s,
          runSpacing: Espacements.s,
          alignment: WrapAlignment.center,
          children: <Widget>[
            for (final TypeEntite type in TypeEntite.values)
              Chip(
                key: ValueKey<TypeEntite>(type),
                avatar: Icon(type.icone, color: couleurs.pour(type)),
                label: Text(type.libelle(l10n)),
                side: BorderSide(color: couleurs.pour(type)),
              ),
          ],
        ),
      ],
    );
  }
}
