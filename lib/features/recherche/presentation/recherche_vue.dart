import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/widgets/etat_vide.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';
import 'package:projet_univers/features/recherche/application/recherche_providers.dart';
import 'package:projet_univers/features/recherche/data/recherche_repository.dart';
import 'package:projet_univers/features/recherche/domain/resultat_recherche.dart';

/// Texte dont les passages marqués ([Surlignage]) sont mis en évidence.
class TexteSurligne extends StatelessWidget {
  const new(this.texte, {this.style, this.maxLines, super.key});

  final String texte;
  final TextStyle? style;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final ColorScheme couleurs = Theme.of(context).colorScheme;
    final TextStyle base = style ?? DefaultTextStyle.of(context).style;
    return Text.rich(
      TextSpan(
        children: <InlineSpan>[
          for (final (String morceau, bool surligne) in Surlignage.morceaux(
            texte,
          ))
            TextSpan(
              text: morceau,
              style: surligne
                  ? base.copyWith(
                      fontWeight: FontWeight.bold,
                      backgroundColor: couleurs.tertiaryContainer,
                      color: couleurs.onTertiaryContainer,
                    )
                  : base,
            ),
        ],
      ),
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
  }
}

/// Section « Recherche » : plein texte, extraits surlignés, classement.
class RechercheVue extends ConsumerStatefulWidget {
  const new({super.key});

  /// Attente après la dernière frappe avant de chercher.
  static const Duration delai = Duration(milliseconds: 150);

  @override
  ConsumerState<RechercheVue> createState() => _RechercheVueState();
}

class _RechercheVueState extends ConsumerState<RechercheVue> {
  String _saisie = '';
  Timer? _minuteur;

  @override
  void dispose() {
    _minuteur?.cancel();
    super.dispose();
  }

  void _surSaisie(String v) {
    _minuteur?.cancel();
    _minuteur = Timer(RechercheVue.delai, () {
      if (mounted) setState(() => _saisie = v.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final RegistreTypes registre = ref.watch(registreTypesProvider);
    final AsyncValue<List<ResultatRecherche>> resultats = _saisie.isEmpty
        ? const AsyncData<List<ResultatRecherche>>(<ResultatRecherche>[])
        : ref.watch(resultatsRechercheProvider(_saisie));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(Espacements.m),
          child: TextField(
            key: const Key('recherche.champ'),
            autofocus: true,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: l10n.rechercheChamp(PorteeModeInterface.code(context)),
              helperText: l10n.rechercheAide,
            ),
            onChanged: _surSaisie,
            onSubmitted: (String v) {
              _minuteur?.cancel();
              setState(() => _saisie = v.trim());
            },
          ),
        ),
        if (resultats.isLoading) const LinearProgressIndicator(),
        Expanded(
          child: switch (resultats.value) {
            null => const SizedBox.shrink(),
            final List<ResultatRecherche> liste
                when liste.isEmpty && _saisie.isNotEmpty =>
              EtatVide(
                icone: Icons.search_off,
                titre: l10n.rechercheAucun,
                detail: l10n.rechercheAucunDetail,
                action: FilledButton.icon(
                  onPressed: () =>
                      ActionsFiches.creerAvecTitre(context, ref, _saisie),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.paletteCreer(_saisie)),
                ),
              ),
            final List<ResultatRecherche> liste => ListView.builder(
              itemCount: liste.length,
              itemBuilder: (BuildContext context, int i) {
                final ResultatRecherche r = liste[i];
                final TypeFiche type = registre.typePourFiche(
                  code: r.type,
                  cheminRelatif: r.chemin,
                );
                final bool toile = r.type == RechercheRepository.typeToile;
                return ListTile(
                  key: ValueKey<String>('resultat-${r.id}'),
                  leading: Icon(
                    toile ? Icons.gesture : ApparenceFiche.icone(type),
                    color: toile
                        ? theme.colorScheme.primary
                        : ApparenceFiche.couleur(context, type),
                  ),
                  title: TexteSurligne(
                    r.titreSurligne,
                    style: theme.textTheme.titleMedium,
                  ),
                  subtitle: r.extrait.isEmpty
                      ? Text(r.chemin)
                      : TexteSurligne(
                          r.extrait,
                          style: theme.textTheme.bodySmall,
                          maxLines: 3,
                        ),
                  onTap: () => ActionsFiches.ouvrir(context, r.chemin),
                );
              },
            ),
          },
        ),
      ],
    );
  }
}
