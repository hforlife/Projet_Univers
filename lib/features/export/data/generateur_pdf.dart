import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:markdown/markdown.dart' as md;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/features/export/domain/document_fiche.dart';

/// Octets des polices du PDF (TrueType). Noto Sans couvre le français
/// et les lettres des langues ouest-africaines (ɛ, ɔ, ŋ…), absentes des
/// polices standard du PDF.
typedef PolicesPdf = ({ByteData normale, ByteData grasse, ByteData italique});

/// Fiche → PDF (A4), sans dépendance à Flutter : utilisable dans un
/// isolate ([genererEnArrierePlan]).
abstract final class GenerateurPdf {
  static Future<Uint8List> genererEnArrierePlan(
    DocumentFiche doc,
    PolicesPdf polices,
  ) => Isolate.run(() => generer(doc, polices));

  static Future<Uint8List> generer(DocumentFiche doc, PolicesPdf polices) {
    final pw.Font normale = pw.Font.ttf(polices.normale);
    final pw.Font grasse = pw.Font.ttf(polices.grasse);
    final pw.Font italique = pw.Font.ttf(polices.italique);
    final pw.ThemeData theme = pw.ThemeData.withFont(
      base: normale,
      bold: grasse,
      italic: italique,
      boldItalic: grasse,
    );
    final pw.Document pdf = pw.Document(
      title: doc.titre,
      creator: 'Projet Univers',
    );
    final ConvertisseurMarkdownPdf conv = ConvertisseurMarkdownPdf(doc.images);

    pdf.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.symmetric(horizontal: 56, vertical: 48),
          theme: theme,
        ),
        footer: (pw.Context c) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: <pw.Widget>[
            pw.Text(doc.pied, style: _petit),
            pw.Text('${c.pageNumber} / ${c.pagesCount}', style: _petit),
          ],
        ),
        build: (pw.Context c) => <pw.Widget>[
          pw.Text(
            doc.titre,
            style: const pw.TextStyle(
              fontSize: 26,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          if (doc.sousTitre.isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 4),
              child: pw.Text(
                doc.sousTitre,
                style: const pw.TextStyle(fontSize: 13, color: _gris),
              ),
            ),
          pw.SizedBox(height: 14),
          if (_image(doc.couverture) case final pw.ImageProvider image)
            pw.Container(
              alignment: pw.Alignment.centerLeft,
              margin: const pw.EdgeInsets.only(bottom: 14),
              child: pw.Image(image, height: 200),
            ),
          if (doc.champs.isNotEmpty) _tableau(doc.champs),
          if (doc.relations.isNotEmpty) ...<pw.Widget>[
            _intertitre(doc.libelleRelations),
            _tableau(doc.relations),
          ],
          if (doc.tags.isNotEmpty) ...<pw.Widget>[
            _intertitre(doc.libelleTags),
            pw.Text(doc.tags.map((String t) => '#$t').join('   ')),
          ],
          if (doc.champs.isNotEmpty ||
              doc.relations.isNotEmpty ||
              doc.tags.isNotEmpty)
            pw.Divider(height: 28, color: _filet),
          ...conv.blocs(conv.analyser(doc.corps)),
        ],
      ),
    );
    return pdf.save();
  }

  static const PdfColor _gris = PdfColor.fromInt(0xFF5F6368);
  static const PdfColor _filet = PdfColor.fromInt(0xFFD0D4D9);
  static const pw.TextStyle _petit = pw.TextStyle(fontSize: 8, color: _gris);

  static pw.Widget _intertitre(String texte) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
    child: pw.Text(
      texte,
      style: const pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
    ),
  );

  static pw.Widget _tableau(List<(String, String)> lignes) => pw.Table(
    columnWidths: const <int, pw.TableColumnWidth>{
      0: pw.FlexColumnWidth(),
      1: pw.FlexColumnWidth(2.4),
    },
    children: <pw.TableRow>[
      for (final (String libelle, String valeur) in lignes)
        pw.TableRow(
          verticalAlignment: pw.TableCellVerticalAlignment.top,
          children: <pw.Widget>[
            pw.Padding(
              padding: const pw.EdgeInsets.only(right: 12, bottom: 4),
              child: pw.Text(
                libelle,
                style: const pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  color: _gris,
                ),
              ),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4),
              child: pw.Text(valeur),
            ),
          ],
        ),
    ],
  );

  /// Image décodable par le PDF (PNG, JPEG…), sinon `null`.
  static pw.ImageProvider? _image(Uint8List? octets) {
    if (octets == null || octets.isEmpty) return null;
    try {
      return pw.MemoryImage(octets);
    } on Object {
      return null; // Format non pris en charge (SVG, WebP…).
    }
  }
}

