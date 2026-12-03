import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/cartes/application/cartes_providers.dart';
import 'package:projet_univers/features/cartes/domain/carte.dart';
import 'package:projet_univers/features/cartes/presentation/cartes_vue.dart';
import 'package:projet_univers/features/cartes/presentation/visionneuse_carte.dart';

/// Clés des tests.
abstract final class ClesMiniCarte {
  static const Key bloc = Key('miniCarte.bloc');
  static Key carte(String chemin) => Key('miniCarte.carte.$chemin');
}

/// Bloc « Sur les cartes » : la fiche (un lieu) vue sur la première carte où
/// elle a un repère, puis les autres cartes. Rien si aucune carte ne la
/// montre.
class MiniCarte extends ConsumerWidget {
  const new({required this.ficheId, this.hauteur = 180, this.titre, super.key});

  final String ficheId;
  final double hauteur;

  /// Titre affiché au-dessus (petit écran, hors des cartes de section).
  final Widget? titre;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<(Carte, Repere)> reperes = ref.watch(
      reperesDeFicheProvider(ficheId),
    );
    if (reperes.isEmpty) return const SizedBox.shrink();
    final (Carte premiere, Repere repere) = reperes.first;
    return Column(
      key: ClesMiniCarte.bloc,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ?titre,
        ClipRRect(
          borderRadius: BorderRadius.circular(Rayons.moyen),
          child: SizedBox(
            height: hauteur,
            child: Stack(
              children: <Widget>[
                Positioned.fill(
                  child: VisionneuseCarte(
                    carte: premiere,
                    editable: false,
                    interactive: false,
                    focus: repere.position,
                  ),
                ),
                Positioned.fill(
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      key: ClesMiniCarte.carte(premiere.chemin),
                      onTap: () =>
                          ActionsCartes.ouvrirEcran(context, premiere.chemin),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        for (final (Carte c, Repere _) in reperes.skip(1))
          if (c.chemin != premiere.chemin)
            TextButton.icon(
              key: ClesMiniCarte.carte(c.chemin),
              style: TextButton.styleFrom(alignment: Alignment.centerLeft),
              onPressed: () => ActionsCartes.ouvrirEcran(context, c.chemin),
              icon: const Icon(Icons.map_outlined, size: 18),
              label: Text(c.titre),
            ),
      ],
    );
  }
}
