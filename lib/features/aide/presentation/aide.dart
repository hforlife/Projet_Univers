import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/aide/application/aide_providers.dart';
import 'package:projet_univers/features/aide/domain/sujet_aide.dart';
import 'package:projet_univers/features/aide/presentation/guide_screen.dart';

/// Clés de test du centre d'aide et des bulles.
abstract final class ClesAide {
  static const Key centre = Key('aide.centre');
  static const Key recherche = Key('aide.recherche');
  static Key sujet(SujetAide s) => Key('aide.sujet.${s.name}');
  static Key bulle(SujetAide s) => Key('aide.bulle.${s.name}');
  static const Key compris = Key('aide.compris');
  static const Key guide = Key('aide.guide');
}

/// Ouvre le centre d'aide, déplié sur [sujet] s'il est donné.
Future<void> ouvrirAide(BuildContext context, {SujetAide? sujet}) =>
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => CentreAide(sujet: sujet),
    );

/// Centre d'aide : recherche et sujets dépliables. Plein écran sur
/// mobile, fenêtre sur ordinateur.
class CentreAide extends StatefulWidget {
  const new({this.sujet, super.key});

  final SujetAide? sujet;

  @override
  State<CentreAide> createState() => _CentreAideState();
}

class _CentreAideState extends State<CentreAide> {
  String _requete = '';

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final SujetAide? ouvert = widget.sujet;
    // Le sujet du contexte d'abord, puis les autres.
    final List<SujetAide> sujets = <SujetAide>[
      ?ouvert,
      for (final SujetAide s in SujetAide.values)
        if (s != ouvert) s,
    ].where((SujetAide s) => s.correspond(l10n, _requete)).toList();
    final bool etroit = MediaQuery.sizeOf(context).width < 600;

    final Widget contenu = Column(
      key: ClesAide.centre,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Espacements.l,
            Espacements.m,
            Espacements.s,
            0,
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.help_outline, color: theme.colorScheme.primary),
              const SizedBox(width: Espacements.s),
              Expanded(
                child: Text(l10n.aideTitre, style: theme.textTheme.titleLarge),
              ),
              TextButton.icon(
                key: ClesAide.guide,
                onPressed: () {
                  Navigator.of(context).pop();
                  ouvrirGuide(context);
                },
                icon: const Icon(Icons.menu_book_outlined),
                label: Text(l10n.guideOuvrir),
              ),
              IconButton(
                tooltip: l10n.aideFermer,
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(Espacements.m),
          child: TextField(
            key: ClesAide.recherche,
            autofocus: !etroit,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: l10n.aideChercher,
            ),
            onChanged: (String v) => setState(() => _requete = v),
          ),
        ),
        Flexible(
          child: sujets.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(Espacements.l),
                  child: Text(l10n.aideAucun, textAlign: TextAlign.center),
                )
              : ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: Espacements.m),
                  children: <Widget>[
                    for (final SujetAide s in sujets)
                      ExpansionTile(
                        key: ClesAide.sujet(s),
                        initiallyExpanded:
                            s == ouvert || _requete.trim().isNotEmpty,
                        title: Text(s.titre(l10n)),
                        childrenPadding: const EdgeInsets.fromLTRB(
                          Espacements.l,
                          0,
                          Espacements.l,
                          Espacements.m,
                        ),
                        expandedAlignment: Alignment.centerLeft,
                        children: <Widget>[
                          SelectableText(
                            s.texte(l10n),
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                      ),
                  ],
                ),
        ),
      ],
    );

    if (etroit) return Dialog.fullscreen(child: SafeArea(child: contenu));
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 640),
        child: contenu,
      ),
    );
  }
}

/// Bulle d'aide affichée au-dessus de [child] au premier usage de
/// l'outil [sujet], jusqu'à ce que l'auteur la ferme (« Compris »).
///
/// Elle s'insère AU-DESSUS du contenu (sans le recouvrir) : rien n'est
/// caché ni bloqué.
class BulleAide extends ConsumerWidget {
  const new({required this.sujet, required this.child, super.key});

  final SujetAide sujet;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? texte = sujet.bulle(l10n);
    final bool vue = ref.watch(bullesVuesProvider).contains(sujet);
    final ThemeData theme = Theme.of(context);
    // Toujours la même structure (colonne, contenu clé) : la fermeture de
    // la bulle ne recrée pas l'écran (texte en cours, défilement…).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (texte != null && !vue)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Espacements.m,
              Espacements.s,
              Espacements.m,
              0,
            ),
            child: Card(
              key: ClesAide.bulle(sujet),
              margin: EdgeInsets.zero,
              color: theme.colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Espacements.m,
                  Espacements.s,
                  Espacements.s,
                  Espacements.s,
                ),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.end,
                  spacing: Espacements.s,
                  children: <Widget>[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.lightbulb_outline,
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                        const SizedBox(width: Espacements.s),
                        Flexible(
                          child: Text(
                            texte,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                    TextButton(
                      onPressed: () => ouvrirAide(context, sujet: sujet),
                      child: Text(l10n.aideEnSavoirPlus),
                    ),
                    FilledButton.tonal(
                      key: ClesAide.compris,
                      onPressed: () => unawaited(
                        ref.read(bullesVuesProvider.notifier).marquerVue(sujet),
                      ),
                      child: Text(l10n.aideCompris),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Expanded(key: const ValueKey<String>('aide.contenu'), child: child),
      ],
    );
  }
}
