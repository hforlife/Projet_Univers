import 'package:flutter/foundation.dart';

/// Échec métier typé.
///
/// Toute opération susceptible d'échouer (fichier, base, préférences…)
/// renvoie un `Result` contenant soit une valeur, soit une [Failure].
/// La hiérarchie est scellée : la présentation peut traiter chaque cas
/// de façon exhaustive avec un `switch`.
@immutable
sealed class Failure {
  const Failure({required this.message, this.cause, this.pileAppels});

  /// Message technique, en français, destiné aux journaux.
  ///
  /// Le texte affiché à l'utilisateur est choisi par la présentation
  /// (fichiers ARB) en fonction du type de l'échec.
  final String message;

  /// Exception d'origine, conservée pour le diagnostic.
  final Object? cause;

  /// Pile d'appels d'origine, conservée pour le diagnostic.
  final StackTrace? pileAppels;

  @override
  String toString() {
    final String suffixe = cause == null ? '' : ' (cause : $cause)';
    return '$nature : $message$suffixe';
  }

  /// Nom de la catégorie d'échec, stable même après obfuscation.
  String get nature => switch (this) {
    EchecFichier() => 'EchecFichier',
    EchecIndex() => 'EchecIndex',
    EchecFormat() => 'EchecFormat',
    EchecValidation() => 'EchecValidation',
    EchecPreferences() => 'EchecPreferences',
    EchecInattendu() => 'EchecInattendu',
  };
}

/// Échec de lecture ou d'écriture d'un fichier ou d'un dossier du coffre.
final class EchecFichier extends Failure {
  const EchecFichier({
    required super.message,
    required this.chemin,
    super.cause,
    super.pileAppels,
  });

  /// Chemin concerné par l'échec.
  final String chemin;
}

/// Échec de l'index SQLite (Drift).
final class EchecIndex extends Failure {
  const EchecIndex({required super.message, super.cause, super.pileAppels});
}

/// Contenu mal formé : YAML invalide, JSON de configuration illisible…
final class EchecFormat extends Failure {
  const EchecFormat({
    required super.message,
    this.source,
    super.cause,
    super.pileAppels,
  });

  /// Fichier ou contexte d'où provient le contenu, s'il est connu.
  final String? source;
}

/// Donnée refusée par une règle métier (titre vide, doublon…).
final class EchecValidation extends Failure {
  const EchecValidation({required super.message, this.champ});

  /// Champ concerné, s'il y en a un.
  final String? champ;
}

/// Échec de lecture ou d'écriture des préférences locales de l'appli.
final class EchecPreferences extends Failure {
  const EchecPreferences({
    required super.message,
    required this.cle,
    super.cause,
    super.pileAppels,
  });

  /// Clé de préférence concernée.
  final String cle;
}

/// Échec imprévu : exception qui n'entre dans aucune autre catégorie.
///
/// Sa présence dans les journaux signale un cas à typer plus finement.
final class EchecInattendu extends Failure {
  const EchecInattendu({required super.message, super.cause, super.pileAppels});
}
