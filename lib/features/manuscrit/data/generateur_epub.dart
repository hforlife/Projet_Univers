// Fichier de gabarits XML : les morceaux de texte se suivent sans espace.
// ignore_for_file: missing_whitespace_between_adjacent_strings

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:projet_univers/features/manuscrit/data/markdown_livre.dart';
import 'package:projet_univers/features/manuscrit/domain/livre.dart';

/// Manuscrit → EPUB 3 (XHTML, table des matières `nav` et `toc.ncx` pour
/// les anciennes liseuses, page de titre, couverture facultative).
///
/// Le fichier est conforme à EPUBCheck : voir
/// `test/features/manuscrit/export_epub_test.dart`.
abstract final class GenerateurEpub {
  static Uint8List generer(Livre livre, {Progression? progression}) {
    // `mimetype` en premier et non compressé (exigence du format).
    final Archive a = Archive()
      ..add(
        ArchiveFile.string('mimetype', 'application/epub+zip')
          ..compression = CompressionType.none,
      )
      ..add(ArchiveFile.string('META-INF/container.xml', _container));

    final String langue = _langue(livre.langue);
    final String uid = _uuid(livre.identifiant ?? livre.titre);
    final List<_Fichier> manifeste = <_Fichier>[
      const _Fichier('nav', 'nav.xhtml', 'application/xhtml+xml', 'nav'),
      const _Fichier('ncx', 'toc.ncx', 'application/x-dtbncx+xml'),
      const _Fichier('css', 'style.css', 'text/css'),
    ];
    final List<String> spine = <String>[];
    void ajouter(String chemin, String contenu) =>
        a.add(ArchiveFile.string('EPUB/$chemin', contenu));

    // Images citées : PNG, JPEG ou GIF ; les autres restent leur texte.
    final Map<String, String> images = <String, String>{};
    int n = 0;
    for (final MapEntry<String, Uint8List> e in livre.images.entries) {
      final InfosImage? infos = infosImage(e.value);
      if (infos == null) continue;
      n++;
      final String href = 'images/image-$n.${infos.extension}';
      images[e.key] = href;
      a.add(ArchiveFile.bytes('EPUB/$href', e.value));
      manifeste.add(_Fichier('image-$n', href, infos.mime));
    }

    // Couverture.
    final Uint8List? couv = livre.couverture;
    final InfosImage? infosCouv = couv == null ? null : infosImage(couv);
    if (couv != null && infosCouv != null && infosCouv.mime != 'image/gif') {
      final String href = 'images/couverture.${infosCouv.extension}';
      a.add(ArchiveFile.bytes('EPUB/$href', couv));
      manifeste
        ..add(_Fichier('couverture-image', href, infosCouv.mime, 'cover-image'))
        ..add(
          const _Fichier(
            'couverture',
            'couverture.xhtml',
            'application/xhtml+xml',
          ),
        );
      ajouter(
        'couverture.xhtml',
        _page(
          langue,
          livre.titre,
          '<section epub:type="cover" class="couverture">'
          '<img src="$href" alt="${MarkdownLivre.xml(livre.titre)}"/>'
          '</section>',
        ),
      );
      spine.add('couverture');
    }

    // Page de titre.
    manifeste.add(
      const _Fichier('titre', 'titre.xhtml', 'application/xhtml+xml'),
    );
    ajouter('titre.xhtml', _pageTitre(livre, langue));
    spine
      ..add('titre')
      ..add('nav');

    // Chapitres.
    final List<(String, String)> toc = <(String, String)>[];
    final Set<String> cibles = livre.images.keys.toSet();
    for (int i = 0; i < livre.chapitres.length; i++) {
      final ChapitreLivre c = livre.chapitres[i];
      final String id = 'chapitre-${(i + 1).toString().padLeft(3, '0')}';
      final String titre = c.titre.trim().isEmpty
          ? '${livre.libelles.chapitre} ${i + 1}'
          : c.titre.trim();
      final _Xhtml x = _Xhtml(images)
        ..blocs(MarkdownLivre.analyser(c.corps, cibles));
      ajouter(
        '$id.xhtml',
        _page(
          langue,
          titre,
          '<section epub:type="chapter" id="$id">'
          '<h1>${MarkdownLivre.xml(titre)}</h1>${x.b}</section>',
        ),
      );
      manifeste.add(_Fichier(id, '$id.xhtml', 'application/xhtml+xml'));
      spine.add(id);
      toc.add(('$id.xhtml', titre));
      progression?.call((i + 1) / (livre.chapitres.length + 1));
    }

    // Livre sans chapitre : la table renvoie à la page de titre (elle ne
    // peut pas être vide).
    if (toc.isEmpty) toc.add(('titre.xhtml', livre.titre));
    ajouter('nav.xhtml', _nav(livre, langue, toc));
    ajouter('toc.ncx', _ncx(livre, uid, toc));
    ajouter('style.css', _css);
    ajouter(
      'package.opf',
      _opf(livre, langue, uid, manifeste, spine, couvertureImage: infosCouv),
    );
    final Uint8List octets = ZipEncoder().encodeBytes(a);
    progression?.call(1);
    return octets;
  }

