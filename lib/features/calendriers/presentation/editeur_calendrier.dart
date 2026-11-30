import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/calendriers/domain/calendrier.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/calendriers/domain/date_univers.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesEditeurCalendrier {
  static const Key nom = Key('calendrier.nom');
  static const Key code = Key('calendrier.code');
  static const Key semaine = Key('calendrier.semaine');
  static const Key ajouterMois = Key('calendrier.ajouterMois');
  static const Key ajouterEre = Key('calendrier.ajouterEre');
  static const Key bissextile = Key('calendrier.bissextile');
  static const Key apercu = Key('calendrier.apercu');
  static const Key enregistrer = Key('calendrier.enregistrer');
  static Key moisNom(int i) => Key('calendrier.mois.$i.nom');
  static Key moisJours(int i) => Key('calendrier.mois.$i.jours');
  static Key ereNom(int i) => Key('calendrier.ere.$i.nom');
  static Key ereAbreviation(int i) => Key('calendrier.ere.$i.abr');
  static Key ereDecalage(int i) => Key('calendrier.ere.$i.decalage');
}

class _LigneMois {
  new(String nom, int jours)
    : nom = TextEditingController(text: nom),
      jours = TextEditingController(text: '$jours');

  final TextEditingController nom;
  final TextEditingController jours;

  void dispose() {
    nom.dispose();
    jours.dispose();
  }
}

class _LigneEre {
  new(Ere e, {bool neuve = false})
    : code = neuve ? null : e.code,
      nom = TextEditingController(text: e.nom),
      abreviation = TextEditingController(text: e.abreviation),
      decalage = TextEditingController(text: '${e.decalageJours}'),
      decroissante = e.decroissante;

  /// `null` : nouvelle ère, code dérivé de son nom à l'enregistrement.
  final String? code;
  final TextEditingController nom;
  final TextEditingController abreviation;
  final TextEditingController decalage;
  bool decroissante;

  void dispose() {
    nom.dispose();
    abreviation.dispose();
    decalage.dispose();
  }
}

/// Création ou modification d'un calendrier inventé (plein écran).
/// Renvoie le calendrier, ou `null` si l'auteur abandonne.
class EditeurCalendrier extends StatefulWidget {
  const new({required this.codesPris, this.initial, super.key});

  /// Calendrier modifié ; `null` pour en créer un.
  final Calendrier? initial;

  /// Codes des autres calendriers du coffre (un code est unique).
  final Set<String> codesPris;

  static Future<Calendrier?> afficher(
    BuildContext context, {
    required Set<String> codesPris,
    Calendrier? initial,
  }) => Navigator.of(context).push(
    MaterialPageRoute<Calendrier>(
      fullscreenDialog: true,
      builder: (BuildContext _) =>
          EditeurCalendrier(initial: initial, codesPris: codesPris),
    ),
  );

  /// Aujourd'hui dans le calendrier [c] (montre l'alignement des ères).
  static String aujourdhuiDans(Calendrier c) {
    final DateTime t = DateTime.now();
    final int abs = DateTime.utc(
      t.year,
      t.month,
      t.day,
    ).difference(DateTime.utc(1)).inDays;
    final JourCalendrier j = c.depuisJours(abs);
    return CatalogueCalendriers(<Calendrier>[c]).formater(
      DateUnivers(
        calendrier: c.code,
        ere: j.ere.code,
        annee: j.annee,
        mois: j.mois,
        jour: j.jour,
      ),
    );
  }

  @override
  State<EditeurCalendrier> createState() => _EditeurCalendrierState();
}

class _EditeurCalendrierState extends State<EditeurCalendrier> {
  late final Calendrier _depart =
      widget.initial ??
      const Calendrier(
        code: '',
        nom: '',
        mois: <MoisCalendrier>[
          MoisCalendrier('Premier mois', 30),
          MoisCalendrier('Deuxième mois', 30),
          MoisCalendrier('Troisième mois', 30),
        ],
        eres: <Ere>[Ere(code: 'ere', nom: 'Première ère', abreviation: 'PE')],
      );
  late final TextEditingController _nom = TextEditingController(
    text: _depart.nom,
  );
  late final TextEditingController _code = TextEditingController(
    text: _depart.code,
  );
  late final TextEditingController _semaine = TextEditingController(
    text: '${_depart.joursParSemaine}',
  );
  late final List<_LigneMois> _mois = <_LigneMois>[
    for (final MoisCalendrier m in _depart.mois) _LigneMois(m.nom, m.jours),
  ];
  late final List<_LigneEre> _eres = <_LigneEre>[
    // Calendrier neuf : les codes d'ère viennent des abréviations saisies.
    for (final Ere e in _depart.eres) _LigneEre(e, neuve: _nouveau),
  ];
  late bool _bissextile = _depart.bissextile != null;
  late final TextEditingController _bMois = TextEditingController(
    text: '${_depart.bissextile?.mois ?? 1}',
  );
  late final TextEditingController _bTous = TextEditingController(
    text: '${_depart.bissextile?.tousLes ?? 4}',
  );
  late final TextEditingController _bSauf = TextEditingController(
    text: '${_depart.bissextile?.saufTousLes ?? 0}',
  );
  late final TextEditingController _bMais = TextEditingController(
    text: '${_depart.bissextile?.maisTousLes ?? 0}',
  );
  bool _codeModifie = false;

