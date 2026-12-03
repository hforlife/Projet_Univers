// Fichier de gabarits XML : les morceaux de texte se suivent sans espace
// et certaines lignes de styles dépassent 80 colonnes.
// ignore_for_file: missing_whitespace_between_adjacent_strings, lines_longer_than_80_chars

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:projet_univers/features/manuscrit/data/markdown_livre.dart';
import 'package:projet_univers/features/manuscrit/domain/livre.dart';

/// Manuscrit → DOCX (Office Open XML) : page de titre, table des matières
/// (champ Word, préremplie avec les titres), un chapitre par page, styles
/// nommés (Titre 1, Citation…), numéros de page en pied de page.
///
/// Word et LibreOffice l'ouvrent ; à l'ouverture, Word propose de mettre
/// la table des matières à jour (numéros de page).
abstract final class GenerateurDocx {
  static Uint8List generer(Livre livre, {Progression? progression}) {
    final _Corps corps = _Corps(livre)
      ..pageTitre()
      ..tableDesMatieres();
    for (int i = 0; i < livre.chapitres.length; i++) {
      corps.chapitre(i);
      progression?.call((i + 1) / (livre.chapitres.length + 1));
    }
    final Archive a = Archive()
      ..add(ArchiveFile.string('[Content_Types].xml', _types))
      ..add(ArchiveFile.string('_rels/.rels', _relsRacine))
      ..add(ArchiveFile.string('docProps/core.xml', _core(livre)))
      ..add(ArchiveFile.string('docProps/app.xml', _app))
      ..add(ArchiveFile.string('word/styles.xml', _styles))
      ..add(ArchiveFile.string('word/settings.xml', _settings))
      ..add(ArchiveFile.string('word/footer1.xml', _pied))
      ..add(ArchiveFile.string('word/document.xml', corps.document()))
      ..add(
        ArchiveFile.string('word/_rels/document.xml.rels', corps.relations()),
      );
    for (final _Media m in corps.medias.values) {
      a.add(ArchiveFile.bytes('word/media/${m.nom}', m.octets));
    }
    final Uint8List octets = ZipEncoder().encodeBytes(a);
    progression?.call(1);
    return octets;
  }

  static const String _ns =
      'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/'
      'relationships"';

  static const String _types =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/'
      'content-types">'
      '<Default Extension="rels" ContentType="application/'
      'vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Default Extension="png" ContentType="image/png"/>'
      '<Default Extension="jpg" ContentType="image/jpeg"/>'
      '<Default Extension="gif" ContentType="image/gif"/>'
      '<Override PartName="/word/document.xml" ContentType="application/'
      'vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '<Override PartName="/word/styles.xml" ContentType="application/'
      'vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
      '<Override PartName="/word/settings.xml" ContentType="application/'
      'vnd.openxmlformats-officedocument.wordprocessingml.settings+xml"/>'
      '<Override PartName="/word/footer1.xml" ContentType="application/'
      'vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"/>'
      '<Override PartName="/docProps/core.xml" ContentType="application/'
      'vnd.openxmlformats-package.core-properties+xml"/>'
      '<Override PartName="/docProps/app.xml" ContentType="application/'
      'vnd.openxmlformats-officedocument.extended-properties+xml"/>'
      '</Types>';

  static const String _relsRacine =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/'
      'relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/'
      'officeDocument/2006/relationships/officeDocument" '
      'Target="word/document.xml"/>'
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/'
      'package/2006/relationships/metadata/core-properties" '
      'Target="docProps/core.xml"/>'
      '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/'
      'officeDocument/2006/relationships/extended-properties" '
      'Target="docProps/app.xml"/>'
      '</Relationships>';

