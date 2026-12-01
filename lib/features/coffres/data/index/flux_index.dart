import 'dart:async';

/// Flux de l'index qui ne se mettent jamais en pause.
extension FluxSansPause<T> on Stream<T> {
  /// Relais d'un flux Drift (`watch()`) : l'abonnement à Drift n'est
  /// JAMAIS mis en pause, même quand celui de l'écran l'est.
  ///
  /// Pourquoi : Riverpod met en pause les abonnements des écrans masqués
  /// (par exemple l'espace sous les Paramètres), et `IndexCoffre.close()`
  /// attend que chaque flux Drift ait livré sa fin — ce qu'un abonnement
  /// en pause ne fait jamais : la fermeture du coffre restait bloquée.
  /// Ici, la pause ne touche que le relais ; Drift ferme normalement.
  Stream<T> sansPause() {
    // Annulé dans onCancel, quand le dernier écran se désabonne.
    // ignore: cancel_subscriptions
    StreamSubscription<T>? source;
    late final StreamController<T> relais;
    relais = StreamController<T>.broadcast(
      onListen: () => source = listen(
        relais.add,
        onError: relais.addError,
        onDone: () => unawaited(relais.close()),
      ),
      onCancel: () async {
        final StreamSubscription<T>? s = source;
        source = null;
        await s?.cancel();
      },
    );
    return relais.stream;
  }
}