/// Texte imprimé à la place d'un lien : son alias, sinon
/// « Fiche › Section ».
String texteDuLien(LienTrouve l) =>
    l.alias ??
    (l.section == null
        ? l.cible
        : '${l.cible.isEmpty ? '' : '${l.cible} › '}${l.section}');

/// Markdown (CommonMark + GFM) → widgets PDF.
class ConvertisseurMarkdownPdf {
  new(this.images, {this.taille = 11, this.decalageTitres = 0});

  final Map<String, Uint8List> images;

  /// Corps du texte, en points.
  final double taille;

  /// Niveaux ajoutés aux titres du texte (1 : `#` devient un titre de
  /// niveau 2, sous le titre du chapitre).
  final int decalageTitres;

  static const PdfColor _fondCode = PdfColor.fromInt(0xFFF1F3F4);
  static const PdfColor _bordCitation = PdfColor.fromInt(0xFFB0B6BD);
  static const PdfColor _lien = PdfColor.fromInt(0xFF1A5FB4);

  /// Les liens `[[…]]` deviennent leur texte affiché ; les intégrations
  /// d'images (`![[carte.png]]`) deviennent des images Markdown.
  List<md.Node> analyser(String corps) {
    final (String texte, _) = Wikilien.reecrireEnTexte(
      corps,
      (LienTrouve l) => l.integration && images.containsKey(l.cible)
          ? '![${l.alias ?? l.cible}](<${l.cible}>)'
          : _echapper(texteDuLien(l)),
    );
    final md.Document doc = md.Document(
      extensionSet: md.ExtensionSet.gitHubFlavored,
      encodeHtml: false,
    );
    return doc.parseLines(
      texte
          // Caractères de contrôle : sans glyphe, ils s'imprimeraient en carré.
          .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '')
          .replaceAll('\r\n', '\n')
          .split('\n'),
    );
  }

  static String _echapper(String t) =>
      t.replaceAllMapped(RegExp(r'([\\`*_\[\]<>])'), (Match m) => '\\${m[1]}');

  List<pw.Widget> blocs(List<md.Node> noeuds, {int profondeur = 0}) {
    final List<pw.Widget> sortie = <pw.Widget>[];
    for (final md.Node n in noeuds) {
      sortie.addAll(_bloc(n, profondeur));
    }
    return sortie;
  }

  List<pw.Widget> _bloc(md.Node n, int profondeur) {
    if (n is md.Text) {
      if (n.text.trim().isEmpty) return const <pw.Widget>[];
      return <pw.Widget>[
        _paragraphe(<md.Node>[n]),
      ];
    }
    if (n is! md.Element) return const <pw.Widget>[];
    final List<md.Node> enfants = n.children ?? const <md.Node>[];
    switch (n.tag) {
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        final int niveau = (int.parse(n.tag.substring(1)) + decalageTitres)
            .clamp(1, 6);
        final double k = taille / 11;
        final List<double> tailles = <double>[
          for (final double t in <double>[20, 17, 15, 13, 12, 11]) t * k,
        ];
        return <pw.Widget>[
          pw.Padding(
            padding: pw.EdgeInsets.only(top: niveau <= 2 ? 14 : 10, bottom: 6),
            child: pw.RichText(
              text: pw.TextSpan(
                children: _enLigne(
                  enfants,
                  pw.TextStyle(
                    fontSize: tailles[niveau - 1],
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ];
      case 'p':
        return _paragrapheAvecImages(enfants);
      case 'ul' || 'ol':
        return <pw.Widget>[_liste(n, profondeur)];
      case 'blockquote':
        return <pw.Widget>[
          pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 8),
            padding: const pw.EdgeInsets.only(left: 10),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                left: pw.BorderSide(color: _bordCitation, width: 3),
              ),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: blocs(enfants, profondeur: profondeur),
            ),
          ),
        ];
      case 'pre':
        return <pw.Widget>[
          pw.Container(
            width: double.infinity,
            margin: const pw.EdgeInsets.only(bottom: 8),
            padding: const pw.EdgeInsets.all(8),
            color: _fondCode,
            child: pw.Text(
              n.textContent.trimRight(),
              style: pw.TextStyle(fontSize: taille * 0.82),
            ),
          ),
        ];
      case 'hr':
        return <pw.Widget>[pw.Divider(height: 20, color: _bordCitation)];
      case 'table':
        return <pw.Widget>[_tableau(n)];
      case 'img':
        return <pw.Widget>[?_imageMd(n)];
      default:
        // Balise HTML, notes de bas de page… : on garde le texte.
        if (enfants.any((md.Node e) => e is md.Element && _estBloc(e.tag))) {
          return blocs(enfants, profondeur: profondeur);
        }
        return <pw.Widget>[_paragraphe(enfants)];
    }
  }

  static bool _estBloc(String tag) => const <String>{
    'p', 'ul', 'ol', 'li', 'blockquote', 'pre', 'hr', 'table', 'h1', 'h2', //
    'h3', 'h4', 'h5', 'h6', 'section', 'div',
  }.contains(tag);

  /// Paragraphe ; ses images sont posées en dessous, à leur taille.
  List<pw.Widget> _paragrapheAvecImages(List<md.Node> enfants) {
    final List<md.Node> texte = <md.Node>[];
    final List<pw.Widget> imagesBloc = <pw.Widget>[];
    for (final md.Node e in enfants) {
      if (e is md.Element && e.tag == 'img') {
        if (_imageMd(e) case final pw.Widget w) imagesBloc.add(w);
        texte.add(md.Text(''));
      } else {
        texte.add(e);
      }
    }
    final bool vide = texte.every((md.Node e) => e.textContent.trim().isEmpty);
    return <pw.Widget>[if (!vide) _paragraphe(texte), ...imagesBloc];
  }

  pw.Widget? _imageMd(md.Element img) {
    final String src = Uri.decodeFull(img.attributes['src'] ?? '');
    final pw.ImageProvider? image = GenerateurPdf._image(images[src]);
    if (image == null) {
      final String alt = img.attributes['alt'] ?? src;
      return alt.isEmpty ? null : _paragraphe(<md.Node>[md.Text('[$alt]')]);
    }
    return pw.Container(
      alignment: pw.Alignment.center,
      margin: const pw.EdgeInsets.symmetric(vertical: 6),
      // Taille naturelle (96 points par pouce), au plus 260 pt de haut :
      // une petite image n'est pas agrandie.
      child: pw.Image(
        image,
        height: image.height == null
            ? 260
            : math.min(260, image.height! * 0.75),
      ),
    );
  }

  pw.Widget _paragraphe(List<md.Node> enfants) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 8),
    child: pw.RichText(
      textAlign: pw.TextAlign.justify,
      text: pw.TextSpan(
        children: _enLigne(
          enfants,
          pw.TextStyle(fontSize: taille, lineSpacing: taille * 0.25),
        ),
      ),
    ),
  );

  pw.Widget _liste(md.Element liste, int profondeur) {
    final bool numerotee = liste.tag == 'ol';
    final int debut = int.tryParse(liste.attributes['start'] ?? '') ?? 1;
    int i = 0;
    return pw.Padding(
      padding: pw.EdgeInsets.only(left: profondeur == 0 ? 4 : 14, bottom: 6),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: <pw.Widget>[
          for (final md.Node li in liste.children ?? const <md.Node>[])
            if (li is md.Element && li.tag == 'li')
              _element(li, numerotee ? '${debut + i++}.' : '•', profondeur),
        ],
      ),
    );
  }

  pw.Widget _element(md.Element li, String puce, int profondeur) {
    final List<md.Node> enfants = li.children ?? const <md.Node>[];
    String marque = puce;
    final List<md.Node> contenu = <md.Node>[];
    for (final md.Node e in enfants) {
      // Case à cocher GFM.
      if (e is md.Element && e.tag == 'input') {
        marque = e.attributes['checked'] != null ? '[x]' : '[ ]';
      } else {
        contenu.add(e);
      }
    }
    final bool enBlocs = contenu.any(
      (md.Node e) => e is md.Element && _estBloc(e.tag),
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 2),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: <pw.Widget>[
          pw.SizedBox(width: 20, child: pw.Text(marque)),
          pw.Expanded(
            child: enBlocs
                ? pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: blocs(contenu, profondeur: profondeur + 1),
                  )
                : pw.RichText(
                    text: pw.TextSpan(
                      children: _enLigne(
                        contenu,
                        pw.TextStyle(fontSize: taille),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  pw.Widget _tableau(md.Element table) {
    final List<md.Element> lignes = <md.Element>[];
    void collecter(md.Node n) {
      if (n is! md.Element) return;
      if (n.tag == 'tr') {
        lignes.add(n);
      } else {
        (n.children ?? const <md.Node>[]).forEach(collecter);
      }
    }

    collecter(table);
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 8),
      child: pw.Table(
        border: pw.TableBorder.all(color: _bordCitation, width: 0.5),
        children: <pw.TableRow>[
          for (final md.Element tr in lignes)
            pw.TableRow(
              children: <pw.Widget>[
                for (final md.Node cellule in tr.children ?? const <md.Node>[])
                  if (cellule is md.Element)
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(4),
                      child: pw.RichText(
                        text: pw.TextSpan(
                          children: _enLigne(
                            cellule.children ?? const <md.Node>[],
                            pw.TextStyle(
                              fontSize: taille * 0.9,
                              fontWeight: cellule.tag == 'th'
                                  ? pw.FontWeight.bold
                                  : pw.FontWeight.normal,
                            ),
                          ),
                        ),
                      ),
                    ),
              ],
            ),
        ],
      ),
    );
  }

  List<pw.InlineSpan> _enLigne(List<md.Node> noeuds, pw.TextStyle style) {
    final List<pw.InlineSpan> spans = <pw.InlineSpan>[];
    for (final md.Node n in noeuds) {
      if (n is md.Text) {
        // Saut de ligne du source = espace (Markdown) ; les vrais sauts
        // de ligne sont des éléments `br`.
        spans.add(
          pw.TextSpan(text: n.text.replaceAll('\n', ' '), style: style),
        );
        continue;
      }
      if (n is! md.Element) continue;
      final List<md.Node> enfants = n.children ?? const <md.Node>[];
      switch (n.tag) {
        case 'strong':
          spans.addAll(
            _enLigne(enfants, style.copyWith(fontWeight: pw.FontWeight.bold)),
          );
        case 'em':
          spans.addAll(
            _enLigne(enfants, style.copyWith(fontStyle: pw.FontStyle.italic)),
          );
        case 'del':
          spans.addAll(
            _enLigne(
              enfants,
              style.copyWith(decoration: pw.TextDecoration.lineThrough),
            ),
          );
        case 'code':
          spans.add(
            pw.TextSpan(
              text: n.textContent,
              style: style.copyWith(
                background: const pw.BoxDecoration(color: _fondCode),
              ),
            ),
          );
        case 'a' when (n.attributes['href'] ?? '').startsWith('#fnref'):
          // Retour à l'appel de note : sans objet sur papier.
          break;
        case 'a'
            when !RegExp(
              '^(https?://|mailto:)',
              caseSensitive: false,
            ).hasMatch(n.attributes['href'] ?? ''):
          // Ancre ou fichier du coffre : simple texte sur papier.
          spans.addAll(_enLigne(enfants, style));
        case 'a':
          spans.addAll(
            _enLigne(
              enfants,
              style.copyWith(
                color: _lien,
                decoration: pw.TextDecoration.underline,
              ),
            ),
          );
        case 'br':
          spans.add(pw.TextSpan(text: '\n', style: style));
        case 'img':
          final String alt = n.attributes['alt'] ?? '';
          if (alt.isNotEmpty) {
            spans.add(pw.TextSpan(text: '[$alt]', style: style));
          }
        default:
          spans.addAll(_enLigne(enfants, style));
      }
    }
    return spans;
  }
}
