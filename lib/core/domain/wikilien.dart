/// Liens Obsidian `[[Nom]]`, `[[Nom|alias]]`, `[[Nom#Section]]`.
///
/// Au lot 2, seuls l'écriture et la lecture d'un lien isolé (valeur d'un
/// champ du front-matter) sont nécessaires ; l'analyse des liens dans le
/// texte arrive au lot 3.
abstract final class Wikilien {
  static final RegExp _seul = RegExp(r'^\s*\[\[([^\[\]]+)\]\]\s*$');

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
}