  bool get _nouveau => widget.initial == null;

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _nom,
      _code,
      _semaine,
      _bMois,
      _bTous,
      _bSauf,
      _bMais,
    ]) {
      c.dispose();
    }
    for (final _LigneMois m in _mois) {
      m.dispose();
    }
    for (final _LigneEre e in _eres) {
      e.dispose();
    }
    super.dispose();
  }

  /// Calendrier saisi, ou `null` s'il est invalide.
  Calendrier? _calendrier() {
    final String nom = _nom.text.trim();
    final String code = _code.text.trim();
    if (nom.isEmpty || !DefinitionChamp.formeCle.hasMatch(code)) return null;
    if (code == Calendrier.codeGregorien || widget.codesPris.contains(code)) {
      return null;
    }
    final int? semaine = int.tryParse(_semaine.text.trim());
    if (semaine == null || semaine < 1) return null;
    final List<MoisCalendrier> mois = <MoisCalendrier>[];
    for (final _LigneMois m in _mois) {
      final int? j = int.tryParse(m.jours.text.trim());
      if (m.nom.text.trim().isEmpty || j == null || j < 1) return null;
      mois.add(MoisCalendrier(m.nom.text.trim(), j));
    }
    if (mois.isEmpty || _eres.isEmpty) return null;
    final List<Ere> eres = <Ere>[];
    for (final _LigneEre e in _eres) {
      final int? decalage = int.tryParse(e.decalage.text.trim());
      final String n = e.nom.text.trim();
      if (n.isEmpty || decalage == null) return null;
      String c =
          e.code ??
          DefinitionChamp.cleDepuisLibelle(
            e.abreviation.text.trim().isEmpty ? n : e.abreviation.text.trim(),
          );
      if (c.isEmpty) c = 'ere';
      final String base = c;
      for (int i = 2; eres.any((Ere x) => x.code == c); i++) {
        c = '${base}_$i';
      }
      eres.add(
        Ere(
          code: c,
          nom: n,
          abreviation: e.abreviation.text.trim(),
          decalageJours: decalage,
          decroissante: e.decroissante,
        ),
      );
    }
    RegleBissextile? regle;
    if (_bissextile) {
      regle = RegleBissextile(
        mois: int.tryParse(_bMois.text.trim()) ?? 0,
        tousLes: int.tryParse(_bTous.text.trim()) ?? 0,
        saufTousLes: int.tryParse(_bSauf.text.trim()) ?? 0,
        maisTousLes: int.tryParse(_bMais.text.trim()) ?? 0,
      );
      if (!regle.estValide(mois.length)) return null;
    }
    return Calendrier(
      code: code,
      nom: nom,
      mois: mois,
      eres: eres,
      joursParSemaine: semaine,
      bissextile: regle,
    );
  }

  /// Aujourd'hui dans le calendrier [c] (aperçu de l'alignement).
  Widget _nombre(
    TextEditingController c,
    String libelle, {
    Key? key,
    bool signe = false,
  }) => TextField(
    key: key,
    controller: c,
    decoration: InputDecoration(labelText: libelle, isDense: true),
    keyboardType: TextInputType.numberWithOptions(signed: signe),
    inputFormatters: <TextInputFormatter>[
      FilteringTextInputFormatter.allow(RegExp(signe ? r'^-?\d*' : r'^\d*')),
    ],
    onChanged: (_) => setState(() {}),
  );

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final Calendrier? c = _calendrier();

    Widget titre(String t) => Padding(
      padding: const EdgeInsets.only(top: Espacements.l, bottom: Espacements.s),
      child: Text(t, style: theme.textTheme.titleMedium),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.calendrierEditeurTitre),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: Espacements.s),
            child: FilledButton(
              key: ClesEditeurCalendrier.enregistrer,
              onPressed: c == null ? null : () => Navigator.of(context).pop(c),
              child: Text(l10n.ficheEnregistrer),
            ),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Largeurs.contenuMax),
          child: ListView(
            padding: const EdgeInsets.all(Espacements.m),
            children: <Widget>[
              TextField(
                key: ClesEditeurCalendrier.nom,
                controller: _nom,
                decoration: InputDecoration(labelText: l10n.calendrierNom),
                onChanged: (String v) => setState(() {
                  if (_nouveau && !_codeModifie) {
                    _code.text = DefinitionChamp.cleDepuisLibelle(v);
                  }
                }),
              ),
              const SizedBox(height: Espacements.m),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      key: ClesEditeurCalendrier.code,
                      controller: _code,
                      // Les fiches écrivent ce code : figé une fois créé.
                      enabled: _nouveau,
                      decoration: InputDecoration(
                        labelText: l10n.calendrierCode,
                      ),
                      onChanged: (_) => setState(() => _codeModifie = true),
                    ),
                  ),
                  const SizedBox(width: Espacements.m),
                  SizedBox(
                    width: 160,
                    child: _nombre(
                      _semaine,
                      l10n.calendrierJoursSemaine,
                      key: ClesEditeurCalendrier.semaine,
                    ),
                  ),
                ],
              ),
              titre(l10n.calendrierMois),
              for (final (int i, _LigneMois m) in _mois.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: Espacements.s),
                  child: Row(
                    children: <Widget>[
                      SizedBox(
                        width: 28,
                        child: Text(
                          '${i + 1}',
                          style: theme.textTheme.labelMedium,
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          key: ClesEditeurCalendrier.moisNom(i),
                          controller: m.nom,
                          decoration: InputDecoration(
                            labelText: l10n.calendrierMoisNom,
                            isDense: true,
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: Espacements.s),
                      SizedBox(
                        width: 88,
                        child: _nombre(
                          m.jours,
                          l10n.calendrierMoisJours,
                          key: ClesEditeurCalendrier.moisJours(i),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.calendrierRetirer,
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: _mois.length == 1
                            ? null
                            : () => setState(() => _mois.removeAt(i).dispose()),
                      ),
                    ],
                  ),
                ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: ClesEditeurCalendrier.ajouterMois,
                  onPressed: () => setState(
                    () => _mois.add(_LigneMois('Mois ${_mois.length + 1}', 30)),
                  ),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.calendrierAjouterMois),
                ),
              ),
              titre(l10n.calendrierEres),
              Text(
                l10n.calendriersAide,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: Espacements.s),
              for (final (int i, _LigneEre e) in _eres.indexed)
                Card(
                  margin: const EdgeInsets.only(bottom: Espacements.s),
                  child: Padding(
                    padding: const EdgeInsets.all(Espacements.s),
                    child: Column(
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              flex: 3,
                              child: TextField(
                                key: ClesEditeurCalendrier.ereNom(i),
                                controller: e.nom,
                                decoration: InputDecoration(
                                  labelText: l10n.calendrierEreNom,
                                  isDense: true,
                                ),
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                            const SizedBox(width: Espacements.s),
                            Expanded(
                              flex: 2,
                              child: TextField(
                                key: ClesEditeurCalendrier.ereAbreviation(i),
                                controller: e.abreviation,
                                decoration: InputDecoration(
                                  labelText: l10n.calendrierEreAbreviation,
                                  isDense: true,
                                ),
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                            IconButton(
                              tooltip: l10n.calendrierRetirer,
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: _eres.length == 1
                                  ? null
                                  : () => setState(
                                      () => _eres.removeAt(i).dispose(),
                                    ),
                            ),
                          ],
                        ),
                        const SizedBox(height: Espacements.s),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: _nombre(
                                e.decalage,
                                l10n.calendrierEreDecalage,
                                key: ClesEditeurCalendrier.ereDecalage(i),
                                signe: true,
                              ),
                            ),
                            const SizedBox(width: Espacements.s),
                            Expanded(
                              child: CheckboxListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                value: e.decroissante,
                                title: Text(l10n.calendrierEreDecroissante),
                                onChanged: (bool? v) =>
                                    setState(() => e.decroissante = v ?? false),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: ClesEditeurCalendrier.ajouterEre,
                  onPressed: () => setState(
                    () => _eres.add(
                      _LigneEre(
                        Ere(code: '', nom: 'Ère ${_eres.length + 1}'),
                        neuve: true,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.calendrierAjouterEre),
                ),
              ),
              titre(l10n.calendrierBissextile),
              SwitchListTile(
                key: ClesEditeurCalendrier.bissextile,
                contentPadding: EdgeInsets.zero,
                value: _bissextile,
                title: Text(l10n.calendrierBissextile),
                onChanged: (bool v) => setState(() => _bissextile = v),
              ),
              if (_bissextile)
                Wrap(
                  spacing: Espacements.s,
                  runSpacing: Espacements.s,
                  children: <Widget>[
                    for (final (TextEditingController t, String l)
                        in <(TextEditingController, String)>[
                          (_bMois, l10n.calendrierBissextileMois),
                          (_bTous, l10n.calendrierBissextileTous),
                          (_bSauf, l10n.calendrierBissextileSauf),
                          (_bMais, l10n.calendrierBissextileMais),
                        ])
                      SizedBox(width: 180, child: _nombre(t, l)),
                  ],
                ),
              const SizedBox(height: Espacements.l),
              Text(
                c == null
                    ? l10n.calendrierInvalide
                    : l10n.calendrierApercu(
                        EditeurCalendrier.aujourdhuiDans(c),
                      ),
                key: ClesEditeurCalendrier.apercu,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: c == null
                      ? theme.colorScheme.error
                      : theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: Espacements.xl),
            ],
          ),
        ),
      ),
    );
  }
}
