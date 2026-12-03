import 'package:projet_univers/features/coffres/data/plateforme_coffres.dart';

/// Plateforme de test : aucun dialogue, réponses préparées à l'avance.
class PlateformeFactice implements PlateformeCoffres {
  new({
    required this.dossierParDefaut,
    this.android = false,
    this.dossierChoisi,
    this.imageChoisie,
    this.zipChoisi,
    this.destinationZip,
    this.destinationPdf,
  });

  final String dossierParDefaut;
  final bool android;
  String? dossierChoisi;
  String? imageChoisie;
  String? zipChoisi;
  String? destinationZip;
  String? destinationPdf;

  @override
  bool get coffresDansDossierAppli => android;

  @override
  Future<String> dossierCoffresParDefaut() async => dossierParDefaut;

  @override
  Future<String> dossierExports() async => dossierParDefaut;

  @override
  Future<String?> choisirDossier({String? dossierInitial}) async =>
      dossierChoisi;

  @override
  Future<String?> choisirImage() async => imageChoisie;

  @override
  Future<String?> choisirZip() async => zipChoisi;

  @override
  Future<String?> choisirDestinationZip({required String nomSuggere}) async =>
      destinationZip;

  @override
  Future<String?> choisirDestinationPdf({required String nomSuggere}) async =>
      destinationPdf;

  /// Destination renvoyée pour une image (PNG ou SVG).
  String? destinationImage;

  @override
  Future<String?> choisirDestinationImage({
    required String nomSuggere,
    required String extension,
  }) async => destinationImage;

  /// Destination renvoyée pour un livre (EPUB, PDF, DOCX).
  String? destinationLivre;

  @override
  Future<String?> choisirDestinationLivre({
    required String nomSuggere,
    required String extension,
  }) async => destinationLivre;
}
