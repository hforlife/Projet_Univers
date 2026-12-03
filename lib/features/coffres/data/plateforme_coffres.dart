import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Ce qui dépend de la plateforme pour les coffres : dialogues de
/// sélection et emplacements par défaut.
///
/// Interface abstraite pour pouvoir la remplacer dans les tests.
abstract interface class PlateformeCoffres {
  /// Vrai sur Android : les coffres vivent dans le dossier de l'appli
  /// (pas d'accès libre au système de fichiers), et on passe par
  /// l'import/export ZIP pour les échanger.
  bool get coffresDansDossierAppli;

  /// Dossier proposé par défaut pour créer un coffre. Sur Android, c'est
  /// le SEUL dossier possible.
  Future<String> dossierCoffresParDefaut();

  /// Dossier où déposer les exports ZIP quand aucun dialogue
  /// d'enregistrement n'existe (Android).
  Future<String> dossierExports();

  /// Demande un dossier à l'utilisateur ; `null` s'il annule.
  Future<String?> choisirDossier({String? dossierInitial});

  /// Demande une image ; `null` s'il annule.
  Future<String?> choisirImage();

  /// Demande une archive ZIP ; `null` s'il annule.
  Future<String?> choisirZip();

  /// Demande où enregistrer un ZIP ; `null` s'il annule.
  Future<String?> choisirDestinationZip({required String nomSuggere});

  /// Demande où enregistrer un PDF ; `null` s'il annule.
  Future<String?> choisirDestinationPdf({required String nomSuggere});

  /// Demande où enregistrer une image (`png` ou `svg`) ; `null` s'il
  /// annule.
  Future<String?> choisirDestinationImage({
    required String nomSuggere,
    required String extension,
  });

  /// Demande où enregistrer un livre exporté (`epub`, `docx`, `pdf`) ;
  /// `null` s'il annule.
  Future<String?> choisirDestinationLivre({
    required String nomSuggere,
    required String extension,
  });
}

/// Implémentation réelle (file_selector + path_provider).
class PlateformeCoffresSysteme implements PlateformeCoffres {
  const new();

  static const String _sousDossierCoffres = 'Projet Univers';

  static const XTypeGroup _images = XTypeGroup(
    label: 'Images',
    extensions: <String>['png', 'jpg', 'jpeg', 'webp', 'gif'],
    mimeTypes: <String>['image/png', 'image/jpeg', 'image/webp', 'image/gif'],
    uniformTypeIdentifiers: <String>['public.image'],
  );

  static const XTypeGroup _zip = XTypeGroup(
    label: 'ZIP',
    extensions: <String>['zip'],
    mimeTypes: <String>['application/zip'],
    uniformTypeIdentifiers: <String>['public.zip-archive'],
  );

  static const XTypeGroup _pdf = XTypeGroup(
    label: 'PDF',
    extensions: <String>['pdf'],
    mimeTypes: <String>['application/pdf'],
    uniformTypeIdentifiers: <String>['com.adobe.pdf'],
  );

  @override
  bool get coffresDansDossierAppli => Platform.isAndroid;

  @override
  Future<String> dossierCoffresParDefaut() async {
    final Directory documents = await getApplicationDocumentsDirectory();
    final String dossier = p.join(
      documents.path,
      coffresDansDossierAppli ? 'Coffres' : _sousDossierCoffres,
    );
    await Directory(dossier).create(recursive: true);
    return dossier;
  }

  @override
  Future<String> dossierExports() async {
    // Android : stockage externe PROPRE à l'appli, visible depuis un
    // gestionnaire de fichiers (Android/data/<appli>/files/Exports) sans
    // aucune permission.
    final Directory base =
        (Platform.isAndroid ? await getExternalStorageDirectory() : null) ??
        await getApplicationDocumentsDirectory();
    final String dossier = p.join(base.path, 'Exports');
    await Directory(dossier).create(recursive: true);
    return dossier;
  }

  @override
  Future<String?> choisirDossier({String? dossierInitial}) =>
      getDirectoryPath(initialDirectory: dossierInitial);

  @override
  Future<String?> choisirImage() async {
    final XFile? fichier = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[_images],
    );
    return fichier?.path;
  }

  @override
  Future<String?> choisirZip() async {
    final XFile? fichier = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[_zip],
    );
    return fichier?.path;
  }

  @override
  Future<String?> choisirDestinationZip({required String nomSuggere}) async {
    final FileSaveLocation? emplacement = await getSaveLocation(
      suggestedName: nomSuggere,
      acceptedTypeGroups: const <XTypeGroup>[_zip],
    );
    return emplacement?.path;
  }

  @override
  Future<String?> choisirDestinationPdf({required String nomSuggere}) async {
    final FileSaveLocation? emplacement = await getSaveLocation(
      suggestedName: nomSuggere,
      acceptedTypeGroups: const <XTypeGroup>[_pdf],
    );
    return emplacement?.path;
  }

  @override
  Future<String?> choisirDestinationImage({
    required String nomSuggere,
    required String extension,
  }) async {
    final FileSaveLocation? emplacement = await getSaveLocation(
      suggestedName: nomSuggere,
      acceptedTypeGroups: <XTypeGroup>[
        XTypeGroup(
          label: extension.toUpperCase(),
          extensions: <String>[extension],
          mimeTypes: <String>[
            if (extension == 'svg') 'image/svg+xml' else 'image/$extension',
          ],
          uniformTypeIdentifiers: <String>[
            if (extension == 'svg') 'public.svg-image' else 'public.png',
          ],
        ),
      ],
    );
    return emplacement?.path;
  }

  @override
  Future<String?> choisirDestinationLivre({
    required String nomSuggere,
    required String extension,
  }) async {
    final (String mime, String uti) = switch (extension) {
      'epub' => ('application/epub+zip', 'org.idpf.epub-container'),
      'docx' => (
        'application/vnd.openxmlformats-officedocument.'
            'wordprocessingml.document',
        'org.openxmlformats.wordprocessingml.document',
      ),
      _ => ('application/pdf', 'com.adobe.pdf'),
    };
    final FileSaveLocation? emplacement = await getSaveLocation(
      suggestedName: nomSuggere,
      acceptedTypeGroups: <XTypeGroup>[
        XTypeGroup(
          label: extension.toUpperCase(),
          extensions: <String>[extension],
          mimeTypes: <String>[mime],
          uniformTypeIdentifiers: <String>[uti],
        ),
      ],
    );
    return emplacement?.path;
  }
}
