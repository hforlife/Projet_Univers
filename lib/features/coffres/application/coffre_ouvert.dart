import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/coffres/domain/coffre.dart';

/// Coffre actuellement ouvert, avec son index SQLite.
///
/// Il n'y a qu'un coffre ouvert à la fois ; son index est fermé quand
/// on en ouvre un autre, qu'on le ferme ou que l'appli s'arrête.
class CoffreOuvert {
  new({required this.coffre, required this.index}) : _etat = _EtatIndex();

  new _partage({
    required this.coffre,
    required this.index,
    required this._etat,
  });

  final Coffre coffre;
  final IndexCoffre index;

  /// Partagé entre les copies : l'index n'est fermé qu'une fois.
  final _EtatIndex _etat;

  /// Même index, coffre mis à jour (config modifiée).
  CoffreOuvert avecCoffre(Coffre nouveau) =>
      CoffreOuvert._partage(coffre: nouveau, index: index, etat: _etat);

  /// Ferme l'index. Sans effet si c'est déjà fait.
  Future<void> fermer() async {
    if (_etat.ferme) return;
    _etat.ferme = true;
    await index.close();
  }
}

class _EtatIndex {
  bool ferme = false;
}
