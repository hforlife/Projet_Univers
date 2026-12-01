import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/data/requetes_liens.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';

void main() {
  test('index fermé même si un écran a mis son flux en pause', () async {
    final IndexCoffre index = IndexCoffre.memoire();
    final StreamSubscription<List<ResumeFiche>> abonnement = RequetesLiens(
      index,
    ).fiches().listen((_) {});
    await Future<void>.delayed(const Duration(milliseconds: 50));
    // Comme Riverpod pour un écran masqué (sous une autre page).
    abonnement.pause();
    await index.close().timeout(const Duration(seconds: 5));
    await abonnement.cancel();
  });
}