  static String _core(Livre l) {
    final DateTime d = (l.date ?? DateTime.now()).toUtc();
    final String date = '${d.toIso8601String().split('.').first}Z';
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/'
        'package/2006/metadata/core-properties" '
        'xmlns:dc="http://purl.org/dc/elements/1.1/" '
        'xmlns:dcterms="http://purl.org/dc/terms/" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
        '<dc:title>${MarkdownLivre.xml(l.titre)}</dc:title>'
        '${l.auteur == null ? '' : '<dc:creator>${MarkdownLivre.xml(l.auteur!)}</dc:creator>'}'
        '<dc:language>${MarkdownLivre.xml(l.langue)}</dc:language>'
        '<dcterms:created xsi:type="dcterms:W3CDTF">$date</dcterms:created>'
        '<dcterms:modified xsi:type="dcterms:W3CDTF">$date</dcterms:modified>'
        '</cp:coreProperties>';
  }

  static const String _app =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/'
      '2006/extended-properties"><Application>Projet Univers</Application>'
      '</Properties>';

  static const String _settings =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<w:settings $_ns><w:defaultTabStop w:val="709"/>'
      '<w:characterSpacingControl w:val="doNotCompress"/>'
      '<w:updateFields w:val="true"/></w:settings>';

  static const String _pied =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<w:ftr $_ns><w:p><w:pPr><w:pStyle w:val="Pied"/></w:pPr>'
      '<w:r><w:fldChar w:fldCharType="begin"/></w:r>'
      '<w:r><w:instrText xml:space="preserve"> PAGE </w:instrText></w:r>'
      '<w:r><w:fldChar w:fldCharType="separate"/></w:r>'
      '<w:r><w:t>1</w:t></w:r>'
      '<w:r><w:fldChar w:fldCharType="end"/></w:r></w:p></w:ftr>';

  /// Style de paragraphe, éléments dans l'ordre du schéma OOXML.
  static String _styleP(
    String id,
    String nom, {
    String? base = 'Normal',
    String? suivant,
    bool keepNext = false,
    bool sautPage = false,
    String? tabs,
    String? espacement,
    String? retrait = 'w:firstLine="0"',
    String? alignement,
    int? plan,
    String rPr = '',
  }) =>
      '<w:style w:type="paragraph" w:styleId="$id"><w:name w:val="$nom"/>'
      '${base == null ? '' : '<w:basedOn w:val="$base"/>'}'
      '${suivant == null ? '' : '<w:next w:val="$suivant"/>'}<w:qFormat/>'
      '<w:pPr>${keepNext ? '<w:keepNext/>' : ''}'
      '${sautPage ? '<w:pageBreakBefore/>' : ''}${tabs ?? ''}'
      '${espacement == null ? '' : '<w:spacing $espacement/>'}'
      '${retrait == null ? '' : '<w:ind $retrait/>'}'
      '${alignement == null ? '' : '<w:jc w:val="$alignement"/>'}'
      '${plan == null ? '' : '<w:outlineLvl w:val="$plan"/>'}</w:pPr>'
      '${rPr.isEmpty ? '' : '<w:rPr>$rPr</w:rPr>'}</w:style>';

  static String _titre(int niveau, String espacement, String rPr) => _styleP(
    'Heading$niveau',
    'heading $niveau',
    suivant: 'PremierParagraphe',
    keepNext: true,
    sautPage: niveau == 1,
    espacement: espacement,
    alignement: niveau == 1 ? 'center' : 'left',
    plan: niveau - 1,
    rPr: rPr,
  );

  static const String _bordure = 'w:val="single" w:sz="4" w:color="999999"';

