import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'epoque_courante.g.dart';

/// Époque choisie avec le curseur du graphe ou d'une carte, en jours
/// absolus (début, fin) ; `null` : toutes les époques. Partagée : la
/// carte montre le fond de l'époque choisie dans le graphe, et
/// inversement.
@Riverpod(keepAlive: true)
class EpoqueCourante extends _$EpoqueCourante {
  @override
  (int, int)? build() => null;

  // Un setter ne convient pas à un Notifier lu par ref.read(...notifier).
  // ignore: use_setters_to_change_properties
  void choisir((int, int)? epoque) => state = epoque;
}
