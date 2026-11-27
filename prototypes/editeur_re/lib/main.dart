// Prototype 3 : re_editor (éditeur de texte brut, coloration Markdown)
// + aperçu en direct rendu par flutter_markdown_plus.
// Le texte édité EST le fichier : aucune conversion, donc aucune perte.
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:re_editor/re_editor.dart';
import 'package:re_highlight/languages/markdown.dart';
import 'package:re_highlight/styles/atom-one-dark.dart';

import 'exemple.dart';
import 'wikilinks.dart';

void main() => runApp(const PrototypeRe());

class PrototypeRe extends StatelessWidget {
  const PrototypeRe({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Prototype re_editor',
        theme: ThemeData(brightness: Brightness.dark),
        home: const EcranEditeur(),
      );
}

class EcranEditeur extends StatefulWidget {
  const EcranEditeur({super.key});

  @override
  State<EcranEditeur> createState() => _EcranEditeurState();
}

class _EcranEditeurState extends State<EcranEditeur> {
  final CodeLineEditingController _controleur =
      CodeLineEditingController.fromText(ficheExemple);
  String _lienClique = '';

  @override
  void dispose() {
    _controleur.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('re_editor + aperçu'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(24),
            child: Text(_lienClique.isEmpty
                ? 'Tapez [[ pour l’autocomplétion'
                : 'Lien cliqué : $_lienClique'),
          ),
        ),
        body: Row(
          children: <Widget>[
            Expanded(
              child: CodeAutocomplete(
                viewBuilder: (BuildContext context,
                        ValueNotifier<CodeAutocompleteEditingValue> notifier,
                        ValueChanged<CodeAutocompleteResult> onSelected) =>
                    VueSuggestions(notifier: notifier, onSelected: onSelected),
                promptsBuilder: ConstructeurSuggestionsWikilinks(titresExemple),
                child: CodeEditor(
                  controller: _controleur,
                  wordWrap: true,
                  style: CodeEditorStyle(
                    fontSize: 15,
                    codeTheme: CodeHighlightTheme(
                      languages: <String, CodeHighlightThemeMode>{
                        'markdown': CodeHighlightThemeMode(mode: langMarkdown),
                      },
                      theme: atomOneDarkTheme,
                    ),
                  ),
                ),
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: ValueListenableBuilder<CodeLineEditingValue>(
                valueListenable: _controleur,
                builder: (BuildContext context, CodeLineEditingValue _, Widget? _) =>
                    Markdown(
                  data: wikilinksVersLiens(retirerEntete(_controleur.text)),
                  onTapLink: (String texte, String? href, String titre) {
                    if (href != null && href.startsWith(schemaWikilink)) {
                      setState(() => _lienClique = Uri.decodeComponent(
                          href.substring(schemaWikilink.length)));
                    }
                  },
                ),
              ),
            ),
          ],
        ),
      );
}