  /// Styles nommés : l'auteur les retrouve et les modifie dans Word.
  static final String _styles =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<w:styles $_ns>'
      '<w:docDefaults><w:rPrDefault><w:rPr>'
      '<w:rFonts w:ascii="Georgia" w:hAnsi="Georgia" w:eastAsia="Georgia" '
      'w:cs="Georgia"/><w:sz w:val="24"/><w:szCs w:val="24"/>'
      '<w:lang w:val="fr-FR"/></w:rPr></w:rPrDefault>'
      '<w:pPrDefault><w:pPr><w:spacing w:after="0" w:line="360" '
      'w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>'
      '${_styleP('Normal', 'Normal', base: null, retrait: 'w:firstLine="425"', alignement: 'both').replaceFirst('w:type="paragraph" ', 'w:type="paragraph" w:default="1" ')}'
      '${_styleP('PremierParagraphe', 'Premier paragraphe')}'
      '${_styleP('Title', 'Title', suivant: 'Normal', espacement: 'w:before="3600" w:after="480"', alignement: 'center', rPr: '<w:b/><w:sz w:val="56"/><w:szCs w:val="56"/>')}'
      '${_styleP('Subtitle', 'Subtitle', espacement: 'w:after="240"', alignement: 'center', rPr: '<w:i/><w:sz w:val="32"/>')}'
      '${_styleP('Auteur', 'Auteur', espacement: 'w:before="1200"', alignement: 'center', rPr: '<w:sz w:val="28"/>')}'
      '${_titre(1, 'w:before="2400" w:after="720"', '<w:b/><w:sz w:val="36"/><w:szCs w:val="36"/>')}'
      '${_titre(2, 'w:before="360" w:after="120"', '<w:b/><w:sz w:val="30"/>')}'
      '${_titre(3, 'w:before="240" w:after="120"', '<w:b/><w:sz w:val="26"/>')}'
      '${_titre(4, 'w:before="240" w:after="60"', '<w:b/><w:i/>')}'
      '${_styleP('Quote', 'Quote', espacement: 'w:before="120" w:after="120"', retrait: 'w:left="709" w:right="709" w:firstLine="0"', rPr: '<w:i/>')}'
      '${_styleP('Code', 'Code', espacement: 'w:before="120" w:after="120" w:line="240" w:lineRule="auto"', retrait: 'w:left="284" w:firstLine="0"', alignement: 'left', rPr: '<w:rFonts w:ascii="Courier New" w:hAnsi="Courier New" w:cs="Courier New"/><w:sz w:val="19"/>')}'
      '${_styleP('Liste', 'Liste', retrait: null, alignement: 'left')}'
      '${_styleP('Separateur', 'Séparateur', espacement: 'w:before="240" w:after="240"', alignement: 'center')}'
      '${_styleP('Image', 'Image', espacement: 'w:before="120" w:after="120"', alignement: 'center')}'
      '${_styleP('Tableau', 'Tableau', espacement: 'w:line="240" w:lineRule="auto"', alignement: 'left', rPr: '<w:sz w:val="20"/>')}'
      '${_styleP('TOCHeading', 'TOC Heading', suivant: 'Normal', sautPage: true, espacement: 'w:before="1200" w:after="480"', alignement: 'center', rPr: '<w:b/><w:sz w:val="32"/>')}'
      '${_styleP('TOC1', 'toc 1', suivant: 'Normal', tabs: '<w:tabs><w:tab w:val="right" w:leader="dot" w:pos="9061"/></w:tabs>', espacement: 'w:after="80"', alignement: 'left')}'
      '${_styleP('Pied', 'Pied de page', alignement: 'center', rPr: '<w:sz w:val="20"/>')}'
      '<w:style w:type="character" w:styleId="Hyperlink">'
      '<w:name w:val="Hyperlink"/><w:rPr><w:color w:val="1A5FB4"/>'
      '<w:u w:val="single"/></w:rPr></w:style>'
      '<w:style w:type="table" w:styleId="Grille"><w:name w:val="Grille"/>'
      '<w:tblPr><w:tblBorders><w:top $_bordure/><w:left $_bordure/>'
      '<w:bottom $_bordure/><w:right $_bordure/><w:insideH $_bordure/>'
      '<w:insideV $_bordure/></w:tblBorders><w:tblCellMar><w:left w:w="80" '
      'w:type="dxa"/><w:right w:w="80" w:type="dxa"/></w:tblCellMar>'
      '</w:tblPr></w:style>'
      '</w:styles>';
}

class _Media {
  const new(this.nom, this.rid, this.octets, this.largeur, this.hauteur);
  final String nom;
  final String rid;
  final Uint8List octets;
  final int largeur;
  final int hauteur;
}

