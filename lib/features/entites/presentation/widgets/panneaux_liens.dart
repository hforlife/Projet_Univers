import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/domain/config_coffre.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/relation.dart';
import 'package:projet_univers/features/entites/domain/retroliens.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';

/// Libellé traduit d'un type de relation.
String libelleRelation(
  AppLocalizations l10n,
  CatalogueRelations c,
  String code,
) {
  final TypeRelation? t = c.type(code);
  final String? perso = t?.libelle;
  if (perso != null) return perso;
  final String traduit = l10n.relationLibelle('r_$code');
  return traduit.startsWith('r_') ? code : traduit;
}

/// Relations typées déclarées par la fiche (clé `relations`).
class PanneauRelations extends ConsumerWidget {
  const new({required this.relations, required this.surChangement, super.key});

  final List<RelationFiche> relations;
  final ValueChanged<List<RelationFiche>> surChangement;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final CatalogueRelations catalogue = ref.watch(catalogueRelationsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (relations.isEmpty)
          Text(l10n.relationsAucune)
        else
          for (int i = 0; i < relations.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.share_outlined),
              title: Text(
                '${libelleRelation(l10n, catalogue, relations[i].type)} '
                '${relations[i].nomCible}',
              ),
              subtitle: relations[i].libelle == null
                  ? null
                  : Text(relations[i].libelle!),
              onTap: () => ActionsFiches.ouvrirParNom(
                context,
                ref,
                relations[i].nomCible,
              ),
              trailing: IconButton(
                tooltip: l10n.relationsRetirer,
                icon: const Icon(Icons.close),
                onPressed: () =>
                    surChangement(<RelationFiche>[...relations]..removeAt(i)),
              ),
            ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () async {
              final RelationFiche? r = await showDialog<RelationFiche>(
                context: context,
                builder: (BuildContext context) => const _DialogueRelation(),
              );
              if (r != null) surChangement(<RelationFiche>[...relations, r]);
            },
            icon: const Icon(Icons.add),
            label: Text(l10n.relationsAjouter),
          ),
        ),
      ],
    );
  }
}

class _DialogueRelation extends ConsumerStatefulWidget {
  const new();

  @override
  ConsumerState<_DialogueRelation> createState() => _DialogueRelationState();
}

class _DialogueRelationState extends ConsumerState<_DialogueRelation> {
  final GlobalKey<FormState> _formulaire = GlobalKey<FormState>();
  final TextEditingController _precision = TextEditingController();
  String? _type;
  String _cible = '';

  /// Valeur spéciale du menu : créer un type de relation.
  static const String _nouveau = '';

  @override
  void dispose() {
    _precision.dispose();
    super.dispose();
  }

