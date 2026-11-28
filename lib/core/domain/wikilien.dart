import 'package:flutter/foundation.dart';

/// Un lien `[[Cible#Section|Alias]]` trouvé dans un texte.
@immutable
class LienTrouve {
  const new({
    required this.cible,
    required this.debut,
    required this.fin,
    this.section,
    this.alias,
    this.integration = false,
  });

  /// Nom de la fiche visée, tel qu'écrit (sans section ni alias).
  final String cible;

  /// Section visée (`#Section`), sans le `#`.
  final String? section;

  /// Texte affiché (`|Alias`).
  final String? alias;

  /// Vrai pour `![[…]]` (intégration d'une image ou d'une note).
  final bool integration;

  /// Position du premier `[` (ou du `!`) dans le texte analysé.
  final int debut;

  /// Position juste après le `]]` final.
  final int fin;

  /// Texte à afficher dans un aperçu.
  String get affichage =>
      alias ?? (section == null ? cible : '$cible#$section');

  @override
  bool operator ==(Object other) =>
      other is LienTrouve &&
      other.cible == cible &&
      other.section == section &&
      other.alias == alias &&
      other.integration == integration &&
      other.debut == debut &&
      other.fin == fin;

  @override
  int get hashCode =>
      Object.hash(cible, section, alias, integration, debut, fin);

  @override
  String toString() => 'LienTrouve($cible, $debut-$fin)';
}

/// Liens Obsidian `[[Nom]]`, `[[Nom|alias]]`, `[[Nom#Section]]`.
abstract final class Wikilien {
  static final RegExp _seul = RegExp(r'^\s*\[\[([^\[\]]+)\]\]\s*$');

  /// `!?[[contenu]]`, contenu sans crochets ni saut de ligne.
  static final RegExp _lien = RegExp(r'(!?)\[\[([^\[\]\n]+?)\]\]');

  /// Blocs de code clôturés (``` ou ~~~) et code en ligne (`…`) : Obsidian
  /// n'y reconnaît pas de liens.
  static final RegExp _code = RegExp(
    r'^(```|~~~)[^\n]*\n[\s\S]*?(?:^\1[ \t]*$|(?![\s\S]))|`[^`\n]+`',
    multiLine: true,
  );

  /// `Nom` → `[[Nom]]` ; une valeur déjà entre crochets est gardée.
  static String envelopper(String nom) {
    final String n = nom.trim();
    if (n.isEmpty || _seul.hasMatch(n)) return n;
    return '[[$n]]';
  }

  /// Contenu d'un lien isolé (`[[Nom|alias]]` → `Nom|alias`), sinon la
  /// valeur telle quelle (champ rempli à la main sans crochets).
  static String contenu(String valeur) =>
      _seul.firstMatch(valeur)?.group(1)?.trim() ?? valeur.trim();

  /// Nom de la fiche visée (`[[Nom#Section|alias]]` → `Nom`).
  static String cible(String valeur) =>
      contenu(valeur).split('|').first.split('#').first.trim();

  /// Clé de comparaison des noms de fiches : Obsidian ignore la casse.
  static String normaliser(String nom) => nom.trim().toLowerCase();

