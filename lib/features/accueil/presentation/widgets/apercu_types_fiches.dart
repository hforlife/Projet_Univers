import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/type_entite.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/l10n/libelles_type_entite.dart';
import 'package:projet_univers/core/theme/couleurs_entite.dart';
import 'package:projet_univers/core/theme/icones_entite.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/widgets/decor_univers.dart';

/// Les huit types de fiches, chacun avec sa couleur et son icône.
class ApercuTypesFiches extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final CouleursEntite couleurs = CouleursEntite.de(context);
    final ThemeData theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TitreSection(l10n.accueilTypesFiches),
        Text(
          l10n.accueilTypesDetail,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: Espacements.m),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints c) {
            final int colonnes = (c.maxWidth / 260).floor().clamp(2, 4);
            final double largeur =
                (c.maxWidth - (colonnes - 1) * Espacements.s) / colonnes;
            return Wrap(
              spacing: Espacements.s,
              runSpacing: Espacements.s,
              children: <Widget>[
                for (final TypeEntite type in TypeEntite.values)
                  SizedBox(
                    key: ValueKey<TypeEntite>(type),
                    width: largeur,
                    child: CarteBordee(
                      couleur: couleurs.pour(type),
                      padding: const EdgeInsets.symmetric(
                        horizontal: Espacements.m,
                        vertical: Espacements.s + 2,
                      ),
                      child: Row(
                        children: <Widget>[
                          Icon(type.icone, color: couleurs.pour(type)),
                          const SizedBox(width: Espacements.s),
                          Expanded(
                            child: Text(
                              type.libelle(l10n),
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
