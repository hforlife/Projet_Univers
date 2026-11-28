import 'dart:async';

import 'package:path/path.dart' as p;
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:watcher/watcher.dart';

/// Flux des événements « fichier ajouté / modifié / supprimé » sous un
/// dossier (remplaçable dans les tests).
typedef FabriqueSurveillance = Stream<WatchEvent> Function(String racine);

/// Changements traités ensemble : chemins RELATIFS (avec `/`) des notes
/// touchées, et `complet` si un tri fin est inutile (trop de fichiers :
/// dossier déplacé, synchronisation en masse) et qu'il vaut mieux tout
/// resynchroniser.
typedef LotChangements = ({Set<String> chemins, bool complet});

/// Surveille les modifications faites HORS de l'appli (Obsidian, un
/// éditeur de texte, une synchronisation de fichiers) dans un coffre.
///
/// Les événements sont regroupés : rien n'est émis tant que des
/// fichiers bougent encore ([delai] sans événement). Seules les notes
/// `.md` et les toiles `.canvas` visibles comptent : dossiers cachés
/// (`.univers`, `.obsidian`) et fichiers temporaires sont ignorés.
///
/// Les écritures de l'appli elle-même sont aussi vues ; elles sont sans
/// effet car l'index les connaît déjà (même empreinte).
class SurveillanceCoffre {
  new({
    required this.racine,
    FabriqueSurveillance? fabrique,
    this.delai = const Duration(milliseconds: 400),
    this.seuilComplet = 300,
  }) : _fabrique = fabrique ?? _systeme;

  final String racine;
  final FabriqueSurveillance _fabrique;
  final Duration delai;

  /// Au-delà de ce nombre de notes touchées, le lot est `complet`.
  final int seuilComplet;

  final StreamController<LotChangements> _sortie =
      StreamController<LotChangements>.broadcast();
  StreamSubscription<WatchEvent>? _abonnement;
  Timer? _minuteur;
  final Set<String> _enAttente = <String>{};

  /// Lots de changements, après regroupement.
  Stream<LotChangements> get changements => _sortie.stream;

  bool get active => _abonnement != null;

  static Stream<WatchEvent> _systeme(String racine) =>
      DirectoryWatcher(racine).events;

  void demarrer() {
    if (_abonnement != null) return;
    _abonnement = _fabrique(racine).listen(
      _recevoir,
      // Dossier supprimé, limite inotify atteinte… : la surveillance
      // s'arrête, l'appli reste utilisable (synchronisation à l'ouverture).
      onError: (Object _) => unawaited(arreter()),
    );
  }

  Future<void> arreter() async {
    _minuteur?.cancel();
    _minuteur = null;
    _enAttente.clear();
    await _abonnement?.cancel();
    _abonnement = null;
  }

  Future<void> fermer() async {
    await arreter();
    await _sortie.close();
  }

  /// Chemin relatif de [absolu] s'il désigne une note (`.md`) ou une toile
  /// (`.canvas`) à surveiller.
  String? notePertinente(String absolu) {
    if (!p.isWithin(racine, absolu)) return null;
    final List<String> parties = p.split(p.relative(absolu, from: racine));
    for (final String s in parties) {
      if (s.startsWith('.')) return null; // caché ou temporaire
    }
    final String nom = parties.last.toLowerCase();
    if (!nom.endsWith('.md') && !nom.endsWith('.canvas')) return null;
    if (parties.last.startsWith(EcritureAtomique.prefixeTemporaire)) {
      return null;
    }
    return parties.join('/');
  }

  void _recevoir(WatchEvent e) {
    final String? relatif = notePertinente(e.path);
    if (relatif == null) return;
    _enAttente.add(relatif);
    _minuteur?.cancel();
    _minuteur = Timer(delai, _emettre);
  }

  void _emettre() {
    _minuteur = null;
    if (_enAttente.isEmpty || _sortie.isClosed) return;
    final Set<String> lot = Set<String>.of(_enAttente);
    _enAttente.clear();
    _sortie.add((chemins: lot, complet: lot.length > seuilComplet));
  }
}
