// Prototype 1 : appflowy_editor (éditeur WYSIWYG à blocs).
// Le Markdown est converti en Document AppFlowy puis reconverti à la
// sauvegarde : on vérifie ici ce que cet aller-retour préserve.
import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:flutter/material.dart';

import 'exemple.dart';

void main() => runApp(const PrototypeAppflowy());

class PrototypeAppflowy extends StatelessWidget {
  const PrototypeAppflowy({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Prototype appflowy_editor',
        theme: ThemeData(brightness: Brightness.dark),
        localizationsDelegates: const [AppFlowyEditorLocalizations.delegate],
        home: const EcranEditeur(),
      );
}

class EcranEditeur extends StatefulWidget {
  const EcranEditeur({super.key});

  @override
  State<EcranEditeur> createState() => _EcranEditeurState();
}

class _EcranEditeurState extends State<EcranEditeur> {
  // AppFlowy ne connaît pas le front-matter : on n'édite que le corps.
  late final EditorState _etat = EditorState(
    document: markdownToDocument(corpsExemple),
  );

  @override
  void dispose() {
    _etat.dispose();
    super.dispose();
  }

  void _afficherMarkdown() {
    final String sortie = documentToMarkdown(_etat.document);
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
          title: const Text('appflowy_editor'),
          actions: <Widget>[
            IconButton(
              tooltip: 'Voir le Markdown produit',
              icon: const Icon(Icons.code),
              onPressed: _afficherMarkdown,
            ),
          ],
        ),
        body: AppFlowyEditor(
          editorState: _etat,
          editorStyle: EditorStyle.desktop(
            padding: const EdgeInsets.all(24),
          ),
        ),
      );
}
