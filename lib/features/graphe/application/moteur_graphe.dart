import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:projet_univers/features/graphe/domain/graphe_donnees.dart';
import 'package:projet_univers/features/graphe/domain/simulation_forces.dart';

/// Fait tourner la simulation d'un graphe et publie les positions.
///
/// Deux implémentations : [MoteurIsole] (production : calculs dans un
/// isolate, l'interface ne ralentit jamais) et [MoteurLocal] (tests, et
/// repli si un isolate ne peut pas être créé).
abstract interface class MoteurGraphe {
  /// Positions `[x0, y0, x1, y1, …]` (coordonnées du monde), par lots.
  Stream<Float32List> get positions;

  /// Vrai tant que la disposition bouge.
  bool get actif;

  /// (Re)démarre avec un nouveau graphe ; [precedentes] donne les
  /// positions déjà connues par id (la disposition reste stable quand on
  /// change de filtre).
  void demarrer(
    GrapheDonnees graphe, {
    Map<String, (double, double)> precedentes,
  });

  void fixer(int noeud, double x, double y);
  void liberer(int noeud);
  void rechauffer();
  Future<void> fermer();
}

/// Aplatit les arêtes en `[s0, c0, s1, c1, …]`.
Int32List aretesAPlat(GrapheDonnees g) {
  final Int32List a = Int32List(g.aretes.length * 2);
  for (int i = 0; i < g.aretes.length; i++) {
    a[2 * i] = g.aretes[i].source;
    a[2 * i + 1] = g.aretes[i].cible;
  }
  return a;
}

/// Positions de départ : celles connues, sinon une spirale (simulation).
Float64List? positionsDepart(
  GrapheDonnees g,
  Map<String, (double, double)> precedentes,
) {
  if (precedentes.isEmpty) return null;
  final SimulationForces neuve = SimulationForces(
    n: g.noeuds.length,
    aretes: Int32List(0),
  );
  final Float64List p = neuve.positions;
  for (int i = 0; i < g.noeuds.length; i++) {
    final (double, double)? connu = precedentes[g.noeuds[i].id];
    if (connu != null) {
      p[2 * i] = connu.$1;
      p[2 * i + 1] = connu.$2;
    }
  }
  return p;
}

// ---------------------------------------------------------------------------
// Moteur dans un isolate.
// ---------------------------------------------------------------------------

/// Messages de l'interface vers l'isolate.
sealed class _Ordre {
  const new();
}

final class _Demarrer extends _Ordre {
  const new(this.n, this.aretes, this.depart);
  final int n;
  final TransferableTypedData aretes;
  final TransferableTypedData? depart;
}

final class _Fixer extends _Ordre {
  const new(this.noeud, this.x, this.y);
  final int noeud;
  final double x;
  final double y;
}

final class _Liberer extends _Ordre {
  const new(this.noeud);
  final int noeud;
}

final class _Rechauffer extends _Ordre {
  const new();
}

final class _Arreter extends _Ordre {
  const new();
}

/// Réponse de l'isolate : positions, et état « au repos ».
final class _Lot {
  const new(this.positions, {required this.actif});
  final TransferableTypedData positions;
  final bool actif;
}

/// Calculs dans un isolate dédié ; les positions arrivent à l'interface au
/// plus une fois par image (~16 ms), transférées sans copie.
class MoteurIsole implements MoteurGraphe {
  new();

  /// Temps de calcul maximal par lot, pour garder des envois réguliers.
  static const Duration budget = Duration(milliseconds: 12);
  static const Duration cadence = Duration(milliseconds: 16);

  final StreamController<Float32List> _sortie =
      StreamController<Float32List>.broadcast();
  final ReceivePort _reception = ReceivePort();
  Isolate? _isolate;
  SendPort? _envoi;
  final List<_Ordre> _enAttente = <_Ordre>[];
  bool _actif = false;
  bool _demarrage = false;

  @override
  Stream<Float32List> get positions => _sortie.stream;

  @override
  bool get actif => _actif;

  Future<void> _lancer() async {
    if (_demarrage) return;
    _demarrage = true;
    _reception.listen((Object? message) {
      switch (message) {
        case final SendPort port:
          _envoi = port;
          _enAttente
            ..forEach(port.send)
            ..clear();
        case _Lot(:final TransferableTypedData positions, :final bool actif):
          _actif = actif;
          if (!_sortie.isClosed) {
            _sortie.add(positions.materialize().asFloat32List());
          }
      }
    });
    _isolate = await Isolate.spawn<SendPort>(
      _boucle,
      _reception.sendPort,
      debugName: 'graphe',
    );
  }

  void _envoyer(_Ordre ordre) {
    final SendPort? port = _envoi;
    if (port == null) {
      _enAttente.add(ordre);
      unawaited(_lancer());
    } else {
      port.send(ordre);
    }
  }

