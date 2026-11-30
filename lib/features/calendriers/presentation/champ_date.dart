import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/calendriers/application/calendriers_providers.dart';
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/calendriers/domain/date_univers.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesDate {
  static const Key choisir = Key('date.choisir');
  static const Key effacer = Key('date.effacer');
  static const Key calendrier = Key('date.calendrier');
  static const Key ere = Key('date.ere');
  static const Key annee = Key('date.annee');
  static const Key mois = Key('date.mois');
  static const Key jour = Key('date.jour');
  static const Key precision = Key('date.precision');
  static const Key apercu = Key('date.apercu');
  static const Key valider = Key('date.valider');
}

/// Champ « date » d'une fiche : la date lisible, un bouton pour la
/// choisir et un pour l'effacer.
class ChampDate extends ConsumerWidget {
  const new({
    required this.libelle,
    required this.valeur,
    required this.surChangement,
    super.key,
  });

  final String libelle;
  final Object? valeur;

  /// Reçoit la table YAML de la date, ou `null` (date effacée).
  final ValueChanged<Object?> surChangement;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final CatalogueCalendriers catalogue = ref.watch(
      catalogueCalendriersProvider,
    );
    final DateUnivers? date = DateUnivers.depuisYaml(valeur);
    final ThemeData theme = Theme.of(context);

    Future<void> choisir() async {
      final DateUnivers? d = await DialogueDate.afficher(
        context,
        initiale: date,
      );
      if (d != null) surChangement(d.versYaml());
    }

    return InkWell(
      key: ClesDate.choisir,
      borderRadius: BorderRadius.circular(Rayons.petit),
      onTap: () => unawaited(choisir()),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: libelle,
          prefixIcon: const Icon(Icons.event_outlined),
          suffixIcon: date == null
              ? null
              : IconButton(
                  key: ClesDate.effacer,
                  tooltip: l10n.dateEffacer,
                  icon: const Icon(Icons.close),
                  onPressed: () => surChangement(null),
                ),
          helperText: date != null && !catalogue.estValide(date)
              ? l10n.dateInvalide
              : null,
        ),
        child: Text(
          date == null ? l10n.dateAucune : catalogue.formater(date),
          style: date == null
              ? theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                )
              : theme.textTheme.bodyLarge,
        ),
      ),
    );
  }
}

/// Choix d'une date : calendrier, ère, précision, année, mois, jour.
class DialogueDate extends ConsumerStatefulWidget {
  const new({this.initiale, super.key});

  final DateUnivers? initiale;

  static Future<DateUnivers?> afficher(
    BuildContext context, {
    DateUnivers? initiale,
  }) => showDialog<DateUnivers>(
    context: context,
    builder: (BuildContext _) => DialogueDate(initiale: initiale),
  );

  @override
  ConsumerState<DialogueDate> createState() => _DialogueDateState();
}

class _DialogueDateState extends ConsumerState<DialogueDate> {
  late String _calendrier =
      widget.initiale?.calendrier ?? Calendrier.codeGregorien;
  late String? _ere = widget.initiale?.ere;
  late PrecisionDate _precision =
      widget.initiale?.precision ?? PrecisionDate.jour;
  late int _mois = widget.initiale?.mois ?? 1;
  late int _jour = widget.initiale?.jour ?? 1;
  late final TextEditingController _annee = TextEditingController(
    text: '${widget.initiale?.annee ?? 1}',
  );

  @override
  void dispose() {
    _annee.dispose();
    super.dispose();
  }

  bool get _avecMois =>
      _precision == PrecisionDate.jour || _precision == PrecisionDate.mois;

