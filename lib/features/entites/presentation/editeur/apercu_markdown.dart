import 'dart:async';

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
class ApercuMarkdown extends StatefulWidget {
  const new({
    required this.texte,
    required this.existe,
    required this.surLien,
    this.apercuLien,
    super.key,
  });

  /// Durée d'appui qui ouvre l'aperçu d'un lien (mobile).
  static const Duration dureeAppuiLong = Duration(milliseconds: 500);

  final String texte;

  /// Vrai si une fiche répond au nom donné.
  final bool Function(String nom) existe;

  /// Clic sur un wikilink (nom de la fiche visée).
  final ValueChanged<String> surLien;

  /// Mini-fiche montrée au survol d'un lien (appui long sur mobile) ;
  /// `null` : pas d'aperçu.
  final Widget Function(String nom)? apercuLien;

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
  State<ApercuMarkdown> createState() => _ApercuMarkdownState();
}

class _ApercuMarkdownState extends State<ApercuMarkdown> {
  OverlayEntry? _entree;
  Timer? _minuteurAppui;

  /// Aperçu ouvert par un appui long : il reste jusqu'au prochain toucher.
  bool _parAppui = false;

  @override
  void dispose() {
    _minuteurAppui?.cancel();
    _fermer();
    super.dispose();
  }

  void _fermer() {
    _entree?.remove();
    _entree = null;
    _parAppui = false;
  }

  void _montrer(String cible, Offset global, {required bool parAppui}) {
    final Widget Function(String nom)? construire = widget.apercuLien;
    final OverlayState? overlay = Overlay.maybeOf(context);
    if (construire == null || overlay == null || !mounted) return;
    _fermer();
    _parAppui = parAppui;
    final RenderBox boite = overlay.context.findRenderObject()! as RenderBox;
    final Offset local = boite.globalToLocal(global);
    final Size taille = boite.size;
    // Sous le pointeur, ou au-dessus s'il est trop bas.
    const double largeur = 330;
    const double hauteur = 220;
    final double gauche = (local.dx - 24).clamp(
      Espacements.s,
      (taille.width - largeur).clamp(Espacements.s, double.infinity),
    );
    final bool dessous = local.dy + 20 + hauteur < taille.height;
    _entree = OverlayEntry(
      builder: (BuildContext _) => Stack(
        children: <Widget>[
          if (parAppui)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _fermer,
              ),
            ),
          Positioned(
            left: gauche,
            top: dessous ? local.dy + 20 : null,
            bottom: dessous ? null : taille.height - local.dy + 12,
            child: IgnorePointer(
              ignoring: !parAppui,
              child: GestureDetector(
                onTap: () {
                  _fermer();
                  widget.surLien(cible);
                },
                child: construire(cible),
              ),
            ),
          ),
        ],
      ),
    );
    overlay.insert(_entree!);
  }

  void _survol(String cible, Offset global) =>
      _montrer(cible, global, parAppui: false);

  void _finSurvol() {
    if (!_parAppui) _fermer();
  }

  void _appuiDebut(String cible, Offset global) {
    _minuteurAppui?.cancel();
    _minuteurAppui = Timer(
      ApercuMarkdown.dureeAppuiLong,
      () => _montrer(cible, global, parAppui: true),
    );
  }

  void _appuiFin(String cible) {
    final Timer? t = _minuteurAppui;
    _minuteurAppui = null;
    if (t != null && t.isActive) {
      t.cancel();
      _fermer();
      widget.surLien(cible);
    }
    // Sinon l'aperçu vient de s'ouvrir par l'appui long : il reste.
  }

  void _appuiAnnule() {
    _minuteurAppui?.cancel();
    _minuteurAppui = null;
  }

  @override
  Widget build(BuildContext context) => Markdown(
    data: widget.texte,
    styleSheet: ApercuMarkdown.feuille(context),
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
        existe: widget.existe,
        surLien: widget.surLien,
        surSurvol: widget.apercuLien == null ? null : _survol,
        surFinSurvol: _finSurvol,
        surAppuiDebut: widget.apercuLien == null ? null : _appuiDebut,
        surAppuiFin: _appuiFin,
        surAppuiAnnule: _appuiAnnule,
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
///
/// (Les reconnaisseurs sont recréés à chaque construction de l'aperçu,
/// comme ceux des liens de flutter_markdown.)
class ConstructeurWikilien extends MarkdownElementBuilder {
  new({
    required this.couleurs,
    required this.existe,
    required this.surLien,
    this.surSurvol,
    this.surFinSurvol,
    this.surAppuiDebut,
    this.surAppuiFin,
    this.surAppuiAnnule,
    this.discret = false,
  });

  final ColorScheme couleurs;

  /// Lien discret (mode lecture « livre ») : couleur du texte, souligné
  /// en pointillés fins ; un lien cassé n'est plus signalé.
  final bool discret;
  final bool Function(String nom) existe;
  final ValueChanged<String> surLien;

  /// Pointeur sur le lien (aperçu au survol).
  final void Function(String cible, Offset global)? surSurvol;
  final VoidCallback? surFinSurvol;

  /// Appui : un appui long ouvre l'aperçu, un appui court le lien. Sans
  /// [surAppuiDebut], un appui ouvre simplement le lien.
  final void Function(String cible, Offset global)? surAppuiDebut;
  final ValueChanged<String>? surAppuiFin;
  final VoidCallback? surAppuiAnnule;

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
        style: discret
            ? base.copyWith(
                decoration: casse
                    ? TextDecoration.none
                    : TextDecoration.underline,
                decorationStyle: TextDecorationStyle.dotted,
                decorationColor: couleurs.primary.withValues(alpha: 0.7),
              )
            : base.copyWith(
                color: casse ? couleurs.error : couleurs.primary,
                fontWeight: FontWeight.w600,
                backgroundColor: casse
                    ? null
                    : couleurs.primary.withValues(alpha: 0.13),
                decoration: casse
                    ? TextDecoration.underline
                    : TextDecoration.none,
                decorationStyle: TextDecorationStyle.dashed,
                decorationColor: couleurs.error,
              ),
        recognizer: _reconnaisseur(cible),
        onEnter: switch (surSurvol) {
          final void Function(String, Offset) f => (PointerEnterEvent e) => f(
            cible,
            e.position,
          ),
          null => null,
        },
        onExit: (PointerExitEvent _) => surFinSurvol?.call(),
      ),
    );
  }

  TapGestureRecognizer _reconnaisseur(String cible) {
    final void Function(String, Offset)? debut = surAppuiDebut;
    if (debut == null) {
      return TapGestureRecognizer()..onTap = () => surLien(cible);
    }
    return TapGestureRecognizer()
      ..onTapDown = ((TapDownDetails d) => debut(cible, d.globalPosition))
      ..onTapUp = ((TapUpDetails _) => surAppuiFin?.call(cible))
      ..onTapCancel = (() => surAppuiAnnule?.call());
  }
}
