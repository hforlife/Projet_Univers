import 'dart:typed_data';

import 'package:markdown/markdown.dart' as md;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:projet_univers/features/export/data/generateur_pdf.dart';

/// Guide du débutant (GUIDE.md et ses captures) → PDF A4, sans
/// dépendance à Flutter : utilisé par l'appli (« Enregistrer en PDF ») et
/// par tool/guide_test.dart (PDF publié avec chaque version).
abstract final class GuidePdf {
  /// Fichier Markdown du guide, livré dans les ressources de l'appli.
  static const String source = 'GUIDE.md';

  /// Images citées par [markdown] (`![légende](chemin)`), dans l'ordre.
  static List<String> images(String markdown) => <String>{
    for (final RegExpMatch m in RegExp(
      r'!\[[^\]]*\]\(([^)\s]+)\)',
    ).allMatches(markdown))
      m[1]!,
  }.toList();

  /// Le PDF : une page de titre, puis le guide (pied : [pied] et numéro
  /// de page).
  static Future<Uint8List> generer({
    required String markdown,
    required Map<String, Uint8List> images,
    required PolicesPdf polices,
    required String pied,
  }) {
    final pw.ThemeData theme = pw.ThemeData.withFont(
      base: pw.Font.ttf(polices.normale),
      bold: pw.Font.ttf(polices.grasse),
      italic: pw.Font.ttf(polices.italique),
      boldItalic: pw.Font.ttf(polices.grasse),
    );
    // Le titre `# …` passe sur la page de titre.
    final List<String> lignes = markdown.split('\n');
    final int iTitre = lignes.indexWhere((String l) => l.startsWith('# '));
    final String titre = iTitre < 0
        ? 'Guide'
        : lignes.removeAt(iTitre).substring(2).trim();
    final ConvertisseurMarkdownPdf conv = ConvertisseurMarkdownPdf(images);
    final List<md.Node> noeuds = conv.analyser(lignes.join('\n'));
    final pw.Document pdf = pw.Document(
      title: 'Projet Univers — $titre',
      creator: 'Projet Univers',
    );
    final pw.PageTheme page = pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.symmetric(horizontal: 56, vertical: 48),
      theme: theme,
    );
    pdf
      ..addPage(
        pw.Page(
          pageTheme: page,
          build: (pw.Context c) => pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: <pw.Widget>[
              pw.Text(
                'Projet Univers',
                style: const pw.TextStyle(fontSize: 16, color: _accent),
              ),
              pw.SizedBox(height: 8),
              pw.Text(
                titre,
                style: const pw.TextStyle(
                  fontSize: 34,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 12),
              pw.Container(width: 64, height: 3, color: _accent),
              pw.SizedBox(height: 12),
              pw.Text(pied, style: const pw.TextStyle(color: _gris)),
            ],
          ),
        ),
      )
      ..addPage(
        pw.MultiPage(
          pageTheme: page,
          footer: (pw.Context c) => pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: <pw.Widget>[
              pw.Text('Projet Univers — $titre', style: _petit),
              pw.Text('${c.pageNumber} / ${c.pagesCount}', style: _petit),
            ],
          ),
          build: (pw.Context c) => conv.blocs(noeuds),
        ),
      );
    return pdf.save();
  }

  static const PdfColor _accent = PdfColor.fromInt(0xFFC2571A);
  static const PdfColor _gris = PdfColor.fromInt(0xFF5F6368);
  static const pw.TextStyle _petit = pw.TextStyle(fontSize: 8, color: _gris);
}