  DateUnivers? _date() {
    final int? annee = int.tryParse(_annee.text.trim());
    if (annee == null) return null;
    return DateUnivers(
      calendrier: _calendrier,
      ere: _ere,
      annee: annee,
      mois: _avecMois ? _mois : null,
      jour: _precision == PrecisionDate.jour ? _jour : null,
      precision: _precision,
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final CatalogueCalendriers catalogue = ref.watch(
      catalogueCalendriersProvider,
    );
    final Calendrier c =
        catalogue.calendrier(_calendrier) ?? catalogue.calendriers.first;
    final Ere? ere = c.ere(_ere);
    final int moisMax = c.mois.length;
    final int mois = _mois.clamp(1, moisMax);
    final int? annee = int.tryParse(_annee.text.trim());
    final int joursMax = annee == null
        ? c.mois[mois - 1].jours
        : c.joursDansMois(
            Calendrier.anneeAstro(ere ?? c.ereParDefaut, annee),
            mois,
          );
    final DateUnivers? date = _date()?.copier(
      calendrier: c.code,
      ere: () => ere?.code,
      mois: () => _avecMois ? mois : null,
      jour: () =>
          _precision == PrecisionDate.jour ? _jour.clamp(1, joursMax) : null,
    );
    final bool valide = date != null && catalogue.estValide(date);

    return AlertDialog(
      title: Text(l10n.dateChoisir),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              DropdownButtonFormField<String>(
                key: ClesDate.calendrier,
                initialValue: c.code,
                decoration: InputDecoration(labelText: l10n.dateCalendrier),
                items: <DropdownMenuItem<String>>[
                  for (final Calendrier x in catalogue.calendriers)
                    DropdownMenuItem<String>(value: x.code, child: Text(x.nom)),
                ],
                onChanged: (String? v) => setState(() {
                  _calendrier = v ?? _calendrier;
                  _ere = null;
                }),
              ),
              const SizedBox(height: Espacements.m),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      key: ClesDate.annee,
                      controller: _annee,
                      decoration: InputDecoration(labelText: l10n.dateAnnee),
                      keyboardType: const TextInputType.numberWithOptions(
                        signed: true,
                      ),
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.allow(RegExp(r'^-?\d*')),
                      ],
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: Espacements.m),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey<String>('ere-${c.code}'),
                      initialValue: (ere ?? c.ereParDefaut).code,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: l10n.dateEre),
                      items: <DropdownMenuItem<String>>[
                        for (final Ere e in c.eres)
                          DropdownMenuItem<String>(
                            value: e.code,
                            child: Text(e.nom, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (String? v) => setState(() => _ere = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Espacements.m),
              DropdownButtonFormField<PrecisionDate>(
                key: ClesDate.precision,
                initialValue: _precision,
                decoration: InputDecoration(labelText: l10n.datePrecision),
                items: <DropdownMenuItem<PrecisionDate>>[
                  for (final PrecisionDate p in PrecisionDate.values)
                    DropdownMenuItem<PrecisionDate>(
                      value: p,
                      child: Text(l10n.precisionDate(p.code)),
                    ),
                ],
                onChanged: (PrecisionDate? p) =>
                    setState(() => _precision = p ?? _precision),
              ),
              if (_avecMois) ...<Widget>[
                const SizedBox(height: Espacements.m),
                Row(
                  children: <Widget>[
                    if (_precision == PrecisionDate.jour) ...<Widget>[
                      SizedBox(
                        width: 96,
                        child: DropdownButtonFormField<int>(
                          key: ValueKey<String>('jour-${c.code}-$mois'),
                          initialValue: _jour.clamp(1, joursMax),
                          decoration: InputDecoration(labelText: l10n.dateJour),
                          items: <DropdownMenuItem<int>>[
                            for (int j = 1; j <= joursMax; j++)
                              DropdownMenuItem<int>(
                                value: j,
                                child: Text('$j'),
                              ),
                          ],
                          onChanged: (int? v) =>
                              setState(() => _jour = v ?? _jour),
                        ),
                      ),
                      const SizedBox(width: Espacements.m),
                    ],
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        key: ValueKey<String>('mois-${c.code}'),
                        initialValue: mois,
                        isExpanded: true,
                        decoration: InputDecoration(labelText: l10n.dateMois),
                        items: <DropdownMenuItem<int>>[
                          for (int m = 1; m <= moisMax; m++)
                            DropdownMenuItem<int>(
                              value: m,
                              child: Text(c.mois[m - 1].nom),
                            ),
                        ],
                        onChanged: (int? v) =>
                            setState(() => _mois = v ?? _mois),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: Espacements.l),
              Text(
                valide ? catalogue.formater(date) : l10n.dateInvalide,
                key: ClesDate.apercu,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: valide
                      ? theme.colorScheme.primary
                      : theme.colorScheme.error,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: ClesDate.valider,
          onPressed: valide ? () => Navigator.of(context).pop(date) : null,
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    );
  }
}
