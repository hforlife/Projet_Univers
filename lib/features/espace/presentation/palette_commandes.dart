import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';
import 'package:projet_univers/features/entites/domain/suggestions_liens.dart';

/// Une action proposée par la palette.
class ActionPalette {
  const new({required this.libelle, required this.icone, required this.lancer});

  final String libelle;
  final IconData icone;
  final VoidCallback lancer;
}

/// Élément choisi dans la palette.
sealed class ChoixPalette {
  const new();
}

final class OuvrirFiche extends ChoixPalette {
  const new(this.nom);
  final NomFiche nom;
}

final class CreerFiche extends ChoixPalette {
  const new(this.titre);
  final String titre;
}

final class LancerAction extends ChoixPalette {
  const new(this.action);
  final ActionPalette action;
}

/// Palette de commandes (Ctrl+K) : ouvrir une fiche, la créer si elle
/// n'existe pas, lancer une action — tout au clavier.
class PaletteCommandes extends ConsumerStatefulWidget {
  const new({required this.actions, super.key});

  final List<ActionPalette> actions;

  /// Éléments de la palette pour [saisie] : fiches (classées comme
  /// l'autocomplétion), « Créer » si aucun nom ne correspond exactement,
  /// puis actions dont le libellé contient la saisie.
  static List<ChoixPalette> elements(
    String saisie,
    List<NomFiche> noms,
    List<ActionPalette> actions,
  ) {
    final String s = saisie.trim();
    final List<NomFiche> fiches = SuggestionsLiens.classer(s, noms);
    final bool exact = noms.any(
      (NomFiche n) => Wikilien.normaliser(n.nom) == Wikilien.normaliser(s),
    );
    return <ChoixPalette>[
      for (final NomFiche n in fiches) OuvrirFiche(n),
      if (s.isNotEmpty && !exact) CreerFiche(s),
      for (final ActionPalette a in actions)
        if (s.isEmpty ||
            Wikilien.normaliser(a.libelle).contains(Wikilien.normaliser(s)))
          LancerAction(a),
    ];
  }

  /// Affiche la palette et renvoie le choix (`null` si fermée).
  static Future<ChoixPalette?> afficher(
    BuildContext context,
    List<ActionPalette> actions,
  ) => showDialog<ChoixPalette>(
    context: context,
    builder: (BuildContext context) => PaletteCommandes(actions: actions),
  );

  @override
  ConsumerState<PaletteCommandes> createState() => _PaletteCommandesState();
}

class _PaletteCommandesState extends ConsumerState<PaletteCommandes> {
  String _saisie = '';
  int _selection = 0;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    // Fiches et toiles : un lien peut viser l'une ou l'autre.
    final List<NomFiche> noms = ref.watch(nomsLiablesProvider);
    final List<ChoixPalette> elements = PaletteCommandes.elements(
      _saisie,
      noms,
      widget.actions,
    );
    final int selection = elements.isEmpty
        ? -1
        : _selection.clamp(0, elements.length - 1);

    void valider([int? indice]) {
      final int i = indice ?? selection;
      if (i >= 0 && i < elements.length) Navigator.of(context).pop(elements[i]);
    }

    return Dialog(
      alignment: Alignment.topCenter,
      insetPadding: const EdgeInsets.fromLTRB(
        Espacements.m,
        Espacements.xxl,
        Espacements.m,
        Espacements.m,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600, maxHeight: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Focus(
              onKeyEvent: (FocusNode _, KeyEvent e) {
                if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
                  return KeyEventResult.ignored;
                }
                if (e.logicalKey == LogicalKeyboardKey.arrowDown) {
                  setState(() => _selection = selection + 1);
                  return KeyEventResult.handled;
                }
                if (e.logicalKey == LogicalKeyboardKey.arrowUp) {
                  setState(
                    () => _selection = selection <= 0 ? 0 : selection - 1,
                  );
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: Padding(
                padding: const EdgeInsets.all(Espacements.m),
                child: TextField(
                  key: const Key('palette.champ'),
                  autofocus: true,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.keyboard_command_key),
                    hintText: l10n.paletteChamp,
                  ),
                  onChanged: (String v) => setState(() {
                    _saisie = v;
                    _selection = 0;
                  }),
                  onSubmitted: (_) => valider(),
                ),
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: elements.length,
                itemBuilder: (BuildContext context, int i) {
                  final ChoixPalette e = elements[i];
                  final (
                    IconData icone,
                    String titre,
                    String? detail,
                  ) = switch (e) {
                    OuvrirFiche(:final NomFiche nom) => (
                      nom.chemin.endsWith('.canvas')
                          ? Icons.gesture
                          : Icons.description_outlined,
                      nom.nom,
                      nom.estAlias ? nom.titre : nom.chemin,
                    ),
                    CreerFiche(:final String titre) => (
                      Icons.add,
                      l10n.paletteCreer(titre),
                      null,
                    ),
                    LancerAction(:final ActionPalette action) => (
                      action.icone,
                      action.libelle,
                      l10n.paletteActions,
                    ),
                  };
                  return ListTile(
                    key: ValueKey<String>('palette-$i'),
                    dense: true,
                    selected: i == selection,
                    leading: Icon(icone),
                    title: Text(titre),
                    subtitle: detail == null ? null : Text(detail),
                    onTap: () => valider(i),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