/// Mise en forme d'un passage.
typedef _Format = ({
  bool gras,
  bool italique,
  bool barre,
  bool code,
  String? lien,
});

const _Format _simple = (
  gras: false,
  italique: false,
  barre: false,
  code: false,
  lien: null,
);

_Format _avec(
  _Format f, {
  bool? gras,
  bool? italique,
  bool? barre,
  bool? code,
  String? lien,
}) => (
  gras: gras ?? f.gras,
  italique: italique ?? f.italique,
  barre: barre ?? f.barre,
  code: code ?? f.code,
  lien: lien ?? f.lien,
);

class _Corps {
  new(this.livre);

  final Livre livre;
  final StringBuffer b = StringBuffer();

  /// Cible d'image → média.
  final Map<String, _Media> medias = <String, _Media>{};

  /// Liens externes : adresse → identifiant de relation.
  final Map<String, String> liens = <String, String>{};
  int _idDessin = 0;

  /// Le prochain paragraphe suit un titre, une citation… : sans retrait.
  bool _premier = true;

  /// Largeur utile de la page (A4, marges de 2,5 cm), en EMU.
  static const int _largeurUtile = 5760720;

  String _titre(int i) {
    final String t = livre.chapitres[i].titre.trim();
    return t.isEmpty ? '${livre.libelles.chapitre} ${i + 1}' : t;
  }

  void pageTitre() {
    _para('Title', _run(livre.titre, _simple));
    if (livre.sousTitre case final String s) {
      _para('Subtitle', _run(s, _simple));
    }
    if (livre.auteur case final String a) _para('Auteur', _run(a, _simple));
  }

  void tableDesMatieres() {
    _para('TOCHeading', _run(livre.libelles.tableDesMatieres, _simple));
    const String debut =
        '<w:r><w:fldChar w:fldCharType="begin" w:dirty="true"/></w:r>'
        r'<w:r><w:instrText xml:space="preserve"> TOC \o "1-1" \h \z \u '
        '</w:instrText></w:r><w:r><w:fldChar w:fldCharType="separate"/></w:r>';
    const String fin = '<w:r><w:fldChar w:fldCharType="end"/></w:r>';
    final int n = livre.chapitres.length;
    if (n == 0) {
      _para('TOC1', '$debut$fin');
      return;
    }
    for (int i = 0; i < n; i++) {
      _para(
        'TOC1',
        '${i == 0 ? debut : ''}${_run(_titre(i), _simple)}'
            '${i == n - 1 ? fin : ''}',
      );
    }
  }

  void chapitre(int i) {
    _para('Heading1', _run(_titre(i), _simple));
    _premier = true;
    _blocs(
      MarkdownLivre.analyser(
        livre.chapitres[i].corps,
        livre.images.keys.toSet(),
      ),
    );
  }

  void _para(String style, String runs, {String proprietes = ''}) {
    b.write(
      '<w:p><w:pPr><w:pStyle w:val="$style"/>$proprietes</w:pPr>$runs</w:p>',
    );
  }

  String _run(String texte, _Format f) {
    // Ordre du schéma : rStyle, rFonts, b, i, strike.
    final String rPr =
        '${f.lien != null ? '<w:rStyle w:val="Hyperlink"/>' : ''}'
        '${f.code ? '<w:rFonts w:ascii="Courier New" w:hAnsi="Courier New"/>' : ''}'
        '${f.gras ? '<w:b/>' : ''}${f.italique ? '<w:i/>' : ''}'
        '${f.barre ? '<w:strike/>' : ''}';
    final StringBuffer s = StringBuffer();
    final List<String> lignes = texte.split('\n');
    for (int i = 0; i < lignes.length; i++) {
      if (i > 0) s.write('<w:br/>');
      if (lignes[i].isNotEmpty) {
        s.write(
          '<w:t xml:space="preserve">${MarkdownLivre.xml(lignes[i])}</w:t>',
        );
      }
    }
    return '<w:r>${rPr.isEmpty ? '' : '<w:rPr>$rPr</w:rPr>'}$s</w:r>';
  }