  static const String _container =
      '<?xml version="1.0" encoding="UTF-8"?>\n'
      '<container version="1.0" '
      'xmlns="urn:oasis:names:tc:opendocument:xmlns:container">\n'
      '  <rootfiles>\n'
      '    <rootfile full-path="EPUB/package.opf" '
      'media-type="application/oebps-package+xml"/>\n'
      '  </rootfiles>\n'
      '</container>\n';

  /// Code de langue sûr (BCP 47 simple), `fr` sinon.
  static String _langue(String l) =>
      RegExp(r'^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})*$').hasMatch(l) ? l : 'fr';

  /// UUID (version 5) dérivé de [graine] : le même livre garde le même
  /// identifiant d'un export à l'autre.
  static String _uuid(String graine) {
    final List<int> h = sha1
        .convert(utf8.encode('projet-univers:$graine'))
        .bytes;
    final List<int> o = h.sublist(0, 16);
    o[6] = (o[6] & 0x0F) | 0x50;
    o[8] = (o[8] & 0x3F) | 0x80;
    final String x = o
        .map((int v) => v.toRadixString(16).padLeft(2, '0'))
        .join();
    return 'urn:uuid:${x.substring(0, 8)}-${x.substring(8, 12)}-'
        '${x.substring(12, 16)}-${x.substring(16, 20)}-${x.substring(20)}';
  }

  static String _page(String langue, String titre, String corps) =>
      '<?xml version="1.0" encoding="UTF-8"?>\n'
      '<!DOCTYPE html>\n'
      '<html xmlns="http://www.w3.org/1999/xhtml" '
      'xmlns:epub="http://www.idpf.org/2007/ops" '
      'xml:lang="$langue" lang="$langue">\n'
      '<head>\n<meta charset="UTF-8"/>\n'
      '<title>${MarkdownLivre.xml(titre)}</title>\n'
      '<link rel="stylesheet" type="text/css" href="style.css"/>\n'
      '</head>\n<body>\n$corps\n</body>\n</html>\n';

  static String _pageTitre(Livre l, String langue) {
    String ligne(String classe, String? t) =>
        t == null ? '' : '<p class="$classe">${MarkdownLivre.xml(t)}</p>';
    return _page(
      langue,
      l.titre,
      '<section epub:type="titlepage" class="titre">'
      '<h1 class="titre-livre">${MarkdownLivre.xml(l.titre)}</h1>'
      '${ligne('sous-titre', l.sousTitre)}${ligne('auteur', l.auteur)}'
      '</section>',
    );
  }

