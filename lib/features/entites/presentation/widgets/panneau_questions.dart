import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesQuestions {
  static const Key repondre = Key('questions.repondre');
  static const Key autre = Key('questions.autre');
  static const Key masquer = Key('questions.masquer');
}

/// Question guide du type de la fiche, une à la fois, pour aider à
/// écrire : « Répondre » l'ajoute en intertitre au texte.
///
/// Masquable : le choix est mémorisé pour toutes les fiches.
class PanneauQuestions extends ConsumerStatefulWidget {
  const new({required this.type, this.surRepondre, super.key});

  final TypeFiche type;

  /// Reçoit le texte de la question.
  final ValueChanged<String>? surRepondre;

  @override
  ConsumerState<PanneauQuestions> createState() => _PanneauQuestionsState();
}

class _PanneauQuestionsState extends ConsumerState<PanneauQuestions> {
  int _indice = 0;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    final bool masquees = ref.watch(questionsMasqueesProvider);
    final List<String> cles = widget.type.clesQuestions;
    if (cles.isEmpty) return const SizedBox.shrink();

    if (masquees) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: () =>
              ref.read(questionsMasqueesProvider.notifier).basculer(),
          icon: const Icon(Icons.lightbulb_outline, size: 18),
          label: Text(l10n.ficheAfficherQuestions),
        ),
      );
    }

    final String question = l10n.questionGuide(cles[_indice % cles.length]);
    final Color accent = p.pourpre;
    final ValueChanged<String>? repondre = widget.surRepondre;
    return Container(
      decoration: BoxDecoration(
        color: Color.alphaBlend(accent.withValues(alpha: 0.07), p.surfaceBasse),
        borderRadius: BorderRadius.circular(Rayons.moyen),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      padding: const EdgeInsets.fromLTRB(
        Espacements.m,
        Espacements.s + 4,
        Espacements.s,
        Espacements.s + 4,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(Icons.lightbulb_outline, size: 20, color: accent),
          ),
          const SizedBox(width: Espacements.s + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  l10n.ficheQuestionGuide,
                  style: theme.textTheme.labelLarge?.copyWith(color: accent),
                ),
                const SizedBox(height: 2),
                Text(question, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
          if (repondre != null)
            TextButton(
              key: ClesQuestions.repondre,
              style: TextButton.styleFrom(foregroundColor: accent),
              onPressed: () => repondre(question),
              child: Text(l10n.ficheRepondre),
            ),
          IconButton(
            key: ClesQuestions.autre,
            tooltip: l10n.ficheAutreQuestion,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.refresh, size: 18),
            color: theme.colorScheme.onSurfaceVariant,
            onPressed: () => setState(() => _indice++),
          ),
          IconButton(
            key: ClesQuestions.masquer,
            tooltip: l10n.ficheMasquerQuestions,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.visibility_off_outlined, size: 18),
            color: theme.colorScheme.onSurfaceVariant,
            onPressed: () =>
                ref.read(questionsMasqueesProvider.notifier).basculer(),
          ),
        ],
      ),
    );
  }
}
