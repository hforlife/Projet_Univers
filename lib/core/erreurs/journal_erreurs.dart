import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:projet_univers/core/result/failure.dart';

/// Journal local des erreurs. Rien n'est envoyé sur le réseau.
abstract final class JournalErreurs {
  static const String _nom = 'projet_univers';

  /// Branche les gestionnaires globaux : aucune erreur non capturée ne
  /// disparaît sans laisser de trace.
  static void installer() {
    final FlutterExceptionHandler? precedent = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      developer.log(
        details.exceptionAsString(),
        name: _nom,
        error: details.exception,
        stackTrace: details.stack,
      );
      precedent?.call(details);
    };
    PlatformDispatcher.instance.onError = (Object erreur, StackTrace pile) {
      developer.log(
        'Erreur non capturée',
        name: _nom,
        error: erreur,
        stackTrace: pile,
      );
      // `false` : on laisse aussi le moteur la signaler (console, débogueur).
      return false;
    };
  }

  /// Consigne un échec métier.
  static void consigner(Failure failure) {
    developer.log(
      failure.message,
      name: _nom,
      error: failure.cause ?? failure,
      stackTrace: failure.pileAppels,
    );
  }
}
