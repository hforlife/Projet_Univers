import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/widgets/decor_univers.dart';
import 'package:projet_univers/core/widgets/etat_vide.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/toiles/application/toiles_providers.dart';
import 'package:projet_univers/features/toiles/application/toiles_service.dart';
import 'package:projet_univers/features/toiles/domain/toile.dart';
import 'package:projet_univers/features/toiles/presentation/apercu_toile.dart';

/// Écran d'une toile. Au lot V2-1 : aperçu en lecture seule (l'éditeur
/// arrive au lot V2-2).
class ToileScreen extends ConsumerStatefulWidget {
  const new({required this.chemin, super.key});

  /// Chemin relatif du `.canvas`.
  final String chemin;

  @override
  ConsumerState<ToileScreen> createState() => _ToileScreenState();
}

class _ToileScreenState extends ConsumerState<ToileScreen> {
  Result<Toile>? _toile;

  @override
  void initState() {
    super.initState();
    unawaited(_charger());
  }

  Future<void> _charger() async {
    final ToilesService? service = ref.read(toilesServiceProvider);
    if (service == null) return;
    final Result<Toile> r = await service.lire(widget.chemin);
    if (mounted) setState(() => _toile = r);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(Toile.titreDe(widget.chemin))),
      body: FondUnivers(
        intensite: 0.4,
        child: switch (_toile) {
          null => const Center(child: CircularProgressIndicator()),
          Echec<Toile>(:final Failure failure) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(messageEchec(l10n, failure)),
            ),
          ),
          Succes<Toile>(:final Toile valeur) when valeur.elements.isEmpty =>
            EtatVide(
              icone: Icons.dashboard_outlined,
              titre: l10n.toileVide,
              detail: l10n.toileApercuInfo,
            ),
          Succes<Toile>(:final Toile valeur) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Material(
                color: theme.colorScheme.surfaceContainer,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Text(
                    l10n.toileApercuInfo,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ),
              Expanded(child: ApercuToile(toile: valeur)),
            ],
          ),
        },
      ),
    );
  }
}
