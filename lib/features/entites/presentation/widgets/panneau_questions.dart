import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/core/widgets/decor_univers.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';

/// Questions guides du type de la fiche, pour aider à écrire.
///
/// Masquables : le choix est mémorisé pour toutes les fiches.
class PanneauQuestions extends ConsumerWidget {
  const new({required this.type, super.key});

  final TypeFiche type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final bool masquees = ref.watch(questionsMasqueesProvider);
    final List<String> cles = type.clesQuestions;
    if (cles.isEmpty) return const SizedBox.shrink();

    if (masquees) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: () =>
              ref.read(questionsMasqueesProvider.notifier).basculer(),
          icon: const Icon(Icons.lightbulb_outline),
          label: Text(l10n.ficheAfficherQuestions),
        ),
      );
    }

    final Color accent = theme.colorScheme.secondary;
    return CarteBordee(
      couleur: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.lightbulb_outline, color: accent),
              const SizedBox(width: Espacements.s),
              Expanded(
                child: Text(
                  l10n.ficheQuestions,
                  style: StyleUnivers.de(context).titreSection
                      .copyWith(color: accent),
                ),
              ),
              IconButton(
                tooltip: l10n.ficheMasquerQuestions,
                icon: const Icon(Icons.visibility_off_outlined),
                color: theme.colorScheme.onSurfaceVariant,
                onPressed: () =>
                    ref.read(questionsMasqueesProvider.notifier).basculer(),
              ),
            ],
          ),
          for (final String cle in cles)
            Padding(
              padding: const EdgeInsets.only(top: Espacements.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(top: 5, right: 8),
                    child: Icon(Icons.east, size: 14, color: accent),
                  ),
                  Expanded(
                    child: Text(
                      l10n.questionGuide(cle),
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontFamily: Polices.titres,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
