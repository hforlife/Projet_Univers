import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/widgets/etat_vide.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/application/manuscrit_service.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/dialogues_fiche.dart';

/// Manuscrit : chapitres ordonnés (glisser-déposer) et compteur de mots.
class ManuscritScreen extends ConsumerStatefulWidget {
  const new({this.avecBarre = true, super.key});

  /// Barre de titre propre ; masquée quand l'écran est une section de
  /// l'espace de travail.
  final bool avecBarre;

  @override
  ConsumerState<ManuscritScreen> createState() => _ManuscritScreenState();
}

class _ManuscritScreenState extends ConsumerState<ManuscritScreen> {
  List<Chapitre>? _chapitres;
  Failure? _erreur;

  ManuscritService? get _service => ref.read(manuscritServiceProvider);

  @override
  void initState() {
    super.initState();
    unawaited(_charger());
  }

  Future<void> _charger() async {
    final ManuscritService? service = _service;
    if (service == null) return;
    final Result<List<Chapitre>> r = await service.lister();
    if (!mounted) return;
    setState(() {
      _chapitres = r.valeurOuNull;
      _erreur = r.failureOuNull;
    });
  }

  Future<void> _deplacer(int ancien, int nouveau) async {
    final List<Chapitre>? actuels = _chapitres;
    final ManuscritService? service = _service;
    if (actuels == null || service == null) return;
    final List<Chapitre> ordre = <Chapitre>[...actuels];
    // onReorderItem donne l'indice APRÈS retrait de l'élément déplacé.
    ordre.insert(nouveau, ordre.removeAt(ancien));
    setState(() => _chapitres = ordre);
    final Result<List<Chapitre>> r = await service.reordonner(ordre);
    if (!mounted) return;
    switch (r) {
      case Succes<List<Chapitre>>(:final List<Chapitre> valeur):
        setState(() => _chapitres = valeur);
      case Echec<List<Chapitre>>(:final Failure failure):
        afficherEchec(context, failure);
        await _charger();
    }
  }

  Future<void> _creer() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ManuscritService? service = _service;
    if (service == null) return;
    final String? titre = await DialoguesFiche.demanderTexte(
      context,
      titre: l10n.manuscritNouveau,
      libelle: l10n.ficheTitre,
      messageVide: l10n.ficheTitreVide,
    );
    if (titre == null || !mounted) return;
    final Result<Entite> r = await service.creer(
      titre,
      _chapitres ?? const <Chapitre>[],
    );
    if (!mounted) return;
    switch (r) {
      case Succes<Entite>(:final Entite valeur):
        await ActionsFiches.ouvrir(context, valeur.chemin!);
        await _charger();
      case Echec<Entite>(:final Failure failure):
        afficherEchec(context, failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final List<Chapitre>? chapitres = _chapitres;
    final Failure? erreur = _erreur;
    final int total = <int>[
      for (final Chapitre c in chapitres ?? const <Chapitre>[]) c.mots,
    ].fold<int>(0, (int a, int b) => a + b);

    return Scaffold(
      appBar: widget.avecBarre
          ? AppBar(title: Text(l10n.manuscritTitre))
          : null,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _creer,
        icon: const Icon(Icons.add),
        label: Text(l10n.manuscritNouveau),
      ),
      body: switch ((chapitres, erreur)) {
        (_, final Failure e) => Center(child: Text(messageEchec(l10n, e))),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final List<Chapitre> liste, _) when liste.isEmpty => EtatVide(
          icone: Icons.menu_book_outlined,
          titre: l10n.manuscritAucun,
          detail: l10n.manuscritAucunDetail,
          action: FilledButton.icon(
            onPressed: _creer,
            icon: const Icon(Icons.add),
            label: Text(l10n.manuscritNouveau),
          ),
        ),
        (final List<Chapitre> liste, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(Espacements.m),
              child: Text(
                '${l10n.manuscritTotal(l10n.compteurMots(total), liste.length)}'
                '\n${l10n.manuscritAideOrdre}',
                style: theme.textTheme.bodyMedium,
              ),
            ),
            Expanded(
              child: ReorderableListView.builder(
                padding: const EdgeInsets.only(bottom: Espacements.xxl * 2),
                itemCount: liste.length,
                onReorderItem: (int a, int b) => unawaited(_deplacer(a, b)),
                itemBuilder: (BuildContext context, int i) => ListTile(
                  key: ValueKey<String>(liste[i].chemin),
                  leading: CircleAvatar(child: Text('${i + 1}')),
                  title: Text(liste[i].titre),
                  subtitle: Text(l10n.compteurMots(liste[i].mots)),
                  onTap: () async {
                    await ActionsFiches.ouvrir(context, liste[i].chemin);
                    await _charger();
                  },
                ),
              ),
            ),
          ],
        ),
      },
    );
  }
}
