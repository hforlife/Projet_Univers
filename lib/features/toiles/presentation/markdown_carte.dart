import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';

/// Markdown d'une carte texte → texte enrichi, pour le dessin de la toile
/// (sous-ensemble courant : titres, listes, citations, gras, italique,
/// barré, code, et `[[liens]]` colorés).
abstract final class MarkdownCarte {
  static final RegExp _enLigne = RegExp(
    r'\*\*(.+?)\*\*|__(.+?)__|\*(.+?)\*|_(.+?)_|~~(.+?)~~|`([^`]+)`'
    r'|!?\[\[([^\[\]\n]+?)\]\]',
  );

  static TextSpan versSpan(String texte, TextStyle base, PaletteUnivers p) {
    final List<InlineSpan> lignes = <InlineSpan>[];
    final List<String> source = texte.replaceAll('\r\n', '\n').split('\n');
    for (int i = 0; i < source.length; i++) {
      String l = source[i];
      TextStyle s = base;
      String prefixe = '';
      if (RegExp(r'^#{1,6}\s').hasMatch(l)) {
        final int niveau = RegExp('^#+').firstMatch(l)![0]!.length;
        l = l.substring(niveau).trimLeft();
        s = base.copyWith(
          fontFamily: Polices.titres,
          fontWeight: FontWeight.w700,
          fontSize: (base.fontSize ?? 15) * (niveau == 1 ? 1.6 : 1.3),
          color: niveau == 1 ? p.texte : p.or,
        );
      } else if (RegExp(r'^\s*[-*+]\s').hasMatch(l)) {
        prefixe = '•  ';
        l = l.replaceFirst(RegExp(r'^\s*[-*+]\s'), '');
      } else if (l.startsWith('>')) {
        l = l.replaceFirst(RegExp(r'^>\s?'), '');
        s = base.copyWith(fontStyle: FontStyle.italic, color: p.texteDiscret);
      }
      if (i > 0) lignes.add(TextSpan(text: '\n', style: base));
      if (prefixe.isNotEmpty) {
        lignes.add(
          TextSpan(
            text: prefixe,
            style: s.copyWith(color: p.or),
          ),
        );
      }
      lignes.addAll(_enLigneVers(l, s, p));
    }
    return TextSpan(style: base, children: lignes);
  }

  static List<InlineSpan> _enLigneVers(
    String texte,
    TextStyle s,
    PaletteUnivers p,
  ) {
    final List<InlineSpan> morceaux = <InlineSpan>[];
    int curseur = 0;
    for (final RegExpMatch m in _enLigne.allMatches(texte)) {
      if (m.start > curseur) {
        morceaux.add(TextSpan(text: texte.substring(curseur, m.start)));
      }
      final (String t, TextStyle st) = switch (m) {
        _ when m[1] != null || m[2] != null => (
          m[1] ?? m[2]!,
          const TextStyle(fontWeight: FontWeight.w700),
        ),
        _ when m[3] != null || m[4] != null => (
          m[3] ?? m[4]!,
          const TextStyle(fontStyle: FontStyle.italic),
        ),
        _ when m[5] != null => (
          m[5]!,
          const TextStyle(decoration: TextDecoration.lineThrough),
        ),
        _ when m[6] != null => (
          m[6]!,
          TextStyle(
            fontFamily: 'monospace',
            backgroundColor: p.surfacePlusHaute,
          ),
        ),
        _ => (
          _affichageLien(m[7]!),
          TextStyle(
            color: p.or,
            decoration: TextDecoration.underline,
            decorationColor: p.or,
          ),
        ),
      };
      morceaux.add(TextSpan(text: t, style: st));
      curseur = m.end;
    }
    if (curseur < texte.length) {
      morceaux.add(TextSpan(text: texte.substring(curseur)));
    }
    return <InlineSpan>[TextSpan(style: s, children: morceaux)];
  }

  /// `Cible#Section|Alias` → texte affiché.
  static String _affichageLien(String contenu) {
    final int barre = contenu.indexOf('|');
    if (barre >= 0) return contenu.substring(barre + 1);
    return contenu.replaceFirst('#', ' › ');
  }
}
