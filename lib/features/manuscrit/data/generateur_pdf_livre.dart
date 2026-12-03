import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:projet_univers/features/export/data/generateur_pdf.dart';
import 'package:projet_univers/features/manuscrit/domain/livre.dart';

/// Polices du livre (Noto Serif, TrueType).
typedef PolicesLivre = ({
  ByteData normale,
  ByteData grasse,
  ByteData italique,
  ByteData grasseItalique,
});

/// Manuscrit → PDF au format livre (A5, Noto Serif) : page de titre,
/// table des matières avec numéros de page et liens, un chapitre par page,
/// signets du lecteur PDF, numéros de page en bas.
abstract final class GenerateurPdfLivre {
  /// Entrées par page de table des matières.
  static const int entreesParPage = 18;

  static Future<Uint8List> generer(
    Livre livre,
    PolicesLivre polices, {
    Progression? progression,
  }) async {
    final pw.ThemeData theme = pw.ThemeData.withFont(
      base: pw.Font.ttf(polices.normale),
      bold: pw.Font.ttf(polices.grasse),
      italic: pw.Font.ttf(polices.italique),
      boldItalic: pw.Font.ttf(polices.grasseItalique),
    );
    final pw.Document pdf = pw.Document(
      title: livre.titre,
      author: livre.auteur,
      creator: 'Projet Univers',
    );
    final pw.PageTheme page = pw.PageTheme(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.fromLTRB(46, 50, 46, 40),
      theme: theme,
    );
    final int n = livre.chapitres.length;
    final ConvertisseurMarkdownPdf conv = ConvertisseurMarkdownPdf(
      livre.images,
      taille: 10.5,
      decalageTitres: 1,
    );

    // 1. Page de titre.
    pdf.addPage(pw.Page(pageTheme: page, build: (_) => _pageTitre(livre)));

    // 2. Pages réservées à la table des matières, remplie à la fin
    //    (les numéros de page ne sont connus qu'après les chapitres).
    final int pagesTable = n == 0 ? 1 : (n / entreesParPage).ceil();
    for (int i = 0; i < pagesTable; i++) {
      pdf.addPage(pw.Page(pageTheme: page, build: (_) => pw.SizedBox()));
    }

    // 3. Chapitres, chacun sur une nouvelle page.
    final List<int> debuts = List<int>.filled(n, 0);
    for (int i = 0; i < n; i++) {
      final String titre = _titre(livre, i);
      pdf.addPage(
        pw.MultiPage(
          pageTheme: page,
          footer: (pw.Context c) =>
              pw.Center(child: pw.Text('${c.pageNumber}', style: _petit)),
          build: (pw.Context c) => <pw.Widget>[
            pw.Builder(
              builder: (pw.Context c) {
                debuts[i] = c.pageNumber;
                return pw.Outline(
                  name: 'chapitre-$i',
                  title: titre,
                  child: pw.Container(
                    width: double.infinity,
                    margin: const pw.EdgeInsets.only(top: 40, bottom: 28),
                    child: pw.Text(
                      titre,
                      textAlign: pw.TextAlign.center,
                      style: const pw.TextStyle(
                        fontSize: 17,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                );
              },
            ),
            ...conv.blocs(conv.analyser(livre.chapitres[i].corps)),
          ],
        ),
      );
      progression?.call((i + 1) / (n + 1));
    }

    // 4. Table des matières, à sa place (page 2).
    for (int t = 0; t < pagesTable; t++) {
      final int debut = t * entreesParPage;
      final int fin = (debut + entreesParPage).clamp(0, n);
      pdf.editPage(
        1 + t,
        pw.Page(
          pageTheme: page,
          build: (_) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: <pw.Widget>[
              if (t == 0)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 30, bottom: 26),
                  child: pw.Text(
                    livre.libelles.tableDesMatieres,
                    textAlign: pw.TextAlign.center,
                    style: const pw.TextStyle(
                      fontSize: 15,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              for (int i = debut; i < fin; i++)
                pw.Link(
                  destination: 'chapitre-$i',
                  child: pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 7),
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: <pw.Widget>[
                        pw.Expanded(
                          child: pw.Text(
                            _titre(livre, i),
                            style: const pw.TextStyle(fontSize: 10.5),
                          ),
                        ),
                        pw.SizedBox(width: 12),
                        pw.Text(
                          '${debuts[i]}',
                          style: const pw.TextStyle(fontSize: 10.5),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    final Uint8List octets = await pdf.save();
    progression?.call(1);
    return octets;
  }

  static const PdfColor _gris = PdfColor.fromInt(0xFF5F6368);
  static const pw.TextStyle _petit = pw.TextStyle(fontSize: 8.5, color: _gris);

  static String _titre(Livre l, int i) {
    final String t = l.chapitres[i].titre.trim();
    return t.isEmpty ? '${l.libelles.chapitre} ${i + 1}' : t;
  }

  static pw.Widget _pageTitre(Livre l) {
    final String? sous = l.sousTitre;
    final String? auteur = l.auteur;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: <pw.Widget>[
        pw.Spacer(),
        pw.Text(
          l.titre,
          textAlign: pw.TextAlign.center,
          style: const pw.TextStyle(
            fontSize: 26,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        if (sous != null)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 12),
            child: pw.Text(
              sous,
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(
                fontSize: 13,
                fontStyle: pw.FontStyle.italic,
              ),
            ),
          ),
        pw.Spacer(),
        if (auteur != null)
          pw.Text(
            auteur,
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 13),
          ),
        pw.Spacer(),
      ],
    );
  }
}
