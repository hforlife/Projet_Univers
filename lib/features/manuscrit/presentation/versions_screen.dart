import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/compteur_mots.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/widgets/etat_vide.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/application/entite_service.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/entites/presentation/dialogues_fiche.dart';
import 'package:projet_univers/features/manuscrit/data/manuscrit_repository.dart';
import 'package:projet_univers/features/manuscrit/domain/comparaison_mots.dart';
import 'package:projet_univers/features/manuscrit/domain/version_chapitre.dart';

/// Clés des tests.
abstract final class ClesVersions {
  static const Key prendre = Key('versions.prendre');
  static const Key reference = Key('versions.reference');
  static const Key comparaison = Key('versions.comparaison');
  static const Key restaurer = Key('versions.restaurer');
  static const Key renommer = Key('versions.renommer');
  static const Key supprimer = Key('versions.supprimer');
  static Key version(String id) => Key('versions.version.$id');
  static Key menu(String id) => Key('versions.menu.$id');
}

enum _ActionVersion { restaurer, renommer, supprimer }

/// Versions d'un chapitre : instantanés automatiques et manuels,
/// comparaison mot à mot, restauration.
class VersionsScreen extends ConsumerStatefulWidget {
  const new({required this.chemin, this.surRestauration, super.key});

  /// Chemin relatif du chapitre.
  final String chemin;

  /// Appelé quand une version a remplacé le texte du chapitre.
  final VoidCallback? surRestauration;

  /// Ouvre l'écran ; vrai si une version a été restaurée (le texte du
  /// chapitre est à relire).
  static Future<bool> ouvrir(BuildContext context, String chemin) async {
    bool restauree = false;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext _) => VersionsScreen(
          chemin: chemin,
          surRestauration: () => restauree = true,
        ),
      ),
    );
    return restauree;
  }

  @override
  ConsumerState<VersionsScreen> createState() => _VersionsScreenState();
}

class _VersionsScreenState extends ConsumerState<VersionsScreen> {
  Entite? _fiche;
  List<VersionChapitre>? _versions;
  Failure? _erreur;

  /// Version montrée, et celle à laquelle on la compare (`null` : texte
  /// actuel).
  String? _selection;
  String? _reference;

  /// Textes des versions déjà lus.
  final Map<String, String> _textes = <String, String>{};

  EntiteService? get _service => ref.read(entiteServiceProvider);

  ManuscritRepository? get _depot => switch (_service) {
    final EntiteService s => ManuscritRepository(s.depot.racine),
    null => null,
  };

  String get _cle => ManuscritRepository.cleChapitre(_fiche!);

  @override
  void initState() {
    super.initState();
    unawaited(_charger());
  }

  Future<void> _charger() async {
    final EntiteService? service = _service;
    final ManuscritRepository? depot = _depot;
    if (service == null || depot == null) return;
    final Result<Entite> f = await service.lire(widget.chemin);
    if (f case Echec<Entite>(:final Failure failure)) {
      if (mounted) setState(() => _erreur = failure);
      return;
    }
    final Entite fiche = f.valeurOuNull!;
    final Result<List<VersionChapitre>> v = await depot.versions(
      ManuscritRepository.cleChapitre(fiche),
    );
    if (!mounted) return;
    setState(() {
      _fiche = fiche;
      _versions = v.valeurOuNull;
      _erreur = v.failureOuNull;
      final List<String> ids = <String>[
        for (final VersionChapitre x in _versions ?? const <VersionChapitre>[])
          x.id,
      ];
      if (!ids.contains(_selection)) _selection = null;
      if (!ids.contains(_reference)) _reference = null;
    });
    if (_selection != null) await _lireTextes();
  }

  Future<String?> _texte(String? id) async {
    if (id == null) return _fiche?.corps;
    if (_textes[id] case final String t) return t;
    final ManuscritRepository? depot = _depot;
    if (depot == null) return null;
    final Result<String> r = await depot.lireVersion(_cle, id);
    switch (r) {
      case Succes<String>(:final String valeur):
        return _textes[id] = valeur;
      case Echec<String>(:final Failure failure):
        if (mounted) afficherEchec(context, failure);
        return null;
    }
  }

  Future<void> _lireTextes() async {
    await _texte(_selection);
    await _texte(_reference);
    if (mounted) setState(() {});
  }

  Future<void> _choisir(String id) async {
    setState(() {
      _selection = id;
      if (_reference == id) _reference = null;
    });
    await _lireTextes();
  }

