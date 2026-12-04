// Pilote des profils (integration_test/perf/profil_*_test.dart) : écrit
// la chronologie reçue dans build/perf/profil.json.
import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  responseDataCallback: (Map<String, dynamic>? donnees) async {
    final Object? timeline = donnees?['timeline'];
    if (timeline == null) return;
    Directory('build/perf').createSync(recursive: true);
    File('build/perf/profil.json').writeAsStringSync(jsonEncode(timeline));
  },
);
