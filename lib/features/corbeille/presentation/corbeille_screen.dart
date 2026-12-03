import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/widgets/etat_vide.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/corbeille/application/corbeille_providers.dart';
import 'package:projet_univers/features/corbeille/data/corbeille_repository.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/presentation/dialogues_fiche.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesCorbeille {
  static Key restaurer(String id) => Key('corbeille.restaurer.$id');
  static Key effacer(String id) => Key('corbeille.effacer.$id');
  static const Key vider = Key('corbeille.vider');
}

/// Corbeille : fiches supprimées depuis moins de 30 jours, à restaurer
/// ou à effacer pour de bon.
class CorbeilleScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<CorbeilleScreen> createState() => _CorbeilleScreenState();
}

class _CorbeilleScreenState extends ConsumerState<CorbeilleScreen> {
  bool _occupe = false;

  Future<void> _faire(Future<void> Function() action) async {
    setState(() => _occupe = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _occupe = false);
      ref.invalidate(elementsCorbeilleProvider);
    }
  }

  Future<void> _restaurer(ElementCorbeille e) => _faire(() async {
    final EntiteService? service = ref.read(entiteServiceProvider);
    if (service == null) return;
    final Result<Entite> r = await service.restaurer(e.id);
    if (!mounted) return;
    switch (r) {
      case Succes<Entite>():
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context).corbeilleRestauree(e.titre),
            ),
          ),
        );
      case Echec<Entite>(:final failure):
        afficherEchec(context, failure);
    }
  });

  Future<void> _effacer(ElementCorbeille e) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool ok = await DialoguesFiche.confirmer(
      context,
      titre: l10n.corbeilleEffacer,
      message: l10n.corbeilleEffacerConfirmation(e.titre),
      action: l10n.corbeilleEffacer,
    );
    final CorbeilleRepository? c = ref.read(corbeilleProvider);
    if (!ok || c == null || !mounted) return;
    await _faire(() async {
      final Result<void> r = await c.effacer(e.id);
      if (r case Echec<void>(:final failure) when mounted) {
        afficherEchec(context, failure);
      }
    });
  }

  Future<void> _vider(int nombre) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool ok = await DialoguesFiche.confirmer(
      context,
      titre: l10n.corbeilleVider,
      message: l10n.corbeilleViderConfirmation(nombre),
      action: l10n.corbeilleVider,
    );
    final CorbeilleRepository? c = ref.read(corbeilleProvider);
    if (!ok || c == null || !mounted) return;
    await _faire(() async {
      final Result<void> r = await c.vider();
      if (r case Echec<void>(:final failure) when mounted) {
        afficherEchec(context, failure);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final List<ElementCorbeille>? elements = ref
        .watch(elementsCorbeilleProvider)
        .value;
    final String locale = Localizations.localeOf(context).toLanguageTag();
    final DateFormat format = DateFormat.yMMMd(locale);
    final DateTime maintenant = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.corbeilleTitre),
        actions: <Widget>[
          if (elements != null && elements.isNotEmpty)
            TextButton.icon(
              key: ClesCorbeille.vider,
              onPressed: _occupe ? null : () => _vider(elements.length),
              icon: const Icon(Icons.delete_forever_outlined),
              label: Text(l10n.corbeilleVider),
            ),
        ],
      ),
      body: switch (elements) {
        null => const Center(child: CircularProgressIndicator()),
        final List<ElementCorbeille> l when l.isEmpty => EtatVide(
          icone: Icons.delete_outline,
          titre: l10n.corbeilleVide,
          detail: l10n.corbeilleVideDetail,
        ),
        final List<ElementCorbeille> l => Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Largeurs.contenuMax),
            child: ListView(
              padding: const EdgeInsets.all(Espacements.m),
              children: <Widget>[
                Text(
                  l10n.corbeilleExplication,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: Espacements.m),
                if (_occupe) const LinearProgressIndicator(),
                for (final ElementCorbeille e in l)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.description_outlined),
                      title: Text(e.titre),
                      subtitle: Text(
                        l10n.corbeilleElement(
                          e.chemin,
                          format.format(e.supprimeLe),
                          e.expireLe
                              .difference(maintenant)
                              .inDays
                              .clamp(0, CorbeilleRepository.duree.inDays),
                        ),
                      ),
                      trailing: Wrap(
                        spacing: Espacements.xs,
                        children: <Widget>[
                          IconButton(
                            key: ClesCorbeille.effacer(e.id),
                            tooltip: l10n.corbeilleEffacer,
                            icon: const Icon(Icons.delete_forever_outlined),
                            onPressed: _occupe ? null : () => _effacer(e),
                          ),
                          FilledButton.tonal(
                            key: ClesCorbeille.restaurer(e.id),
                            onPressed: _occupe
                                ? null
                                : () => unawaited(_restaurer(e)),
                            child: Text(l10n.corbeilleRestaurer),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      },
    );
  }
}
