import 'package:flutter/gestures.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/wikilien.dart';

/// Aperçu en direct du texte Markdown. Les wikilinks sont cliquables ; un
/// lien vers une fiche absente a un style distinct (rouge, pointillé).
///
/// L'aperçu ne modifie jamais le texte : il ne fait que l'afficher.
class ApercuMarkdown extends StatelessWidget {
  const new({
    required this.texte,
    required this.existe,
    required this.surLien,
    super.key,
  });

  final String texte;

  /// Vrai si une fiche répond au nom donné.
  final bool Function(String nom) existe;

  /// Clic sur un wikilink (nom de la fiche visée).
  final ValueChanged<String> surLien;

  @override
  Widget build(BuildContext context) => Markdown(
    data: texte,
    extensionSet: md.ExtensionSet.gitHubFlavored,
    inlineSyntaxes: <md.InlineSyntax>[SyntaxeWikilien()],
    builders: <String, MarkdownElementBuilder>{
      SyntaxeWikilien.balise: ConstructeurWikilien(
        couleurs: Theme.of(context).colorScheme,
        existe: existe,
        surLien: surLien,
      ),
    },
  );
}

/// `[[Cible#Section|Alias]]` → élément `wikilink` (attribut `cible`).
///
/// Le parseur Markdown n'applique pas les syntaxes en ligne dans le code :
/// les liens écrits dans un bloc de code restent du texte, comme dans
/// Obsidian.
class SyntaxeWikilien extends md.InlineSyntax {
  new() : super(r'!?\[\[([^\[\]\n]+?)\]\]');

  static const String balise = 'wikilink';
  static const String attributCible = 'cible';

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final List<LienTrouve> liens = Wikilien.extraire(match.group(0)!);
    if (liens.isEmpty) return false;
    final LienTrouve l = liens.single;
    parser.addNode(
      md.Element.text(balise, l.affichage)..attributes[attributCible] = l.cible,
    );
    return true;
  }
}

/// Rendu d'un élément `wikilink`.
class ConstructeurWikilien extends MarkdownElementBuilder {
  new({required this.couleurs, required this.existe, required this.surLien});

  final ColorScheme couleurs;
  final bool Function(String nom) existe;
  final ValueChanged<String> surLien;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final String cible =
        element.attributes[SyntaxeWikilien.attributCible] ?? '';
    final bool casse = !existe(cible);
    final TextStyle base = parentStyle ?? preferredStyle ?? const TextStyle();
    return Text.rich(
      TextSpan(
        text: element.textContent,
        style: base.copyWith(
          color: casse ? couleurs.error : couleurs.primary,
          decoration: TextDecoration.underline,
          decorationStyle: casse
              ? TextDecorationStyle.dashed
              : TextDecorationStyle.solid,
          decorationColor: casse ? couleurs.error : couleurs.primary,
        ),
        recognizer: TapGestureRecognizer()..onTap = () => surLien(cible),
      ),
    );
  }
}