  static const Set<String> _balisesBloc = <String>{
    'p', 'ul', 'ol', 'blockquote', 'pre', 'hr', 'table', 'h1', 'h2', //
    'h3', 'h4', 'h5', 'h6', 'section', 'div',
  };

  void _blocs(List<md.Node> noeuds, {String style = 'Normal', int niveau = 0}) {
    for (final md.Node n in noeuds) {
      _bloc(n, style: style, niveau: niveau);
    }
  }

  String _styleCorps(String style) {
    if (style != 'Normal') return style;
    final bool p = _premier;
    _premier = false;
    return p ? 'PremierParagraphe' : 'Normal';
  }

  void _bloc(md.Node n, {required String style, required int niveau}) {
    if (n is md.Text) {
      if (n.text.trim().isNotEmpty) {
        _para(_styleCorps(style), _run(n.text, _simple));
      }
      return;
    }
    if (n is! md.Element) return;
    final List<md.Node> enfants = n.children ?? const <md.Node>[];
    switch (n.tag) {
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        final int h = (int.parse(n.tag.substring(1)) + 1).clamp(2, 4);
        _para('Heading$h', _enLigne(enfants, _simple));
        _premier = true;
      case 'p':
        _para(_styleCorps(style), _enLigne(enfants, _simple));
      case 'blockquote':
        _flux(enfants, style: 'Quote', niveau: niveau);
        _premier = true;
      case 'ul' || 'ol':
        _liste(n, niveau);
        _premier = true;
      case 'pre':
        _para('Code', _run(n.textContent.trimRight(), _simple));
        _premier = true;
      case 'hr':
        _para('Separateur', _run('*   *   *', _simple));
        _premier = true;
      case 'table':
        _tableau(n);
        _premier = true;
      case 'img':
        _para('Image', _enLigne(<md.Node>[n], _simple));
      default:
        _flux(enfants, style: style, niveau: niveau);
    }
  }

  /// Contenu mixte : blocs gardés, texte en ligne regroupé en paragraphes.
  void _flux(
    List<md.Node> enfants, {
    required String style,
    required int niveau,
    String? puce,
  }) {
    final List<md.Node> ligne = <md.Node>[];
    String? marque = puce;
    void vider() {
      final bool vide = ligne.every(
        (md.Node e) => e is md.Text && e.text.trim().isEmpty,
      );
      if (!vide || marque != null) {
        _paraListe(style, niveau, marque, _enLigne(ligne, _simple));
        marque = null;
      }
      ligne.clear();
    }

    for (final md.Node e in enfants) {
      if (e is md.Element && _balisesBloc.contains(e.tag)) {
        if (e.tag == 'p' && marque != null) {
          // Premier paragraphe d'un élément de liste : avec la puce.
          ligne.addAll(e.children ?? const <md.Node>[]);
          vider();
          continue;
        }
        vider();
        if (style == 'Liste' && e.tag == 'p') {
          _paraListe(style, niveau, null, _enLigne(e.children!, _simple));
        } else {
          _bloc(
            e,
            style: style,
            niveau: niveau + (e.tag == 'ul' || e.tag == 'ol' ? 1 : 0),
          );
        }
      } else {
        ligne.add(e);
      }
    }
    vider();
  }

  void _paraListe(String style, int niveau, String? puce, String runs) {
    if (style != 'Liste') {
      _para(style == 'Normal' ? _styleCorps(style) : style, runs);
      return;
    }
    final int gauche = 425 * (niveau + 1);
    _para(
      'Liste',
      '${puce == null ? '' : _run('$puce\u0009', _simple)}$runs',
      proprietes:
          '<w:ind w:left="$gauche" w:hanging="${puce == null ? 0 : 340}"/>',
    );
  }