  static String _nav(Livre l, String langue, List<(String, String)> toc) {
    final StringBuffer b = StringBuffer()
      ..write('<nav epub:type="toc" id="toc">')
      ..write('<h1>${MarkdownLivre.xml(l.libelles.tableDesMatieres)}</h1><ol>');
    for (final (String href, String titre) in toc) {
      b.write('<li><a href="$href">${MarkdownLivre.xml(titre)}</a></li>');
    }
    // Repères : page de titre et début du texte.
    b
      ..write('</ol></nav>')
      ..write('<nav epub:type="landmarks" id="reperes" hidden=""><ol>')
      ..write(
        '<li><a epub:type="titlepage" href="titre.xhtml">'
        '${MarkdownLivre.xml(l.titre)}</a></li>',
      );
    if (toc.isNotEmpty) {
      b.write(
        '<li><a epub:type="bodymatter" href="${toc.first.$1}">'
        '${MarkdownLivre.xml(toc.first.$2)}</a></li>',
      );
    }
    b.write('</ol></nav>');
    return _page(langue, l.libelles.tableDesMatieres, b.toString());
  }

  static String _ncx(Livre l, String uid, List<(String, String)> toc) {
    final StringBuffer b = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8"?>\n')
      ..write(
        '<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">\n',
      )
      ..write('<head><meta name="dtb:uid" content="$uid"/></head>\n')
      ..write(
        '<docTitle><text>${MarkdownLivre.xml(l.titre)}</text></docTitle>\n',
      )
      ..write('<navMap>\n');
    for (int i = 0; i < toc.length; i++) {
      final (String href, String titre) = toc[i];
      b.write(
        '<navPoint id="np-${i + 1}" playOrder="${i + 1}">'
        '<navLabel><text>${MarkdownLivre.xml(titre)}</text></navLabel>'
        '<content src="$href"/></navPoint>\n',
      );
    }
    b.write('</navMap>\n</ncx>\n');
    return b.toString();
  }

  static String _opf(
    Livre l,
    String langue,
    String uid,
    List<_Fichier> manifeste,
    List<String> spine, {
    InfosImage? couvertureImage,
  }) {
    final DateTime d = (l.date ?? DateTime.now()).toUtc();
    String n(int v) => v.toString().padLeft(2, '0');
    final String modifie =
        '${d.year}-${n(d.month)}-${n(d.day)}T'
        '${n(d.hour)}:${n(d.minute)}:${n(d.second)}Z';
    final StringBuffer b = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8"?>\n')
      ..write(
        '<package xmlns="http://www.idpf.org/2007/opf" version="3.0" '
        'unique-identifier="uid" xml:lang="$langue">\n',
      )
      ..write('<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">\n')
      ..write('<dc:identifier id="uid">$uid</dc:identifier>\n')
      ..write('<dc:title>${MarkdownLivre.xml(l.titre)}</dc:title>\n')
      ..write('<dc:language>$langue</dc:language>\n');
    if (l.auteur case final String a) {
      b.write('<dc:creator>${MarkdownLivre.xml(a)}</dc:creator>\n');
    }
    b
      ..write('<dc:date>${d.year}-${n(d.month)}-${n(d.day)}</dc:date>\n')
      ..write('<meta property="dcterms:modified">$modifie</meta>\n');
    if (couvertureImage != null) {
      // Liseuses EPUB 2.
      b.write('<meta name="cover" content="couverture-image"/>\n');
    }
    b.write('</metadata>\n<manifest>\n');
    for (final _Fichier f in manifeste) {
      b.write(
        '<item id="${f.id}" href="${f.href}" media-type="${f.type}"'
        '${f.proprietes == null ? '' : ' properties="${f.proprietes}"'}/>\n',
      );
    }
    b.write('</manifest>\n<spine toc="ncx">\n');
    for (final String id in spine) {
      b.write('<itemref idref="$id"/>\n');
    }
    b.write('</spine>\n</package>\n');
    return b.toString();
  }