  /// Clé de recherche de la fiche visée par [cible], comme Obsidian :
  /// casse ignorée, `.md` final et `/` initial facultatifs, `\` lu comme
  /// `/` (`[[Lieux/Niani.md]]` → `lieux/niani`).
  static String cleCible(String cible) {
    String n = normaliser(cible).replaceAll(r'\', '/');
    while (n.startsWith('/')) {
      n = n.substring(1);
    }
    if (n.endsWith('.md')) n = n.substring(0, n.length - 3);
    return n;
  }

  /// Extensions des pièces jointes qu'Obsidian sait lier ou intégrer.
  static const Set<String> extensionsJointes = <String>{
    'png', 'jpg', 'jpeg', 'gif', 'webp', 'svg', 'bmp', 'avif', //
    'pdf', 'mp3', 'wav', 'ogg', 'm4a', 'flac', 'webm', 'mp4', 'mov', 'mkv',
    'ogv', 'canvas', 'excalidraw', 'base',
  };

  /// Vrai si [cible] vise une pièce jointe (`carte.png`, `plan.pdf`)
  /// et non une fiche.
  static bool visePieceJointe(String cible) {
    final String nom = cible.split('/').last;
    final int point = nom.lastIndexOf('.');
    if (point <= 0) return false;
    return extensionsJointes.contains(nom.substring(point + 1).toLowerCase());
  }

  /// Clés sous lesquelles la fiche [cheminRelatif] peut être visée par
  /// un chemin : le chemin complet sans `.md` puis chaque suffixe qui
  /// contient un dossier (`a/b/c.md` → `a/b/c`, `b/c`).
  static List<String> clesChemin(String cheminRelatif) {
    final String sansExt = cheminRelatif.toLowerCase().endsWith('.md')
        ? cheminRelatif.substring(0, cheminRelatif.length - 3)
        : cheminRelatif;
    final List<String> parties = normaliser(sansExt).split('/');
    return <String>[
      for (int i = 0; i < parties.length - 1; i++) parties.sublist(i).join('/'),
    ];
  }

  /// Tous les liens de [texte], dans l'ordre, hors blocs de code.
  static List<LienTrouve> extraire(String texte) {
    final List<(int, int)> zonesCode = <(int, int)>[
      for (final RegExpMatch m in _code.allMatches(texte)) (m.start, m.end),
    ];
    bool dansCode(int position) =>
        zonesCode.any(((int, int) z) => position >= z.$1 && position < z.$2);

    final List<LienTrouve> liens = <LienTrouve>[];
    for (final RegExpMatch m in _lien.allMatches(texte)) {
      if (dansCode(m.start)) continue;
      final (String cible, String? section, String? alias) = _decouper(
        m.group(2)!,
      );
      if (cible.isEmpty && section == null) continue;
      liens.add(
        LienTrouve(
          cible: cible,
          section: section,
          alias: alias,
          integration: m.group(1)!.isNotEmpty,
          debut: m.start,
          fin: m.end,
        ),
      );
    }
    return liens;
  }

  /// Remplace la cible des liens de [texte] pour lesquels [nouvelleCible]
  /// renvoie un nom (section et alias conservés). Renvoie le texte et le
  /// nombre de liens réécrits.
  static (String, int) reecrire(
    String texte,
    String? Function(LienTrouve lien) nouvelleCible,
  ) {
    final StringBuffer b = StringBuffer();
    int curseur = 0;
    int nombre = 0;
    for (final LienTrouve l in extraire(texte)) {
      final String? cible = nouvelleCible(l);
      if (cible == null) continue;
      b
        ..write(texte.substring(curseur, l.debut))
        ..write(_ecrire(l, cible));
      curseur = l.fin;
      nombre++;
    }
    if (nombre == 0) return (texte, 0);
    b.write(texte.substring(curseur));
    return (b.toString(), nombre);
  }

  /// Remplace chaque lien ENTIER de [texte] (crochets compris) par ce
  /// que renvoie [remplacement] (export : `[[Niani|la cité]]` →
  /// `la cité`). Renvoie le texte et le nombre de liens remplacés.
  static (String, int) reecrireEnTexte(
    String texte,
    String Function(LienTrouve lien) remplacement,
  ) {
    final List<LienTrouve> liens = extraire(texte);
    if (liens.isEmpty) return (texte, 0);
    final StringBuffer b = StringBuffer();
    int curseur = 0;
    for (final LienTrouve l in liens) {
      b
        ..write(texte.substring(curseur, l.debut))
        ..write(remplacement(l));
      curseur = l.fin;
    }
    b.write(texte.substring(curseur));
    return (b.toString(), liens.length);
  }

  static String _ecrire(LienTrouve l, String cible) {
    final StringBuffer b = StringBuffer(l.integration ? '![[' : '[[')
      ..write(cible);
    if (l.section != null) b.write('#${l.section}');
    if (l.alias != null) b.write('|${l.alias}');
    b.write(']]');
    return b.toString();
  }

  /// `Nom#Section|Alias` → (Nom, Section, Alias).
  static (String, String?, String?) _decouper(String contenu) {
    final int barre = contenu.indexOf('|');
    final String avantAlias = barre < 0 ? contenu : contenu.substring(0, barre);
    final String? alias = barre < 0 ? null : contenu.substring(barre + 1);
    final int diese = avantAlias.indexOf('#');
    final String cible =
        (diese < 0 ? avantAlias : avantAlias.substring(0, diese)).trim();
    final String? section = diese < 0 ? null : avantAlias.substring(diese + 1);
    return (cible, section, alias);
  }
}