  @override
  void demarrer(
    GrapheDonnees graphe, {
    Map<String, (double, double)> precedentes =
        const <String, (double, double)>{},
  }) {
    _actif = true;
    final Float64List? depart = positionsDepart(graphe, precedentes);
    // Les ordres de démarrage précédents encore en attente sont obsolètes.
    _enAttente.removeWhere((_Ordre o) => o is _Demarrer);
    _envoyer(
      _Demarrer(
        graphe.noeuds.length,
        TransferableTypedData.fromList(<TypedData>[aretesAPlat(graphe)]),
        depart == null
            ? null
            : TransferableTypedData.fromList(<TypedData>[depart]),
      ),
    );
  }

  @override
  void fixer(int noeud, double x, double y) => _envoyer(_Fixer(noeud, x, y));

  @override
  void liberer(int noeud) => _envoyer(_Liberer(noeud));

  @override
  void rechauffer() => _envoyer(const _Rechauffer());

  @override
  Future<void> fermer() async {
    _envoi?.send(const _Arreter());
    _isolate?.kill();
    _reception.close();
    await _sortie.close();
  }

  /// Point d'entrée de l'isolate.
  static void _boucle(SendPort versInterface) {
    final ReceivePort ordres = ReceivePort();
    versInterface.send(ordres.sendPort);
    SimulationForces? sim;
    Timer? minuteur;

    void publier() {
      final SimulationForces? s = sim;
      if (s == null) return;
      versInterface.send(
        _Lot(
          TransferableTypedData.fromList(<TypedData>[s.positionsF32()]),
          actif: s.active,
        ),
      );
    }

    void calculer(Timer _) {
      final SimulationForces? s = sim;
      if (s == null || !s.active) {
        minuteur?.cancel();
        minuteur = null;
        publier();
        return;
      }
      final Stopwatch chrono = Stopwatch()..start();
      do {
        s.pas();
      } while (s.active && chrono.elapsed < budget);
      publier();
    }

    void relancer() {
      minuteur ??= Timer.periodic(cadence, calculer);
    }

    ordres.listen((Object? message) {
      switch (message) {
        case _Demarrer(:final int n, :final aretes, :final depart):
          sim = SimulationForces(
            n: n,
            aretes: aretes.materialize().asInt32List(),
            positionsInitiales: depart?.materialize().asFloat64List(),
          );
          // Positions connues : on part plus « froid » (moins de mouvement).
          if (depart != null) sim!.alpha = 0.3;
          publier();
          relancer();
        case _Fixer(:final int noeud, :final double x, :final double y):
          sim
            ?..fixer(noeud, x, y)
            ..rechauffer();
          relancer();
        case _Liberer(:final int noeud):
          sim?.liberer(noeud);
        case _Rechauffer():
          sim?.rechauffer();
          relancer();
        case _Arreter():
          minuteur?.cancel();
          ordres.close();
      }
    });
  }
}

// ---------------------------------------------------------------------------
// Moteur local (tests, repli).
// ---------------------------------------------------------------------------

/// Même travail sur le thread courant, piloté par un minuteur.
class MoteurLocal implements MoteurGraphe {
  new({this.pasParLot = 20});

  final int pasParLot;
  final StreamController<Float32List> _sortie =
      StreamController<Float32List>.broadcast();
  SimulationForces? _sim;
  Timer? _minuteur;

  SimulationForces? get simulation => _sim;

  @override
  Stream<Float32List> get positions => _sortie.stream;

  @override
  bool get actif => _sim?.active ?? false;

  void _publier() {
    final SimulationForces? s = _sim;
    if (s != null && !_sortie.isClosed) _sortie.add(s.positionsF32());
  }

  void _relancer() {
    _minuteur ??= Timer.periodic(MoteurIsole.cadence, (Timer t) {
      final SimulationForces? s = _sim;
      if (s == null || !s.active) {
        t.cancel();
        _minuteur = null;
        return;
      }
      s.avancer(pasParLot);
      _publier();
    });
  }

  @override
  void demarrer(
    GrapheDonnees graphe, {
    Map<String, (double, double)> precedentes =
        const <String, (double, double)>{},
  }) {
    final Float64List? depart = positionsDepart(graphe, precedentes);
    _sim = SimulationForces(
      n: graphe.noeuds.length,
      aretes: aretesAPlat(graphe),
      positionsInitiales: depart,
    );
    if (depart != null) _sim!.alpha = 0.3;
    _publier();
    _relancer();
  }

  @override
  void fixer(int noeud, double x, double y) {
    _sim
      ?..fixer(noeud, x, y)
      ..rechauffer();
    _relancer();
  }

  @override
  void liberer(int noeud) => _sim?.liberer(noeud);

  @override
  void rechauffer() {
    _sim?.rechauffer();
    _relancer();
  }

  @override
  Future<void> fermer() async {
    _minuteur?.cancel();
    await _sortie.close();
  }
}