  static const String _css = '''
body { font-family: serif; line-height: 1.5; margin: 0 5%; }
h1 { font-size: 1.6em; text-align: center; margin: 2em 0 1.5em; page-break-before: always; }
h2 { font-size: 1.3em; margin: 1.5em 0 0.8em; }
h3, h4, h5, h6 { font-size: 1.1em; margin: 1.2em 0 0.6em; }
p { margin: 0; text-indent: 1.5em; text-align: justify; }
h1 + p, h2 + p, h3 + p, hr + p, blockquote + p, p.image + p { text-indent: 0; }
blockquote { margin: 1em 2em; font-style: italic; }
blockquote p { text-indent: 0; }
pre { font-family: monospace; font-size: 0.85em; white-space: pre-wrap; }
hr { border: none; text-align: center; margin: 1.5em 0; }
hr::after { content: "* * *"; }
table { border-collapse: collapse; margin: 1em auto; }
th, td { border: 1px solid #999; padding: 0.2em 0.5em; }
p.image { text-align: center; text-indent: 0; margin: 1em 0; }
img { max-width: 100%; }
section.titre { text-align: center; padding-top: 25%; }
h1.titre-livre { font-size: 2.2em; page-break-before: avoid; margin-bottom: 0.5em; }
p.sous-titre { font-size: 1.2em; font-style: italic; text-indent: 0; text-align: center; }
p.auteur { margin-top: 3em; font-size: 1.1em; text-indent: 0; text-align: center; }
section.couverture { text-align: center; }
section.couverture img { max-height: 100%; }
nav ol { list-style: none; }
nav li { margin: 0.3em 0; }
''';
}

class _Fichier {
  const new(this.id, this.href, this.type, [this.proprietes]);

  final String id;
  final String href;
  final String type;
  final String? proprietes;
}

/// Arbre Markdown → XHTML (les titres du texte descendent d'un niveau :
/// le titre du chapitre est le seul `h1`).
class _Xhtml {
  new(this.images);

  /// Cible d'image → chemin dans l'EPUB.
  final Map<String, String> images;
  final StringBuffer b = StringBuffer();

  static const Set<String> _blocs = <String>{
    'p', 'ul', 'ol', 'blockquote', 'pre', 'hr', 'table', 'h1', 'h2', //
    'h3', 'h4', 'h5', 'h6', 'section', 'div',
  };

  void blocs(List<md.Node> noeuds) => noeuds.forEach(_bloc);

  void _bloc(md.Node n) {
    if (n is md.Text) {
      if (n.text.trim().isNotEmpty) {
        b.write('<p>${MarkdownLivre.xml(n.text)}</p>');
      }
      return;
    }
    if (n is! md.Element) return;
    final List<md.Node> enfants = n.children ?? const <md.Node>[];
    switch (n.tag) {
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        final int niveau = (int.parse(n.tag.substring(1)) + 1).clamp(2, 6);
        b.write('<h$niveau>');
        _enLigne(enfants);
        b.write('</h$niveau>');
      case 'p':
        final bool imageSeule =
            enfants.length == 1 &&
            enfants.first is md.Element &&
            (enfants.first as md.Element).tag == 'img';
        b.write(imageSeule ? '<p class="image">' : '<p>');
        _enLigne(enfants);
        b.write('</p>');
      case 'blockquote':
        b.write('<blockquote>');
        _flux(enfants, paragraphe: true);
        b.write('</blockquote>');
      case 'ul' || 'ol':
        final String? debut = n.attributes['start'];
        b.write(
          n.tag == 'ol' && debut != null && int.tryParse(debut) != null
              ? '<ol start="$debut">'
              : '<${n.tag}>',
        );
        for (final md.Node li in enfants) {
          if (li is md.Element && li.tag == 'li') {
            b.write('<li>');
            _flux(li.children ?? const <md.Node>[]);
            b.write('</li>');
          }
        }
        b.write('</${n.tag}>');
      case 'pre':
        b.write(
          '<pre><code>${MarkdownLivre.xml(n.textContent.trimRight())}</code></pre>',
        );
      case 'hr':
        b.write('<hr/>');
      case 'table':
        _tableau(n);
      case 'img':
        b.write('<p class="image">');
        _enLigne(<md.Node>[n]);
        b.write('</p>');
      default:
        _flux(enfants, paragraphe: true);
    }
  }

