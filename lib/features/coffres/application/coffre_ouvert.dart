import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/coffres/domain/coffre.dart';

/// Coffre actuellement ouvert, avec son index SQLite.
///
/// Il n'y a qu'un coffre ouvert à la fois ; son index est fermé quand
/// on en ouvre un autre, qu'on le ferme ou que l'appli s'arrête.
class CoffreOuvert {
  CoffreOuvert({required this.coffre, required this.index});

  final Coffre coffre;
  final IndexCoffre index;

  bool _ferme = false;

  /// Ferme l'index. Sans effet si c'est déjà fait.
  Future<void> fermer() async {
    if (_ferme) return;
    _ferme = true;
    await index.close();
  }
}
