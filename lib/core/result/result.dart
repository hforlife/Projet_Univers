import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:projet_univers/core/result/failure.dart';

/// Résultat d'une opération : [Succes] avec une valeur ou [Echec] avec
/// une [Failure].
///
/// On l'exploite de préférence avec du pattern matching :
///
/// ```dart
/// final String texte = switch (resultat) {
///   Succes(:final valeur) => 'OK : $valeur',
///   Echec(:final failure) => 'Erreur : ${failure.message}',
/// };
/// ```
@immutable
sealed class Result<T> {
  const Result();

  /// Exécute [action] et convertit toute exception en [Echec].
  ///
  /// [versFailure] décide du type d'échec ; aucune exception n'est
  /// avalée : elle est conservée dans `Failure.cause`.
  static Future<Result<T>> capturer<T>(
    Future<T> Function() action, {
    required Failure Function(Object erreur, StackTrace pile) versFailure,
  }) async {
    try {
      return Succes<T>(await action());
    } on Object catch (erreur, pile) {
      return Echec<T>(versFailure(erreur, pile));
    }
  }

  /// Version synchrone de [capturer].
  static Result<T> capturerSync<T>(
    T Function() action, {
    required Failure Function(Object erreur, StackTrace pile) versFailure,
  }) {
    try {
      return Succes<T>(action());
    } on Object catch (erreur, pile) {
      return Echec<T>(versFailure(erreur, pile));
    }
  }

  /// Vrai si le résultat est un succès.
  bool get estSucces => this is Succes<T>;

  /// Vrai si le résultat est un échec.
  bool get estEchec => this is Echec<T>;

  /// Valeur en cas de succès, `null` sinon.
  T? get valeurOuNull => switch (this) {
    Succes<T>(:final T valeur) => valeur,
    Echec<T>() => null,
  };

  /// Échec éventuel, `null` en cas de succès.
  Failure? get failureOuNull => switch (this) {
    Succes<T>() => null,
    Echec<T>(:final Failure failure) => failure,
  };

  /// Réduit le résultat à une seule valeur.
  R quand<R>({
    required R Function(T valeur) succes,
    required R Function(Failure failure) echec,
  }) => switch (this) {
    Succes<T>(:final T valeur) => succes(valeur),
    Echec<T>(:final Failure failure) => echec(failure),
  };

  /// Transforme la valeur d'un succès ; un échec est propagé tel quel.
  Result<R> map<R>(R Function(T valeur) transformation) => switch (this) {
    Succes<T>(:final T valeur) => Succes<R>(transformation(valeur)),
    Echec<T>(:final Failure failure) => Echec<R>(failure),
  };

  /// Enchaîne une opération qui peut elle-même échouer.
  Result<R> flatMap<R>(Result<R> Function(T valeur) suite) => switch (this) {
    Succes<T>(:final T valeur) => suite(valeur),
    Echec<T>(:final Failure failure) => Echec<R>(failure),
  };

  /// Version asynchrone de [flatMap].
  Future<Result<R>> flatMapAsync<R>(
    Future<Result<R>> Function(T valeur) suite,
  ) async => switch (this) {
    Succes<T>(:final T valeur) => await suite(valeur),
    Echec<T>(:final Failure failure) => Echec<R>(failure),
  };
}

/// Succès portant une [valeur].
final class Succes<T> extends Result<T> {
  const Succes(this.valeur);

  /// Valeur produite par l'opération.
  final T valeur;

  @override
  bool operator ==(Object other) =>
      other is Succes<T> && other.valeur == valeur;

  @override
  int get hashCode => Object.hash(Succes<T>, valeur);

  @override
  String toString() => 'Succes($valeur)';
}

/// Échec portant une [failure].
final class Echec<T> extends Result<T> {
  const Echec(this.failure);

  /// Description typée de l'échec.
  final Failure failure;

  @override
  bool operator ==(Object other) =>
      other is Echec<T> && identical(other.failure, failure);

  @override
  int get hashCode => Object.hash(Echec<T>, failure);

  @override
  String toString() => 'Echec($failure)';
}

/// Succès sans valeur, pour les opérations de type `Result<void>`.
const Result<void> succesVide = Succes<void>(null);
