import 'package:projet_univers/core/domain/wikilien.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';

/// Résolution d'un nom de lien vers le chemin d'une fiche, en temps
/// constant : tables construites une fois par liste de noms.
///
/// Mêmes règles qu'Obsidian, dans cet ordre :
/// 1. titre (sans casse), sinon alias ;
/// 2. nom du fichier ;
/// 3. alias trouvé en 1 ;
/// 4. lien par chemin (`[[Lieux/Niani]]`) : la fiche la moins profonde.
///
/// À 10 000 fiches, le parcours linéaire coûtait plusieurs millisecondes
/// par lien, à chaque frappe dans l'aperçu (lot V3-1).
class IndexNoms {
  new _(List<NomFiche> noms) {
    for (final NomFiche f in noms) {
      final String nom = Wikilien.normaliser(f.nom);
      if (f.estAlias) {
        _parAlias.putIfAbsent(nom, () => f.chemin);
      } else {
        _parTitre.putIfAbsent(nom, () => f.chemin);
        final int profondeur = '/'.allMatches(f.chemin).length;
        for (final String cle in Wikilien.clesChemin(f.chemin)) {
          final (String, int)? actuel = _parCle[cle];
          if (actuel == null || profondeur < actuel.$2) {
            _parCle[cle] = (f.chemin, profondeur);
          }
        }
      }
      _parFichier.putIfAbsent(
        Wikilien.normaliser(
          f.chemin.split('/').last.replaceFirst(_extensionMd, ''),
        ),
        () => f.chemin,
      );
    }
  }

  /// Index de [noms], construit au premier appel puis gardé tant que la
  /// liste (même instance) vit.
  factory de(List<NomFiche> noms) =>
      _caches[noms] ??= IndexNoms._(noms);

  static final Expando<IndexNoms> _caches = Expando<IndexNoms>('IndexNoms');
  static final RegExp _extensionMd = RegExp(r'\.md$');

  final Map<String, String> _parTitre = <String, String>{};
  final Map<String, String> _parAlias = <String, String>{};
  final Map<String, String> _parFichier = <String, String>{};
  final Map<String, (String, int)> _parCle = <String, (String, int)>{};

  /// Chemin de la fiche visée par [nom], ou `null`.
  String? chemin(String nom) {
    final String n = Wikilien.cleCible(nom);
    if (_parTitre[n] case final String c) return c;
    final String? parAlias = _parAlias[n];
    if (_parFichier[n] case final String c) return c;
    if (parAlias != null || !n.contains('/')) return parAlias;
    return _parCle[n]?.$1;
  }
}
