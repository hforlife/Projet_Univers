import 'package:projet_univers/core/preferences/shared_preferences_provider.dart';
import 'package:projet_univers/features/aide/domain/sujet_aide.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'aide_providers.g.dart';

/// Bulles d'aide déjà vues (fermées par « Compris »), mémorisées dans les
/// préférences : une bulle ne s'affiche qu'au premier usage.
@Riverpod(keepAlive: true)
class BullesVues extends _$BullesVues {
  static const String cle = 'aide.bullesVues';

  @override
  Set<SujetAide> build() => <SujetAide>{
    for (final String nom
        in ref.watch(sharedPreferencesProvider).getStringList(cle) ??
            const <String>[])
      ?SujetAide.values.asNameMap()[nom],
  };

  /// Ne plus afficher la bulle de [sujet].
  Future<void> marquerVue(SujetAide sujet) async {
    if (state.contains(sujet)) return;
    state = <SujetAide>{...state, sujet};
    await _enregistrer();
  }

  /// Réafficher toutes les bulles (Paramètres).
  Future<void> reinitialiser() async {
    state = const <SujetAide>{};
    await _enregistrer();
  }

  Future<void> _enregistrer() async {
    try {
      await ref.read(sharedPreferencesProvider).setStringList(cle, <String>[
        for (final SujetAide s in state) s.name,
      ]);
    } on Exception {
      // Préférence de confort : en cas d'échec, la bulle reviendra.
    }
  }
}
