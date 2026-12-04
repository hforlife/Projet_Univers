// Pilote du benchmark (lot V3-1), exécuté sur le poste : reçoit les
// mesures de integration_test/perf/benchmark_test.dart, écrit le rapport
// JSON dans build/perf/ et le compare à la mesure de référence.
//
// - Référence : integration_test/perf/reference.json (versionnée), sinon
//   le dernier rapport (build/perf/dernier.json).
// - Échec (code de sortie 1) si une mesure régresse de plus de 10 %.
// - PERF_MAJ_REFERENCE=1 remplace la référence par ce rapport.
// - build/perf/demarrage.json (écrit par tool/benchmark.sh) est ajouté au
//   rapport s'il existe.
import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

const String dossier = 'build/perf';
const String fichierReference = 'integration_test/perf/reference.json';

/// Régression tolérée : 10 %.
const double tolerance = 0.10;

/// Objectifs de la section 3 de Version 3.md : (clé, seuil, plus petit
/// est mieux).
const List<(String, num, bool)> objectifs = <(String, num, bool)>[
  ('demarrage_ms', 1500, true),
  ('ouverture_index_ms', 1500, true),
  ('ouverture_fiche_ms_90pc', 80, true),
  ('defilement_grille.images_par_seconde_90pc', 60, false),
  ('defilement_explorateur.images_par_seconde_90pc', 60, false),
  ('recherche_ms_max', 50, true),
  ('graphe.images_par_seconde_90pc', 60, false),
  ('toile.images_par_seconde_90pc', 60, false),
  ('saisie.pire_image_ms', 100, true),
  ('carte_8k.images_par_seconde_90pc', 60, false),
  // Univers de 10 000 fiches (l'objectif en vise 5 000), carte 8K ouverte.
  ('memoire_propre_mo', 300, true),
];

Future<void> main() => integrationDriver(
  responseDataCallback: (Map<String, dynamic>? donnees) async {
    final Map<String, Object?> mesures = <String, Object?>{
      ...?(donnees?['mesures'] as Map<String, dynamic>?),
    };
    final File demarrage = File('$dossier/demarrage.json');
    if (demarrage.existsSync()) {
      mesures.addAll(
        jsonDecode(demarrage.readAsStringSync()) as Map<String, dynamic>,
      );
    }
    final Map<String, num> plat = aplatir(mesures);
    final Map<String, Object?> rapport = <String, Object?>{
      'date': DateTime.now().toIso8601String(),
      'machine':
          '${Platform.operatingSystem} '
          '${Platform.localHostname} (${Platform.numberOfProcessors} cœurs)',
      'mesures': mesures,
    };

    Directory(dossier).createSync(recursive: true);
    final File precedent = File(fichierReference).existsSync()
        ? File(fichierReference)
        : File('$dossier/dernier.json');
    final Map<String, num>? avant = precedent.existsSync()
        ? aplatir(
            (jsonDecode(precedent.readAsStringSync())
                    as Map<String, dynamic>)['mesures']
                as Map<String, dynamic>,
          )
        : null;

    final String texte = const JsonEncoder.withIndent('  ').convert(rapport);
    final String horodatage = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    File('$dossier/rapport-$horodatage.json').writeAsStringSync(texte);
    File('$dossier/dernier.json').writeAsStringSync(texte);
    if (Platform.environment['PERF_MAJ_REFERENCE'] == '1') {
      File(fichierReference).writeAsStringSync(texte);
      stdout.writeln('Référence mise à jour : $fichierReference');
    }

    // --- Objectifs ---------------------------------------------------------
    stdout.writeln('\nObjectifs (Version 3.md, section 3)');
    for (final (String cle, num seuil, bool petit) in objectifs) {
      final num? v = plat[cle];
      final String etat = v == null
          ? '—'
          : (petit ? v < seuil : v >= seuil)
          ? 'OK'
          : 'NON';
      stdout.writeln(
        '  ${etat.padRight(3)} $cle = ${v ?? 'non mesuré'} '
        '(${petit ? '<' : '≥'} $seuil)',
      );
    }

    // --- Comparaison -------------------------------------------------------
    if (avant == null) {
      stdout.writeln('\nPas de mesure précédente : rien à comparer.');
      return;
    }
    stdout.writeln('\nComparaison avec ${precedent.path}');
    final List<String> regressions = <String>[];
    for (final MapEntry<String, num> e in plat.entries) {
      final num? a = avant[e.key];
      final bool? petit = sensDe(e.key);
      if (a == null || petit == null || a == 0) continue;
      final double ecart = (e.value - a) / a.abs();
      final double pire = petit ? ecart : -ecart;
      final String signe = ecart >= 0 ? '+' : '';
      final bool significatif = (e.value - a).abs() >= plancher(e.key);
      final String marque = pire > tolerance && significatif
          ? '  ← RÉGRESSION'
          : '';
      stdout.writeln(
        '  ${e.key}: $a → ${e.value} '
        '($signe${(ecart * 100).toStringAsFixed(1)} %)$marque',
      );
      if (marque.isNotEmpty) regressions.add(e.key);
    }
    if (regressions.isNotEmpty) {
      stderr.writeln(
        '\n${regressions.length} régression(s) de plus de 10 % : '
        '${regressions.join(', ')}',
      );
      // integrationDriver termine par exit(0) : sortir ici.
      exit(1);
    }
  },
);

/// `{a: {b: 1}}` → `{a.b: 1}` (nombres seulement).
Map<String, num> aplatir(Map<String, Object?> m, [String prefixe = '']) {
  final Map<String, num> r = <String, num>{};
  for (final MapEntry<String, Object?> e in m.entries) {
    final String cle = '$prefixe${e.key}';
    switch (e.value) {
      case final num n:
        r[cle] = n;
      case final Map<String, Object?> sous:
        r.addAll(aplatir(sous, '$cle.'));
      case final Map<dynamic, dynamic> sous:
        r.addAll(aplatir(sous.cast<String, Object?>(), '$cle.'));
    }
  }
  return r;
}

/// `true` si une valeur plus petite est meilleure, `false` si plus grande
/// est meilleure, `null` si ce n'est pas une mesure de performance.
bool? sensDe(String cle) => switch (cle) {
  _ when cle.startsWith('univers_') => null,
  _ when cle.endsWith('.images') => null,
  _ when cle.contains('images_par_seconde') => false,
  _
      when cle.endsWith('_ms') ||
          cle.contains('_ms_') ||
          cle.endsWith('_mo') ||
          cle.contains('part_images_lentes') =>
    true,
  _ => null,
};

/// Écart absolu en dessous duquel une variation est du bruit de mesure.
num plancher(String cle) => switch (cle) {
  _ when cle.endsWith('_mo') => 10,
  _ when cle.contains('part_images_lentes') => 0.02,
  _ when cle.contains('images_par_seconde') => 3,
  _ => 2, // millisecondes
};