  void _liste(md.Element liste, int niveau) {
    final bool numerotee = liste.tag == 'ol';
    int numero = int.tryParse(liste.attributes['start'] ?? '') ?? 1;
    for (final md.Node li in liste.children ?? const <md.Node>[]) {
      if (li is! md.Element || li.tag != 'li') continue;
      final List<md.Node> contenu = <md.Node>[];
      String puce = numerotee ? '${numero++}.' : '•';
      for (final md.Node e in li.children ?? const <md.Node>[]) {
        if (e is md.Element && e.tag == 'input') {
          puce = e.attributes['checked'] != null ? '☑' : '☐';
        } else {
          contenu.add(e);
        }
      }
      _flux(contenu, style: 'Liste', niveau: niveau, puce: puce);
    }
  }

  void _tableau(md.Element table) {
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
    final int colonnes = lignes.fold<int>(
      1,
      (int m, md.Element tr) => math.max(
        m,
        (tr.children ?? const <md.Node>[]).whereType<md.Element>().length,
      ),
    );
    final int largeur = 9061 ~/ colonnes;
    b
      ..write('<w:tbl><w:tblPr><w:tblStyle w:val="Grille"/>')
      ..write('<w:tblW w:w="0" w:type="auto"/><w:jc w:val="center"/>')
      ..write('</w:tblPr><w:tblGrid>');
    for (int i = 0; i < colonnes; i++) {
      b.write('<w:gridCol w:w="$largeur"/>');
    }
    b.write('</w:tblGrid>');
    for (final md.Element tr in lignes) {
      b.write('<w:tr>');
      final List<md.Element> cellules = (tr.children ?? const <md.Node>[])
          .whereType<md.Element>()
          .toList();
      for (int i = 0; i < colonnes; i++) {
        final md.Element? c = i < cellules.length ? cellules[i] : null;
        final _Format f = c?.tag == 'th' ? _avec(_simple, gras: true) : _simple;
        b.write('<w:tc><w:tcPr><w:tcW w:w="$largeur" w:type="dxa"/></w:tcPr>');
        _para(
          'Tableau',
          c == null ? '' : _enLigne(c.children ?? const <md.Node>[], f),
        );
        b.write('</w:tc>');
      }
      b.write('</w:tr>');
    }
    // Un tableau doit être suivi d'un paragraphe.
    b.write('</w:tbl>');
    _para('Tableau', '');
  }

  String _enLigne(List<md.Node> noeuds, _Format f) {
    final StringBuffer s = StringBuffer();
    for (final md.Node n in noeuds) {
      if (n is md.Text) {
        s.write(_run(n.text.replaceAll('\n', ' '), f));
        continue;
      }
      if (n is! md.Element) continue;
      final List<md.Node> enfants = n.children ?? const <md.Node>[];
      switch (n.tag) {
        case 'strong':
          s.write(_enLigne(enfants, _avec(f, gras: true)));
        case 'em':
          s.write(_enLigne(enfants, _avec(f, italique: true)));
        case 'del':
          s.write(_enLigne(enfants, _avec(f, barre: true)));
        case 'code':
          s.write(_run(n.textContent, _avec(f, code: true)));
        case 'a' when (n.attributes['href'] ?? '').startsWith('#fnref'):
          break;
        case 'a':
          final String? href = MarkdownLivre.lienExterne(n.attributes['href']);
          if (href == null) {
            s.write(_enLigne(enfants, f));
          } else {
            final String rid = liens.putIfAbsent(
              href,
              () => 'rIdL${liens.length + 1}',
            );
            s
              ..write('<w:hyperlink r:id="$rid">')
              ..write(_enLigne(enfants, _avec(f, lien: href)))
              ..write('</w:hyperlink>');
          }
        case 'br':
          s.write('<w:r><w:br/></w:r>');
        case 'img':
          final String src = MarkdownLivre.source(n);
          final String alt = n.attributes['alt'] ?? '';
          final _Media? m = _media(src);
          if (m == null) {
            if (alt.isNotEmpty) s.write(_run('[$alt]', f));
          } else {
            s.write(_dessin(m, alt));
          }
        case 'input':
          s.write(_run(n.attributes['checked'] != null ? '☑ ' : '☐ ', f));
        default:
          s.write(_enLigne(enfants, f));
      }
    }
    return s.toString();
  }

