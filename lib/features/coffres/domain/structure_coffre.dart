import 'package:path/path.dart' as p;
import 'package:projet_univers/core/domain/type_entite.dart';

/// Noms et chemins fixes d'un coffre. Ils font partie du format : ne
/// jamais les changer sans migration.
///
/// ```text
/// MonUnivers/
///   .univers/config.json
///   .univers/index.sqlite
///   .univers/sauvegardes/
///   .univers/corbeille/
///   Personnages/ Lieux/ … Notes/ Chapitres/ Toiles/ Medias/
/// ```
abstract final class StructureCoffre {
  /// Dossier technique, caché (Obsidian ignore les dossiers commençant
  /// par un point).
  static const String dossierTechnique = '.univers';
  static const String fichierConfig = 'config.json';
  static const String fichierIndex = 'index.sqlite';
  static const String dossierSauvegardes = 'sauvegardes';

  /// Fiches supprimées, gardées 30 jours (`.univers/corbeille/`).
  static const String dossierCorbeille = 'corbeille';

  static const String dossierChapitres = 'Chapitres';
  static const String dossierMedias = 'Medias';

  /// Toiles (tableaux blancs, fichiers `.canvas`) créées par l'appli.
  static const String dossierToiles = 'Toiles';

  /// Cartes : un dossier `<Titre>.carte/` par carte (carte.json, tuiles).
  static const String dossierCartes = 'Cartes';

  /// Dossiers visibles créés pour un nouveau coffre, dans l'ordre.
  static List<String> get dossiersStandard => <String>[
    for (final TypeEntite type in TypeEntite.values) type.dossier,
    dossierChapitres,
    dossierToiles,
    dossierMedias,
  ];

  static String cheminTechnique(String racine) =>
      p.join(racine, dossierTechnique);

  static String cheminConfig(String racine) =>
      p.join(racine, dossierTechnique, fichierConfig);

  static String cheminIndex(String racine) =>
      p.join(racine, dossierTechnique, fichierIndex);

  static String cheminSauvegardes(String racine) =>
      p.join(racine, dossierTechnique, dossierSauvegardes);
}
