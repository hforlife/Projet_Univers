import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/widgets/etat_vide.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';
import 'package:projet_univers/features/recherche/application/recherche_providers.dart';
import 'package:projet_univers/features/tags/domain/arbre_tags.dart';

/// Section « Tags » : arbre des tags hiérarchiques ; un tag choisi montre
/// ses fiches et celles de ses sous-tags.
class ArbreTagsVue extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<ArbreTagsVue> createState() => _ArbreTagsVueState();
}

class _ArbreTagsVueState extends ConsumerState<ArbreTagsVue> {
  String? _choisi;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final List<NoeudTag> arbre = ref.watch(arbreTagsProvider);
    final RegistreTypes registre = ref.watch(registreTypesProvider);
    final String? choisi = _choisi;
    final List<ResumeFiche> fiches = choisi == null
        ? const <ResumeFiche>[]
        : <ResumeFiche>[
            for (final ResumeFiche f
                in ref.watch(fichesIndexeesProvider).value ??
                    const <ResumeFiche>[])
              if (f.tags.any((String t) => ArbreTags.correspond(t, choisi))) f,
          ];

    if (arbre.isEmpty) {
      return EtatVide(
        icone: Icons.sell_outlined,
        titre: l10n.tagsAucun(PorteeModeInterface.code(context)),
        detail: l10n.tagsAucunDetail,
      );
    }

    Widget noeud(NoeudTag n, int profondeur) {
      final Widget titre = ListTile(
        key: ValueKey<String>('tag-${n.chemin}'),
        selected: n.chemin == choisi,
        contentPadding: EdgeInsetsDirectional.only(
          start: Espacements.m + profondeur * Espacements.l,
          end: Espacements.m,
        ),
        leading: const Icon(Icons.sell_outlined),
        title: Text(n.nom),
        trailing: Text(l10n.tagsNombre(n.total)),
        onTap: () => setState(() => _choisi = n.chemin),
      );
      if (n.enfants.isEmpty) return titre;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          titre,
          for (final NoeudTag e in n.enfants) noeud(e, profondeur + 1),
        ],
      );
    }

    return ListView(
      children: <Widget>[
        for (final NoeudTag n in arbre) noeud(n, 0),
        const Divider(),
        if (choisi == null)
          Padding(
            padding: const EdgeInsets.all(Espacements.m),
            child: Text(l10n.tagsChoisir),
          )
        else
          for (final ResumeFiche f in fiches)
            ListTile(
              leading: () {
                final TypeFiche t = registre.typePourFiche(
                  code: f.type,
                  cheminRelatif: f.chemin,
                );
                return Icon(
                  ApparenceFiche.icone(t),
                  color: ApparenceFiche.couleur(context, t),
                );
              }(),
              title: Text(f.titre),
              subtitle: Text(f.tags.join(' · ')),
              onTap: () => ActionsFiches.ouvrir(context, f.chemin),
            ),
      ],
    );
  }
}