  /// Contenu mixte (élément de liste, citation…) : les blocs restent des
  /// blocs, le reste est en ligne. [paragraphe] : le texte en ligne isolé
  /// est mis dans un `<p>` (une citation ne contient que des blocs).
  void _flux(List<md.Node> enfants, {bool paragraphe = false}) {
    final List<md.Node> ligne = <md.Node>[];
    void vider() {
      if (ligne.isEmpty) return;
      final bool vide = ligne.every(
        (md.Node e) => e is md.Text && e.text.trim().isEmpty,
      );
      if (!vide) {
        if (paragraphe) b.write('<p>');
        _enLigne(ligne);
        if (paragraphe) b.write('</p>');
      }
      ligne.clear();
    }

    for (final md.Node e in enfants) {
      if (e is md.Element && _blocs.contains(e.tag)) {
        vider();
        _bloc(e);
      } else {
        ligne.add(e);
      }
    }
    vider();
  }

  void _tableau(md.Element table) {
    b.write('<table>');
    for (final md.Node partie in table.children ?? const <md.Node>[]) {
      if (partie is! md.Element) continue;
      final String balise = partie.tag == 'thead' ? 'thead' : 'tbody';
      b.write('<$balise>');
      for (final md.Node tr in partie.children ?? const <md.Node>[]) {
        if (tr is! md.Element || tr.tag != 'tr') continue;
        b.write('<tr>');
        for (final md.Node cellule in tr.children ?? const <md.Node>[]) {
          if (cellule is! md.Element) continue;
          final String t = cellule.tag == 'th' ? 'th' : 'td';
          b.write('<$t>');
          _enLigne(cellule.children ?? const <md.Node>[]);
          b.write('</$t>');
        }
        b.write('</tr>');
      }
      b.write('</$balise>');
    }
    b.write('</table>');
  }

  void _enLigne(List<md.Node> noeuds) {
    for (final md.Node n in noeuds) {
      if (n is md.Text) {
        b.write(MarkdownLivre.xml(n.text));
        continue;
      }
      if (n is! md.Element) continue;
      final List<md.Node> enfants = n.children ?? const <md.Node>[];
      switch (n.tag) {
        case 'strong' || 'em' || 'del' || 'code' || 'sub' || 'sup':
          b.write('<${n.tag}>');
          if (n.tag == 'code') {
            b.write(MarkdownLivre.xml(n.textContent));
          } else {
            _enLigne(enfants);
          }
          b.write('</${n.tag}>');
        case 'a' when (n.attributes['href'] ?? '').startsWith('#fnref'):
          // Retour à l'appel de note : sans objet hors d'une page web.
          break;
        case 'a':
          final String? href = MarkdownLivre.lienExterne(n.attributes['href']);
          if (href == null) {
            _enLigne(enfants);
          } else {
            b.write('<a href="${MarkdownLivre.xml(href)}">');
            _enLigne(enfants);
            b.write('</a>');
          }
        case 'br':
          b.write('<br/>');
        case 'img':
          final String src = MarkdownLivre.source(n);
          final String alt = n.attributes['alt'] ?? '';
          final String? href = images[src];
          if (href == null) {
            if (alt.isNotEmpty) b.write(MarkdownLivre.xml('[$alt]'));
          } else {
            b.write('<img src="$href" alt="${MarkdownLivre.xml(alt)}"/>');
          }
        case 'input':
          // Case à cocher GFM.
          b.write(n.attributes['checked'] != null ? '☑ ' : '☐ ');
        default:
          _enLigne(enfants);
      }
    }
  }
}
