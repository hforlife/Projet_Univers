/// Comptage des mots d'un texte Markdown, à la manière d'un traitement
/// de texte : les signes de mise en forme et les crochets des liens ne
/// comptent pas, « l'homme » compte pour deux mots.
abstract final class CompteurMots {
  static final RegExp _mot = RegExp(
    r"[\p{L}\p{N}]+(?:[-’'][\p{L}\p{N}]+)*",
    unicode: true,
  );
  static final RegExp _elision = RegExp(r"^[\p{L}]['’]", unicode: true);

  static int compter(String texte) {
    int total = 0;
    for (final RegExpMatch m in _mot.allMatches(texte)) {
      // « l'homme », « d’abord » : l'élision compte pour un mot de plus.
      total += _elision.hasMatch(m.group(0)!) ? 2 : 1;
    }
    return total;
  }
}
