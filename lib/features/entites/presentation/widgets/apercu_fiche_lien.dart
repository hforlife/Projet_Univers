import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';

/// Mini-fiche montrée au survol d'un `[[lien]]` (appui long sur
/// mobile) : type, titre et début du texte de la fiche visée.
class ApercuFicheLien extends ConsumerWidget {
  const new({required this.nom, super.key});

  static const Key cle = Key('apercu.lien');

  /// Nombre de caractères du début du texte.
  static const int longueurExtrait = 220;

  final String nom;

  /// Début lisible du texte : sans titres, liens ni balises Markdown.
  static String extrait(String corps) {
    final String brut = corps
        .split('\n')
        .where((String l) => !l.trimLeft().startsWith('#'))
        .join(' ')
        .replaceAllMapped(
          RegExp(r'!?\[\[([^\]|#]+)(?:#[^\]|]*)?(?:\|([^\]]+))?\]\]'),
          (Match m) => m.group(2) ?? m.group(1)!,
        )
        .replaceAll(RegExp('[*_`>~]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return brut.length <= longueurExtrait
        ? brut
        : '${brut.substring(0, longueurExtrait).trimRight()}…';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final List<NomFiche> noms =
        ref.watch(nomsFichesProvider).value ?? const <NomFiche>[];
    final String? chemin = ActionsFiches.cheminPourNom(noms, nom);
    final EntiteService? service = ref.watch(entiteServiceProvider);
    final Entite? fiche = chemin == null ? null : service?.lireImmediat(chemin);
    final RegistreTypes registre = ref.watch(registreTypesProvider);

    final Widget contenu;
    if (chemin == null) {
      contenu = Text(
        l10n.apercuLienAbsent(nom),
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.error,
        ),
      );
    } else if (fiche == null) {
      contenu = Text(nom, style: theme.textTheme.titleMedium);
    } else {
      final TypeFiche type = registre.typePourFiche(
        code: fiche.codeType,
        cheminRelatif: chemin,
        tags: fiche.tags,
      );
      final String debut = extrait(fiche.corps);
      contenu = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                ApparenceFiche.icone(type),
                size: 16,
                color: ApparenceFiche.couleur(context, type),
              ),
              const SizedBox(width: Espacements.xs),
              Text(
                ApparenceFiche.libelleType(l10n, type),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: ApparenceFiche.couleur(context, type),
                ),
              ),
            ],
          ),
          const SizedBox(height: Espacements.xs),
          Text(fiche.titre, style: theme.textTheme.titleMedium),
          if (fiche.alias.isNotEmpty)
            Text(
              fiche.alias.join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          const SizedBox(height: Espacements.s),
          Text(
            debut.isEmpty ? l10n.apercuLienVide : debut,
            style: theme.textTheme.bodySmall,
          ),
        ],
      );
    }
    return Card(
      key: cle,
      elevation: 6,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Padding(
          padding: const EdgeInsets.all(Espacements.m),
          child: contenu,
        ),
      ),
    );
  }
}
