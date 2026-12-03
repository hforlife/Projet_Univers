import 'dart:typed_data';

import 'package:markdown/markdown.dart' as md;
import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/features/export/data/generateur_pdf.dart'
    show texteDuLien;

/// Outils communs aux exports du manuscrit (EPUB, DOCX).
abstract final class MarkdownLivre {
  /// Corps Markdown → arbre. Les liens `[[…]]` deviennent leur texte ;
  /// les intégrations d'images connues (`![[carte.png]]`) deviennent des
  /// images Markdown.
  static List<md.Node> analyser(String corps, Set<String> images) {
    final (String texte, _) = Wikilien.reecrireEnTexte(
      corps,
      (LienTrouve l) => l.integration && images.contains(l.cible)
          ? '![${l.alias ?? ''}](<${l.cible}>)'
          : _echapper(texteDuLien(l)),
    );
    final md.Document doc = md.Document(
      extensionSet: md.ExtensionSet.gitHubFlavored,
      encodeHtml: false,
    );
    return doc.parseLines(texte.replaceAll('\r\n', '\n').split('\n'));
  }

  static String _echapper(String t) =>
      t.replaceAllMapped(RegExp(r'([\\`*_\[\]<>])'), (Match m) => '\\${m[1]}');

  /// Texte sûr dans du XML (contenu et attributs). Les caractères
  /// interdits en XML 1.0 (contrôles) sont retirés.
  static String xml(String t) => t
      .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F￾￿]'), '')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  /// Adresse d'un lien gardée dans l'export (web, courriel) ; les autres
  /// (fichiers du coffre, ancres) deviennent du texte.
  static String? lienExterne(String? href) {
    if (href == null) return null;
    final String h = href.trim();
    return RegExp('^(https?://|mailto:)', caseSensitive: false).hasMatch(h)
        ? h
        : null;
  }

  /// Source d'une image Markdown, décodée.
  static String source(md.Element img) {
    final String brut = img.attributes['src'] ?? '';
    // `%` isolé : laissé tel quel (decodeFull le refuserait).
    if (RegExp('%(?![0-9A-Fa-f]{2})').hasMatch(brut)) return brut;
    try {
      return Uri.decodeFull(brut);
    } on FormatException {
      return brut;
    }
  }
}

/// Format d'une image intégrable (PNG, JPEG, GIF) et sa taille en pixels.
typedef InfosImage = ({
  String mime,
  String extension,
  int largeur,
  int hauteur,
});

/// Lit l'en-tête d'une image sans la décoder ; `null` pour un format non
/// pris en charge par les liseuses et le traitement de texte.
InfosImage? infosImage(Uint8List o) {
  if (o.length > 24 &&
      o[0] == 0x89 &&
      o[1] == 0x50 &&
      o[2] == 0x4E &&
      o[3] == 0x47) {
    final ByteData b = ByteData.sublistView(o);
    return (
      mime: 'image/png',
      extension: 'png',
      largeur: b.getUint32(16),
      hauteur: b.getUint32(20),
    );
  }
  if (o.length > 10 && o[0] == 0x47 && o[1] == 0x49 && o[2] == 0x46) {
    final ByteData b = ByteData.sublistView(o);
    return (
      mime: 'image/gif',
      extension: 'gif',
      largeur: b.getUint16(6, Endian.little),
      hauteur: b.getUint16(8, Endian.little),
    );
  }
  if (o.length > 4 && o[0] == 0xFF && o[1] == 0xD8) {
    // Parcourt les segments jusqu'à un SOFn.
    int i = 2;
    while (i + 9 < o.length) {
      if (o[i] != 0xFF) {
        i++;
        continue;
      }
      final int marqueur = o[i + 1];
      final bool seul =
          marqueur == 0xD8 ||
          marqueur == 0x01 ||
          (marqueur >= 0xD0 && marqueur <= 0xD7);
      if (seul) {
        i += 2;
        continue;
      }
      final int longueur = (o[i + 2] << 8) | o[i + 3];
      final bool sof =
          marqueur >= 0xC0 &&
          marqueur <= 0xCF &&
          marqueur != 0xC4 &&
          marqueur != 0xC8 &&
          marqueur != 0xCC;
      if (sof) {
        return (
          mime: 'image/jpeg',
          extension: 'jpg',
          hauteur: (o[i + 5] << 8) | o[i + 6],
          largeur: (o[i + 7] << 8) | o[i + 8],
        );
      }
      i += 2 + longueur;
    }
  }
  return null;
}