  _Media? _media(String cible) {
    final _Media? deja = medias[cible];
    if (deja != null) return deja;
    final Uint8List? o = livre.images[cible];
    if (o == null) return null;
    final InfosImage? infos = infosImage(o);
    if (infos == null || infos.largeur <= 0 || infos.hauteur <= 0) return null;
    final int n = medias.length + 1;
    return medias[cible] = _Media(
      'image$n.${infos.extension}',
      'rIdI$n',
      o,
      infos.largeur,
      infos.hauteur,
    );
  }

  String _dessin(_Media m, String alt) {
    // 96 points par pouce ; jamais plus large que la page.
    int cx = m.largeur * 9525;
    int cy = m.hauteur * 9525;
    if (cx > _largeurUtile) {
      cy = (cy * _largeurUtile / cx).round();
      cx = _largeurUtile;
    }
    final int id = ++_idDessin;
    final String a = MarkdownLivre.xml(alt.isEmpty ? m.nom : alt);
    return '<w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0" '
        'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/'
        'wordprocessingDrawing"><wp:extent cx="$cx" cy="$cy"/>'
        '<wp:docPr id="$id" name="Image $id" descr="$a"/>'
        '<wp:cNvGraphicFramePr><a:graphicFrameLocks '
        'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'noChangeAspect="1"/></wp:cNvGraphicFramePr>'
        '<a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/'
        '2006/main"><a:graphicData uri="http://schemas.openxmlformats.org/'
        'drawingml/2006/picture"><pic:pic xmlns:pic="http://schemas.'
        'openxmlformats.org/drawingml/2006/picture"><pic:nvPicPr>'
        '<pic:cNvPr id="$id" name="${m.nom}"/><pic:cNvPicPr/></pic:nvPicPr>'
        '<pic:blipFill><a:blip r:embed="${m.rid}"/><a:stretch><a:fillRect/>'
        '</a:stretch></pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/>'
        '<a:ext cx="$cx" cy="$cy"/></a:xfrm><a:prstGeom prst="rect">'
        '<a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData>'
        '</a:graphic></wp:inline></w:drawing></w:r>';
  }

  String document() =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<w:document ${GenerateurDocx._ns}><w:body>$b'
      '<w:sectPr><w:footerReference w:type="default" r:id="rIdPied"/>'
      '<w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1417" '
      'w:right="1417" w:bottom="1417" w:left="1417" w:header="708" '
      'w:footer="708" w:gutter="0"/><w:titlePg/></w:sectPr>'
      '</w:body></w:document>';

  String relations() {
    final StringBuffer r = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n')
      ..write(
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/'
        '2006/relationships">',
      )
      ..write(
        '<Relationship Id="rIdStyles" Type="http://schemas.openxmlformats.org/'
        'officeDocument/2006/relationships/styles" Target="styles.xml"/>',
      )
      ..write(
        '<Relationship Id="rIdReglages" Type="http://schemas.'
        'openxmlformats.org/officeDocument/2006/relationships/settings" '
        'Target="settings.xml"/>',
      )
      ..write(
        '<Relationship Id="rIdPied" Type="http://schemas.openxmlformats.org/'
        'officeDocument/2006/relationships/footer" Target="footer1.xml"/>',
      );
    for (final _Media m in medias.values) {
      r.write(
        '<Relationship Id="${m.rid}" Type="http://schemas.openxmlformats.org/'
        'officeDocument/2006/relationships/image" Target="media/${m.nom}"/>',
      );
    }
    for (final MapEntry<String, String> l in liens.entries) {
      r.write(
        '<Relationship Id="${l.value}" Type="http://schemas.'
        'openxmlformats.org/officeDocument/2006/relationships/hyperlink" '
        'Target="${MarkdownLivre.xml(l.key)}" TargetMode="External"/>',
      );
    }
    r.write('</Relationships>');
    return r.toString();
  }
}
