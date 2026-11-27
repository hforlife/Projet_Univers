import 'package:flutter/material.dart';
import 'package:re_editor/re_editor.dart';

/// Schéma interne utilisé par l'aperçu pour reconnaître un wikilink.
const String schemaWikilink = 'wiki:';

final RegExp _wikilink = RegExp(r'\[\[([^\]|#]+)(#[^\]|]+)?(?:\|([^\]]+))?\]\]');
final RegExp _entete = RegExp(r'^---\n[\s\S]*?\n---\n');

/// Retire le front-matter YAML (il n'est pas rendu dans l'aperçu).
String retirerEntete(String texte) => texte.replaceFirst(_entete, '');

/// Transforme `[[Nom#Section|alias]]` en lien Markdown `[alias](wiki:Nom)`
/// pour l'APERÇU uniquement : le fichier n'est jamais modifié.
String wikilinksVersLiens(String texte) => texte.replaceAllMapped(_wikilink, (Match m) {
      final String cible = m.group(1)!.trim();
      final String affiche = m.group(3) ?? '$cible${m.group(2) ?? ''}';
      return '[$affiche]($schemaWikilink${Uri.encodeComponent(cible)})';
    });

/// Une suggestion de titre ; la valider insère `Titre]]`.
class SuggestionWikilink extends CodePrompt {
  const SuggestionWikilink(String titre) : super(word: titre);

  @override
  CodeAutocompleteResult get autocomplete => CodeAutocompleteResult.fromWord('$word]]');

  @override
  bool match(String input) => word.toLowerCase().contains(input.toLowerCase());
}

/// Propose des titres dès que le curseur suit un `[[` non refermé.
class ConstructeurSuggestionsWikilinks implements CodeAutocompletePromptsBuilder {
  ConstructeurSuggestionsWikilinks(this.titres);

  final List<String> titres;

  @override
  CodeAutocompleteEditingValue? build(
    BuildContext context,
    CodeLine codeLine,
    CodeLineSelection selection,
  ) {
    final String avant = codeLine.text.substring(0, selection.extentOffset);
    final int debut = avant.lastIndexOf('[[');
    if (debut < 0) return null;
    final String saisie = avant.substring(debut + 2);
    if (saisie.contains(']]') || saisie.contains('|')) return null;
    final List<CodePrompt> suggestions = <CodePrompt>[
      for (final String titre in titres)
        if (SuggestionWikilink(titre).match(saisie)) SuggestionWikilink(titre),
    ];
    if (suggestions.isEmpty) return null;
    return CodeAutocompleteEditingValue(input: saisie, prompts: suggestions, index: 0);
  }
}

/// Liste flottante des suggestions.
class VueSuggestions extends StatelessWidget implements PreferredSizeWidget {
  const VueSuggestions({required this.notifier, required this.onSelected, super.key});

  final ValueNotifier<CodeAutocompleteEditingValue> notifier;
  final ValueChanged<CodeAutocompleteResult> onSelected;

  @override
  Size get preferredSize => const Size(280, 200);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<CodeAutocompleteEditingValue>(
        valueListenable: notifier,
        builder: (BuildContext context, CodeAutocompleteEditingValue valeur, Widget? _) =>
            Material(
          elevation: 6,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: BoxConstraints.loose(preferredSize),
            child: ListView(
              shrinkWrap: true,
              children: <Widget>[
                for (int i = 0; i < valeur.prompts.length; i++)
                  ListTile(
                    dense: true,
                    selected: i == valeur.index,
                    leading: const Icon(Icons.link, size: 18),
                    title: Text(valeur.prompts[i].word),
                    onTap: () => onSelected(valeur.copyWith(index: i).autocomplete),
                  ),
              ],
            ),
          ),
        ),
      );
}
