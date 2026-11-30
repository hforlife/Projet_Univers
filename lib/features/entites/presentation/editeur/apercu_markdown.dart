import 'package:flutter/gestures.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';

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

  /// Feuille de style « livre » : titres en serif et en capitales
  /// gravées, texte justifié, citations en carnet manuscrit.
  static MarkdownStyleSheet feuille(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final StyleUnivers style = StyleUnivers.de(context);
    final PaletteUnivers p = style.palette;
    final TextStyle texte = theme.textTheme.bodyLarge!.copyWith(height: 1.65);
    // Fusionnée par le widget avec la feuille par défaut du thème.
    return MarkdownStyleSheet(
      p: texte,
      h1: style.titreFiche.copyWith(fontSize: 26),
      h1Padding: const EdgeInsets.only(top: Espacements.m),
      h2: theme.textTheme.titleLarge?.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.w800,
        color: p.texte,
      ),
      h2Padding: const EdgeInsets.only(top: Espacements.m),
      h3: theme.textTheme.titleMedium?.copyWith(color: p.texte),
      h4: theme.textTheme.titleSmall?.copyWith(color: p.texteDiscret),
      a: texte.copyWith(color: p.or, decoration: TextDecoration.underline),
      strong: const TextStyle(fontWeight: FontWeight.w700),
      em: const TextStyle(fontStyle: FontStyle.italic),
      listBullet: texte.copyWith(color: p.or),
      blockquote: style.citation,
      blockquotePadding: const EdgeInsets.fromLTRB(
        Espacements.m,
        Espacements.s + 2,
        Espacements.m,
        Espacements.s + 2,
      ),
      blockquoteDecoration: BoxDecoration(
        color: p.papierCitation,
        borderRadius: BorderRadius.circular(Rayons.petit),
        border: Border(left: BorderSide(color: p.or, width: 3)),
      ),
      code: theme.textTheme.bodyMedium?.copyWith(
        fontFamily: 'monospace',
        backgroundColor: p.surfaceHaute,
      ),
      codeblockDecoration: BoxDecoration(
        color: p.surfaceHaute,
        borderRadius: BorderRadius.circular(Rayons.petit),
      ),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(top: BorderSide(color: p.or.withValues(alpha: 0.5))),
      ),
      tableHead: const TextStyle(fontWeight: FontWeight.w700),
      tableBorder: TableBorder.all(color: p.traitDiscret),
      tableCellsPadding: const EdgeInsets.all(Espacements.s),
    );
  }

  @override
  Widget build(BuildContext context) => Markdown(
    data: texte,
    styleSheet: feuille(context),
    padding: const EdgeInsets.fromLTRB(
      Espacements.xl,
      Espacements.l,
      Espacements.xl,
      Espacements.xxl,
    ),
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
        // Lien vers une fiche : surligné, comme une étiquette ; un lien
        // cassé reste souligné en pointillés.
        style: base.copyWith(
          color: casse ? couleurs.error : couleurs.primary,
          fontWeight: FontWeight.w600,
          backgroundColor: casse
              ? null
              : couleurs.primary.withValues(alpha: 0.13),
          decoration: casse ? TextDecoration.underline : TextDecoration.none,
          decorationStyle: TextDecorationStyle.dashed,
          decorationColor: couleurs.error,
        ),
        recognizer: TapGestureRecognizer()..onTap = () => surLien(cible),
      ),
    );
  }
}