  Future<void> _prendre() async {
    final ManuscritRepository? depot = _depot;
    final Entite? fiche = _fiche;
    if (depot == null || fiche == null) return;
    // Sans nom : « Nommer » dans le menu de la version.
    final Result<VersionChapitre> r = await depot.creerVersion(
      _cle,
      fiche.corps,
    );
    if (!mounted) return;
    switch (r) {
      case Succes<VersionChapitre>(:final VersionChapitre valeur):
        _selection = valeur.id;
      case Echec<VersionChapitre>(:final Failure failure):
        afficherEchec(context, failure);
    }
    await _charger();
  }

  Future<void> _agir(VersionChapitre v, _ActionVersion a) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ManuscritRepository? depot = _depot;
    if (depot == null) return;
    switch (a) {
      case _ActionVersion.restaurer:
        await _restaurer(v);
        return;
      case _ActionVersion.renommer:
        final String? nom = await DialoguesFiche.demanderTexte(
          context,
          titre: l10n.versionsRenommer,
          libelle: l10n.versionsNom,
          messageVide: l10n.ficheTitreVide,
          valeurInitiale: v.libelle ?? '',
        );
        if (nom == null || !mounted) return;
        final Result<void> r = await depot.renommerVersion(_cle, v.id, nom);
        if (r case Echec<void>(:final Failure failure) when mounted) {
          afficherEchec(context, failure);
        }
      case _ActionVersion.supprimer:
        final Result<void> r = await depot.supprimerVersion(_cle, v.id);
        if (r case Echec<void>(:final Failure failure) when mounted) {
          afficherEchec(context, failure);
        }
        _textes.remove(v.id);
    }
    await _charger();
  }

  Future<void> _restaurer(VersionChapitre v) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ScaffoldMessengerState messager = ScaffoldMessenger.of(context);
    final EntiteService? service = _service;
    final ManuscritRepository? depot = _depot;
    final Entite? fiche = _fiche;
    if (service == null || depot == null || fiche == null) return;
    final bool ok = await DialoguesFiche.confirmer(
      context,
      titre: l10n.versionsRestaurerTitre,
      message: l10n.versionsRestaurerDetail,
      action: l10n.versionsRestaurer,
    );
    if (!ok || !mounted) return;
    final String? texte = await _texte(v.id);
    if (texte == null || !mounted) return;
    // Filet : le texte actuel est gardé avant d'être remplacé.
    final Result<VersionChapitre> avant = await depot.creerVersion(
      _cle,
      fiche.corps,
      libelle: l10n.versionsAvantRestauration,
    );
    final Result<Entite> r = switch (avant) {
      Succes<VersionChapitre>() => await service.enregistrer(
        fiche.avecCorps(texte),
      ),
      Echec<VersionChapitre>(:final Failure failure) => Echec<Entite>(failure),
    };
    if (!mounted) return;
    switch (r) {
      case Succes<Entite>():
        widget.surRestauration?.call();
        messager.showSnackBar(SnackBar(content: Text(l10n.versionsRestauree)));
      case Echec<Entite>(:final Failure failure):
        afficherEchec(context, failure);
    }
    await _charger();
  }

  String _nomVersion(AppLocalizations l10n, VersionChapitre v) {
    final String locale = Localizations.localeOf(context).toLanguageTag();
    final String date = DateFormat.yMMMd(locale).add_Hm().format(v.date);
    return v.libelle ?? date;
  }

  Widget _liste(AppLocalizations l10n, List<VersionChapitre> versions) {
    final ThemeData theme = Theme.of(context);
    final String locale = Localizations.localeOf(context).toLanguageTag();
    return ListView(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(Espacements.m),
          child: FilledButton.tonalIcon(
            key: ClesVersions.prendre,
            onPressed: _prendre,
            icon: const Icon(Icons.add_a_photo_outlined),
            label: Text(l10n.versionsPrendre),
          ),
        ),
        if (versions.isEmpty)
          Padding(
            padding: const EdgeInsets.all(Espacements.m),
            child: Text(l10n.versionsAucune, style: theme.textTheme.bodySmall),
          ),
        for (final VersionChapitre v in versions)
          ListTile(
            key: ClesVersions.version(v.id),
            selected: v.id == _selection,
            leading: Icon(
              v.auto ? Icons.history : Icons.bookmark_outline,
              size: 20,
            ),
            title: Text(_nomVersion(l10n, v)),
            subtitle: Text(
              <String>[
                if (v.libelle != null)
                  DateFormat.yMMMd(locale).add_Hm().format(v.date),
                if (v.auto) l10n.versionsAuto,
                l10n.compteurMots(v.mots),
              ].join(' · '),
            ),
            onTap: () => unawaited(_choisir(v.id)),
            trailing: PopupMenuButton<_ActionVersion>(
              key: ClesVersions.menu(v.id),
              onSelected: (_ActionVersion a) => unawaited(_agir(v, a)),
              itemBuilder: (BuildContext _) => <PopupMenuEntry<_ActionVersion>>[
                PopupMenuItem<_ActionVersion>(
                  key: ClesVersions.restaurer,
                  value: _ActionVersion.restaurer,
                  child: Text(l10n.versionsRestaurer),
                ),
                PopupMenuItem<_ActionVersion>(
                  key: ClesVersions.renommer,
                  value: _ActionVersion.renommer,
                  child: Text(l10n.versionsRenommer),
                ),
                PopupMenuItem<_ActionVersion>(
                  key: ClesVersions.supprimer,
                  value: _ActionVersion.supprimer,
                  child: Text(l10n.versionsSupprimer),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _comparaison(AppLocalizations l10n, List<VersionChapitre> versions) {
    final ThemeData theme = Theme.of(context);
    final String? selection = _selection;
    if (selection == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Espacements.l),
          child: Text(l10n.versionsChoisir, textAlign: TextAlign.center),
        ),
      );
    }
    final String? ancien = _textes[selection];
    final String? nouveau = _reference == null
        ? _fiche?.corps
        : _textes[_reference];
    final Widget choixReference = DropdownButton<String?>(
      key: ClesVersions.reference,
      value: _reference,
      isExpanded: true,
      onChanged: (String? id) {
        setState(() => _reference = id);
        unawaited(_lireTextes());
      },
      items: <DropdownMenuItem<String?>>[
        DropdownMenuItem<String?>(child: Text(l10n.versionsTexteActuel)),
        for (final VersionChapitre v in versions)
          if (v.id != selection)
            DropdownMenuItem<String?>(
              value: v.id,
              child: Text(
                _nomVersion(l10n, v),
                overflow: TextOverflow.ellipsis,
              ),
            ),
      ],
    );
    final List<Widget> entete = <Widget>[
      Row(
        children: <Widget>[
          Text('${l10n.versionsComparerA} :  '),
          Expanded(child: choixReference),
        ],
      ),
    ];
    if (ancien == null || nouveau == null) {
      return Column(
        children: <Widget>[
          ...entete,
          const Expanded(child: Center(child: CircularProgressIndicator())),
        ],
      );
    }
    final List<Morceau> morceaux = ComparaisonMots.comparer(ancien, nouveau);
    final BilanComparaison bilan = ComparaisonMots.bilan(morceaux);
    final Color vert = Colors.green.shade700;
    final Color rouge = theme.colorScheme.error;
    final TextStyle base = theme.textTheme.bodyLarge!.copyWith(height: 1.6);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Espacements.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ...entete,
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Espacements.s),
            child: Text(
              bilan.ajoutes == 0 && bilan.retires == 0
                  ? l10n.versionsIdentiques
                  : l10n.versionsBilan(bilan.ajoutes, bilan.retires),
              style: theme.textTheme.labelLarge,
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: Espacements.xxl),
              child: SelectableText.rich(
                key: ClesVersions.comparaison,
                TextSpan(
                  style: base,
                  children: <TextSpan>[
                    for (final Morceau m in morceaux)
                      TextSpan(
                        text: m.texte,
                        style: switch (m.type) {
                          TypeMorceau.egal => null,
                          TypeMorceau.ajoute => TextStyle(
                            color: vert,
                            backgroundColor: vert.withValues(alpha: 0.12),
                            decoration: TextDecoration.underline,
                            decorationColor: vert,
                          ),
                          TypeMorceau.retire => TextStyle(
                            color: rouge,
                            backgroundColor: rouge.withValues(alpha: 0.1),
                            decoration: TextDecoration.lineThrough,
                            decorationColor: rouge,
                          ),
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Entite? fiche = _fiche;
    final List<VersionChapitre>? versions = _versions;
    final Failure? erreur = _erreur;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.versionsTitre(fiche?.titre ?? '')),
        bottom: fiche == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(20),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: Espacements.s),
                  child: Text(
                    '${l10n.versionsTexteActuel} · '
                    '${l10n.compteurMots(CompteurMots.compter(fiche.corps))}',
                  ),
                ),
              ),
      ),
      body: switch ((versions, erreur)) {
        (_, final Failure e) => EtatVide(
          icone: Icons.error_outline,
          titre: messageEchec(l10n, e),
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final List<VersionChapitre> v, _) => LayoutBuilder(
          builder: (BuildContext context, BoxConstraints c) {
            if (c.maxWidth >= 760) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SizedBox(width: 320, child: _liste(l10n, v)),
                  const VerticalDivider(width: 1),
                  Expanded(child: _comparaison(l10n, v)),
                ],
              );
            }
            return Column(
              children: <Widget>[
                Expanded(flex: 2, child: _liste(l10n, v)),
                const Divider(height: 1),
                Expanded(flex: 3, child: _comparaison(l10n, v)),
              ],
            );
          },
        ),
      },
    );
  }
}
