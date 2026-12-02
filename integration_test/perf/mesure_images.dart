import 'dart:math' as math;

import 'package:flutter/scheduler.dart';

/// Statistiques des images affichées pendant une action (temps réels du
/// moteur : thread d'interface et thread GPU).
class StatsImages {
  const new({
    required this.images,
    required this.secondes,
    required this.interfaceMediane,
    required this.interface90,
    required this.gpuMediane,
    required this.gpu90,
    required this.pire,
    required this.partLentes,
  });

  /// Rien n'a été dessiné.
  static const StatsImages vide = StatsImages(
    images: 0,
    secondes: 0,
    interfaceMediane: 0,
    interface90: 0,
    gpuMediane: 0,
    gpu90: 0,
    pire: 0,
    partLentes: 0,
  );

  /// Budget d'une image à 60 images/s.
  static const double budgetMs = 1000 / 60;

  final int images;
  final double secondes;
  final double interfaceMediane;
  final double interface90;
  final double gpuMediane;
  final double gpu90;

  /// Pire image (ms, le plus lent des deux threads).
  final double pire;

  /// Part des images au-delà du budget de 16,7 ms (0 à 1).
  final double partLentes;

  /// Images par seconde que la machine pourrait tenir, d'après le
  /// 90ᵉ centile du thread le plus lent (les deux travaillent en
  /// parallèle).
  double get imagesParSeconde {
    final double ms = math.max(interface90, gpu90);
    return ms <= 0 ? 0 : math.min(1000 / ms, 1000);
  }

  Map<String, num> versJson() => <String, num>{
    'images': images,
    'interface_ms_mediane': _arrondi(interfaceMediane),
    'interface_ms_90pc': _arrondi(interface90),
    'gpu_ms_mediane': _arrondi(gpuMediane),
    'gpu_ms_90pc': _arrondi(gpu90),
    'pire_image_ms': _arrondi(pire),
    'part_images_lentes': _arrondi(partLentes, 3),
    'images_par_seconde_90pc': _arrondi(imagesParSeconde),
  };

  static double _arrondi(double v, [int decimales = 1]) =>
      double.parse(v.toStringAsFixed(decimales));
}

/// Collecte les [FrameTiming] pendant [action].
Future<StatsImages> mesurerImages(Future<void> Function() action) async {
  final List<FrameTiming> images = <FrameTiming>[];
  void collecter(List<FrameTiming> t) => images.addAll(t);
  SchedulerBinding.instance.addTimingsCallback(collecter);
  final Stopwatch chrono = Stopwatch()..start();
  try {
    await action();
    // Les temps arrivent par paquets : laisser passer le dernier.
    await Future<void>.delayed(const Duration(milliseconds: 250));
  } finally {
    SchedulerBinding.instance.removeTimingsCallback(collecter);
  }
  if (images.isEmpty) return StatsImages.vide;
  List<double> tries(Duration Function(FrameTiming t) d) =>
      <double>[for (final FrameTiming t in images) d(t).inMicroseconds / 1000]
        ..sort();
  final List<double> ui = tries((FrameTiming t) => t.buildDuration);
  final List<double> gpu = tries((FrameTiming t) => t.rasterDuration);
  final List<double> pires = <double>[
    for (final FrameTiming t in images)
      math.max(
            t.buildDuration.inMicroseconds,
            t.rasterDuration.inMicroseconds,
          ) /
          1000,
  ];
  return StatsImages(
    images: images.length,
    secondes: chrono.elapsedMilliseconds / 1000,
    interfaceMediane: centile(ui, 0.5),
    interface90: centile(ui, 0.9),
    gpuMediane: centile(gpu, 0.5),
    gpu90: centile(gpu, 0.9),
    pire: pires.reduce(math.max),
    partLentes:
        pires.where((double ms) => ms > StatsImages.budgetMs).length /
        pires.length,
  );
}

/// Centile [p] (0 à 1) d'une liste TRIÉE.
double centile(List<double> tries, double p) => tries.isEmpty
    ? 0
    : tries[(tries.length * p).floor().clamp(0, tries.length - 1)];
