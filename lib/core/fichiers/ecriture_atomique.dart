import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:ulid/ulid.dart';

/// Écritures atomiques : un fichier est soit l'ancienne version complète,
/// soit la nouvelle, jamais un mélange (coupure de courant, appli tuée…).
///
/// Principe : on écrit dans un fichier temporaire placé dans le MÊME
/// dossier (même volume, donc renommage atomique), on force l'écriture
/// sur disque, puis on renomme par-dessus la cible. Sous Windows, Dart
/// renomme avec remplacement de la cible existante.
abstract final class EcritureAtomique {
  /// Préfixe des fichiers temporaires : fichiers cachés, ignorés par
  /// Obsidian et par l'indexation.
  static const String prefixeTemporaire = '.ecriture-';

  /// Écrit [contenu] (UTF-8) dans [chemin] de façon atomique.
  ///
  /// Lève une [FileSystemException] en cas d'échec ; le fichier cible
  /// est alors intact et le fichier temporaire supprimé.
  static Future<void> ecrireTexte(String chemin, String contenu) =>
      ecrireOctets(chemin, utf8.encode(contenu));

  /// Écrit [octets] dans [chemin] de façon atomique.
  static Future<void> ecrireOctets(String chemin, List<int> octets) async {
    final String dossier = p.dirname(chemin);
    final File temporaire = File(
      p.join(dossier, '$prefixeTemporaire${Ulid()}.tmp'),
    );
    try {
      await temporaire.writeAsBytes(octets, flush: true);
      await temporaire.rename(chemin);
    } on Object {
      // Nettoyage best effort : l'erreur d'origine est celle qui compte.
      if (temporaire.existsSync()) {
        try {
          temporaire.deleteSync();
        } on FileSystemException {
          // Le fichier temporaire restera ; il est caché et sans effet.
        }
      }
      rethrow;
    }
  }
}