  Future<void> _creerType() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final CatalogueRelations catalogue = ref.read(catalogueRelationsProvider);
    final (String, String)? saisie = await showDialog<(String, String)>(
      context: context,
      builder: (BuildContext context) => const _DialogueNouveauTypeRelation(),
    );
    if (saisie == null || !mounted) return;
    final List<Map<String, Object?>>? entrees = catalogue.nouveauType(
      saisie.$1,
      libelleInverse: saisie.$2,
    );
    if (entrees == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.relationsNouveauInvalide)));
      return;
    }
    final Result<Object?> r = await ref
        .read(coffreOuvertControleurProvider.notifier)
        .modifierConfig(
          (ConfigCoffre c) => c.copyWith(
            typesRelation: <Object?>[...c.typesRelation, ...entrees],
          ),
        );
    if (!mounted) return;
    switch (r) {
      case Succes<Object?>():
        setState(() => _type = entrees.first['code']! as String);
      case Echec<Object?>(:final Failure failure):
        afficherEchec(context, failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final CatalogueRelations catalogue = ref.watch(catalogueRelationsProvider);
    final List<String> titres = <String>{
      for (final NomFiche n
          in ref.watch(nomsFichesProvider).value ?? const <NomFiche>[])
        n.titre,
    }.toList()..sort();

    return AlertDialog(
      title: Text(l10n.relationsAjouter),
      content: Form(
        key: _formulaire,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: InputDecoration(labelText: l10n.relationsType),
              items: <DropdownMenuItem<String>>[
                for (final TypeRelation t in catalogue.types)
                  DropdownMenuItem<String>(
                    value: t.code,
                    child: Text(libelleRelation(l10n, catalogue, t.code)),
                  ),
                DropdownMenuItem<String>(
                  value: _nouveau,
                  child: Text(l10n.relationsNouveauType),
                ),
              ],
              validator: (String? v) =>
                  v == null || v == _nouveau ? l10n.relationsType : null,
              onChanged: (String? v) {
                if (v == _nouveau) {
                  unawaited(_creerType());
                } else {
                  setState(() => _type = v);
                }
              },
            ),
            const SizedBox(height: Espacements.m),
            Autocomplete<String>(
              optionsBuilder: (TextEditingValue v) => v.text.trim().isEmpty
                  ? const Iterable<String>.empty()
                  : titres.where(
                      (String t) =>
                          t.toLowerCase().contains(v.text.trim().toLowerCase()),
                    ),
              onSelected: (String t) => _cible = t,
              fieldViewBuilder:
                  (
                    BuildContext context,
                    TextEditingController controleur,
                    FocusNode focus,
                    VoidCallback valider,
                  ) => TextFormField(
                    controller: controleur,
                    focusNode: focus,
                    decoration: InputDecoration(
                      labelText: l10n.relationsCible,
                      prefixIcon: const Icon(Icons.link),
                    ),
                    onChanged: (String v) => _cible = v,
                    validator: (String? v) =>
                        (v ?? '').trim().isEmpty ? l10n.relationsCible : null,
                  ),
            ),
            const SizedBox(height: Espacements.m),
            TextFormField(
              controller: _precision,
              decoration: InputDecoration(labelText: l10n.relationsPrecision),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.ficheAnnuler),
        ),
        FilledButton(
          onPressed: () {
            final String? type = _type;
            if (!(_formulaire.currentState?.validate() ?? false) ||
                type == null) {
              return;
            }
            Navigator.of(context).pop(
              RelationFiche(
                type: type,
                cible: '[[${_cible.trim()}]]',
                libelle: _precision.text.trim().isEmpty
                    ? null
                    : _precision.text.trim(),
              ),
            );
          },
          child: Text(l10n.relationsAjouter),
        ),
      ],
    );
  }
}

class _DialogueNouveauTypeRelation extends StatefulWidget {
  const new();

  @override
  State<_DialogueNouveauTypeRelation> createState() =>
      _DialogueNouveauTypeRelationState();
}

class _DialogueNouveauTypeRelationState
    extends State<_DialogueNouveauTypeRelation> {
  final TextEditingController _libelle = TextEditingController();
  final TextEditingController _inverse = TextEditingController();

  @override
  void dispose() {
    _libelle.dispose();
    _inverse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.relationsNouveauType),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TextField(
            controller: _libelle,
            autofocus: true,
            decoration: InputDecoration(
              labelText: l10n.relationsNouveauLibelle,
            ),
          ),
          TextField(
            controller: _inverse,
            decoration: InputDecoration(
              labelText: l10n.relationsNouveauInverse,
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.ficheAnnuler),
        ),
        FilledButton(
          onPressed: () {
            if (_libelle.text.trim().isEmpty) return;
            Navigator.of(context).pop((_libelle.text, _inverse.text));
          },
          child: Text(l10n.actionCreer),
        ),
      ],
    );
  }
}

/// Fiches qui citent la fiche [id], et relations déclarées vers elle.
class PanneauRetroliens extends ConsumerWidget {
  const new({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final CatalogueRelations catalogue = ref.watch(catalogueRelationsProvider);
    final List<Retrolien> liens =
        ref.watch(retroliensProvider(id)).value ?? const <Retrolien>[];
    final List<RelationEntrante> relations =
        ref.watch(relationsEntrantesProvider(id)).value ??
        const <RelationEntrante>[];

    if (liens.isEmpty && relations.isEmpty) return Text(l10n.retroliensAucun);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final RelationEntrante r in relations)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.share_outlined),
            // Vue depuis CETTE fiche : on affiche l'inverse.
            title: Text(
              '${libelleRelation(l10n, catalogue, catalogue.inverseDe(r.type))}'
              ' ${r.titre}',
            ),
            subtitle: r.libelle == null ? null : Text(r.libelle!),
            onTap: () => ActionsFiches.ouvrir(context, r.chemin),
          ),
        for (final Retrolien l in liens)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.subdirectory_arrow_left),
            title: Text(l.titre),
            subtitle: Text(l10n.retroliensNombre(l.nombre)),
            onTap: () => ActionsFiches.ouvrir(context, l.chemin),
          ),
      ],
    );
  }
}
