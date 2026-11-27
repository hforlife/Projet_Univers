// Prototype 2 : super_editor (éditeur WYSIWYG à nœuds, Superlist).
// Même principe que appflowy : Markdown -> Document -> Markdown.
import 'package:flutter/material.dart';
import 'package:super_editor/super_editor.dart';
import 'package:super_editor_markdown/super_editor_markdown.dart';

import 'exemple.dart';

void main() => runApp(const PrototypeSuper());

class PrototypeSuper extends StatelessWidget {
  const PrototypeSuper({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Prototype super_editor',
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
  late final MutableDocument _document = deserializeMarkdownToDocument(corpsExemple);
  late final MutableDocumentComposer _composeur = MutableDocumentComposer();
  late final Editor _editeur = createDefaultDocumentEditor(
    document: _document,
    composer: _composeur,
  );

  @override
  void dispose() {
    _composeur.dispose();
    super.dispose();
  }

  void _afficherMarkdown() {
    final String sortie = serializeDocumentToMarkdown(_document);
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(sortie == corpsExemple
            ? 'Aller-retour identique'
            : 'Aller-retour modifié'),
        content: SingleChildScrollView(child: SelectableText(sortie)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('super_editor'),
          actions: <Widget>[
            IconButton(
              tooltip: 'Voir le Markdown produit',
              icon: const Icon(Icons.code),
              onPressed: _afficherMarkdown,
            ),
          ],
        ),
        body: SuperEditor(
          editor: _editeur,
          stylesheet: defaultStylesheet.copyWith(
            addRulesAfter: <StyleRule>[
              StyleRule(BlockSelector.all, (Document doc, DocumentNode node) => <String, dynamic>{
                    Styles.textStyle: const TextStyle(color: Colors.white),
                  }),
            ],
          ),
        ),
      );
}
