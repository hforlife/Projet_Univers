import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:projet_univers/core/erreurs/journal_erreurs.dart';
import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/features/coffres/application/coffre_ouvert.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/index/index_coffre.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/graphe/application/moteur_graphe.dart';
import 'package:projet_univers/features/graphe/data/graphe_repository.dart';
import 'package:projet_univers/features/graphe/domain/graphe_donnees.dart';
import 'package:projet_univers/features/toiles/application/toiles_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'graphe_providers.g.dart';

/// Graphe complet du coffre ouvert, reconstruit quand l'index change.
@riverpod
Future<GrapheDonnees> grapheCoffre(Ref ref) async {
  final List<ResumeFiche> fiches =
      ref.watch(fichesIndexeesProvider).value ?? const <ResumeFiche>[];
  final IndexCoffre? index = ref.watch(
    coffreOuvertControleurProvider.select((CoffreOuvert? o) => o?.index),
  );
  if (index == null) return GrapheDonnees.vide();
  // Les toiles changent aussi le graphe quand elles y figurent.
  final bool avecToiles = ref.watch(toilesDansGrapheProvider);
  if (avecToiles) ref.watch(toilesIndexeesProvider);
  return await GrapheRepository(index).charger(fiches, avecToiles: avecToiles);
}

/// Voisinage d'une fiche (graphe miniature), relu quand l'index change.
@riverpod
Future<GrapheDonnees> grapheLocal(Ref ref, String id, int profondeur) async {
  // Signal de changement de l'index (liste déjà tenue par l'espace).
  ref.watch(fichesIndexeesProvider);
  final IndexCoffre? index = ref.watch(
    coffreOuvertControleurProvider.select((CoffreOuvert? o) => o?.index),
  );
  if (index == null) return GrapheDonnees.vide();
  return await GrapheRepository(
    index,
  ).chargerVoisinage(id, profondeur: profondeur);
}

/// Afficher les toiles comme des nœuds du graphe (préférence locale).
@Riverpod(keepAlive: true)
class ToilesDansGraphe extends _$ToilesDansGraphe {
  static const String cle = 'graphe.toiles';

  @override
  bool build() => ref.watch(sharedPreferencesProvider).getBool(cle) ?? false;

  Future<void> basculer() async {
    state = !state;
    try {
      await ref.read(sharedPreferencesProvider).setBool(cle, state);
    } on Object catch (erreur, pile) {
      JournalErreurs.consigner(
        EchecPreferences(
          message: 'Préférence du graphe non enregistrée.',
          cle: cle,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
  }
}

/// Fabrique du moteur de simulation (remplaçable dans les tests).
@riverpod
MoteurGraphe Function() fabriqueMoteur(Ref ref) => MoteurIsole.new;

/// Réglages du graphe (préférences locales).
class ReglagesGraphe {
  const new({required this.plafond, required this.localParDefaut});

  /// Nombre maximal de nœuds affichés.
  final int plafond;

  /// Ouvrir le graphe en vue locale (mode économe).
  final bool localParDefaut;

  static const int plafondMin = 50;
  static const int plafondMax = 5000;
}

@Riverpod(keepAlive: true)
class ReglagesGrapheControleur extends _$ReglagesGrapheControleur {
  static const String clePlafond = 'graphe.plafond';

  /// Mobile : économe par défaut (vue locale, 300 nœuds au plus).
  static bool get _mobile => Platform.isAndroid || Platform.isIOS;

  @override
  ReglagesGraphe build() {
    final int? plafond = ref
        .watch(sharedPreferencesProvider)
        .getInt(clePlafond);
    return ReglagesGraphe(
      plafond: (plafond ?? (_mobile ? 300 : 3000)).clamp(
        ReglagesGraphe.plafondMin,
        ReglagesGraphe.plafondMax,
      ),
      localParDefaut: _mobile,
    );
  }

  Future<void> changerPlafond(int plafond) async {
    state = ReglagesGraphe(
      plafond: plafond,
      localParDefaut: state.localParDefaut,
    );
    try {
      await ref.read(sharedPreferencesProvider).setInt(clePlafond, plafond);
    } on Object catch (erreur, pile) {
      JournalErreurs.consigner(
        EchecPreferences(
          message: 'Plafond du graphe non enregistré.',
          cle: clePlafond,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
  }
}
