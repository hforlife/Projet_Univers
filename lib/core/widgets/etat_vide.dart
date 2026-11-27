import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';

/// Bloc centré « rien à afficher » : icône, titre, détail, action.
class EtatVide extends StatelessWidget {
  const new({
    required this.icone,
    required this.titre,
    this.detail,
    this.action,
    super.key,
  });

  final IconData icone;
  final String titre;
  final String? detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String? texteDetail = detail;
    final Widget? boutonAction = action;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Espacements.l),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Largeurs.contenuMax),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icone, size: 56, color: theme.colorScheme.outline),
              const SizedBox(height: Espacements.m),
              Text(
                titre,
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              if (texteDetail != null) ...<Widget>[
                const SizedBox(height: Espacements.s),
                Text(
                  texteDetail,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              if (boutonAction != null) ...<Widget>[
                const SizedBox(height: Espacements.l),
                boutonAction,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
