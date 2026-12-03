import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/application/manuscrit_service.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/resume_fiche.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';
import 'package:projet_univers/features/espace/application/onglets_controleur.dart';
import 'package:projet_univers/features/espace/domain/section_espace.dart';
import 'package:projet_univers/features/parametres/presentation/portee_mode_interface.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'coque_espace.g.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesCoque {
  static const Key recherche = Key('coque.recherche');
  static const Key nouvelleFiche = Key('coque.nouvelleFiche');
  static const Key coffre = Key('coque.coffre');
  static const Key reglages = Key('coque.reglages');
  static const Key manuscrit = Key('coque.manuscrit');
  static Key section(SectionEspace s) => Key('coque.section.${s.name}');
  static Key type(String code) => Key('coque.type.$code');
  static Key fiche(String chemin) => Key('coque.fiche.$chemin');
}

/// Mots et chapitres du manuscrit (relu quand l'index change).
@riverpod
Future<({int chapitres, int mots})?> statsManuscrit(Ref ref) async {
  ref.watch(fichesIndexeesProvider);
  final ManuscritService? s = ref.watch(manuscritServiceProvider);
  if (s == null) return null;
  return switch (await s.lister()) {
    Succes<List<Chapitre>>(:final List<Chapitre> valeur) => (
      chapitres: valeur.length,
      mots: valeur.fold(0, (int t, Chapitre c) => t + c.mots),
    ),
    Echec<List<Chapitre>>() => null,
  };
}

/// Icône et libellé d'une section.
abstract final class PresentationSection {
  static IconData icone(SectionEspace s) => switch (s) {
    SectionEspace.fiches => Icons.description_outlined,
    SectionEspace.recherche => Icons.search,
    SectionEspace.tags => Icons.sell_outlined,
    SectionEspace.graphe => Icons.hub_outlined,
    SectionEspace.toiles => Icons.gesture,
    SectionEspace.cartes => Icons.map_outlined,
    SectionEspace.chronologie => Icons.timeline,
    SectionEspace.manuscrit => Icons.menu_book_outlined,
  };

  static String libelle(AppLocalizations l10n, SectionEspace s) => switch (s) {
    SectionEspace.fiches => l10n.sectionFiches,
    SectionEspace.recherche => l10n.sectionRecherche,
    SectionEspace.tags => l10n.sectionTags,
    SectionEspace.graphe => l10n.sectionGraphe,
    SectionEspace.toiles => l10n.sectionToiles,
    SectionEspace.cartes => l10n.sectionCartes,
    SectionEspace.chronologie => l10n.sectionChronologie,
    SectionEspace.manuscrit => l10n.sectionManuscrit,
  };
}

/// Logo de l'appli : carré orange arrondi, une constellation stylisée.
class LogoUnivers extends StatelessWidget {
  const new({this.taille = 26, super.key});

  final double taille;

  @override
  Widget build(BuildContext context) {
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    return Container(
      width: taille,
      height: taille,
      decoration: BoxDecoration(
        color: p.or,
        borderRadius: BorderRadius.circular(taille * 0.3),
      ),
      child: Icon(Icons.blur_on, size: taille * 0.72, color: p.surOr),
    );
  }
}

/// Barre du haut (ordinateur) : logo, coffre, recherche (palette Ctrl+K),
/// « Nouvelle fiche », menu.
class BarreHaute extends StatelessWidget {
  const new({
    required this.nomCoffre,
    required this.surRecherche,
    required this.surNouvelleFiche,
    required this.menuCoffre,
    required this.menu,
    super.key,
  });

  final String nomCoffre;
  final VoidCallback surRecherche;
  final VoidCallback surNouvelleFiche;

  /// Entrées du menu du coffre (sous son nom).
  final List<PopupMenuEntry<VoidCallback>> menuCoffre;

  /// Actions du menu « ⋮ ».
  final List<PopupMenuEntry<VoidCallback>> menu;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    final bool large = MediaQuery.sizeOf(context).width >= 1100;
    return Material(
      color: p.surfacePlusBasse,
      shape: Border(bottom: BorderSide(color: p.traitDiscret)),
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Espacements.m),
          child: Row(
            children: <Widget>[
              const LogoUnivers(),
              const SizedBox(width: Espacements.s + 2),
              if (large) ...<Widget>[
                Text(l10n.appTitre, style: theme.textTheme.titleSmall),
                const SizedBox(width: Espacements.l),
              ],
              PopupMenuButton<VoidCallback>(
                key: ClesCoque.coffre,
                tooltip: l10n.coffreChanger(PorteeModeInterface.code(context)),
                onSelected: (VoidCallback a) => a(),
                itemBuilder: (BuildContext _) => menuCoffre,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Espacements.s + 2,
                    vertical: Espacements.xs + 2,
                  ),
                  decoration: BoxDecoration(
                    color: p.surfaceMoyenne,
                    borderRadius: BorderRadius.circular(Rayons.petit),
                    border: Border.all(color: p.traitDiscret),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: p.or,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: Espacements.s),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: Text(
                          nomCoffre,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium,
                        ),
                      ),
                      const SizedBox(width: Espacements.xs),
                      Icon(Icons.unfold_more, size: 16, color: p.texteDiscret),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: Espacements.m),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: _ChampRecherche(surTap: surRecherche),
                  ),
                ),
              ),
              const SizedBox(width: Espacements.m),
              FilledButton.icon(
                key: ClesCoque.nouvelleFiche,
                onPressed: surNouvelleFiche,
                icon: const Icon(Icons.add, size: 18),
                label: Text(l10n.ficheNouvelle),
              ),
              const SizedBox(width: Espacements.xs),
              PopupMenuButton<VoidCallback>(
                tooltip: l10n.espaceMenu,
                icon: const Icon(Icons.more_vert),
                onSelected: (VoidCallback a) => a(),
                itemBuilder: (BuildContext _) => menu,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Faux champ de recherche : ouvre la palette (Ctrl+K).
class _ChampRecherche extends StatelessWidget {
  const new({required this.surTap});

  final VoidCallback surTap;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    return Semantics(
      button: true,
      label: l10n.rechercheIndice,
      child: InkWell(
        key: ClesCoque.recherche,
        onTap: surTap,
        borderRadius: BorderRadius.circular(Rayons.petit),
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: Espacements.s + 2),
          decoration: BoxDecoration(
            color: p.surfaceMoyenne,
            borderRadius: BorderRadius.circular(Rayons.petit),
            border: Border.all(color: p.traitDiscret),
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.search, size: 18, color: p.texteDiscret),
              const SizedBox(width: Espacements.s),
              Expanded(
                child: Text(
                  l10n.rechercheIndice,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: p.texteDiscret,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: p.trait),
                ),
                child: Text(
                  l10n.raccourciPalette,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: p.texteDiscret,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rail des sections (ordinateur) : icône et libellé, pastille orange
/// pour la section active ; « Réglages » en bas.
class RailEspace extends StatelessWidget {
  const new({
    required this.section,
    required this.surSection,
    required this.surReglages,
    super.key,
  });

  /// `null` : aucune section du rail (recherche, tags).
  final SectionEspace? section;
  final ValueChanged<SectionEspace> surSection;
  final VoidCallback surReglages;

  /// Sections du rail, dans l'ordre.
  static const List<SectionEspace> principales = <SectionEspace>[
    SectionEspace.fiches,
    SectionEspace.graphe,
    SectionEspace.toiles,
    SectionEspace.cartes,
    SectionEspace.chronologie,
    SectionEspace.manuscrit,
  ];

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    return Material(
      color: p.surfacePlusBasse,
      shape: Border(right: BorderSide(color: p.traitDiscret)),
      child: SizedBox(
        width: 84,
        child: Column(
          children: <Widget>[
            const SizedBox(height: Espacements.s),
            for (final SectionEspace s in principales)
              _BoutonRail(
                key: ClesCoque.section(s),
                icone: PresentationSection.icone(s),
                libelle: PresentationSection.libelle(l10n, s),
                actif: section == s,
                surTap: () => surSection(s),
              ),
            const Spacer(),
            _BoutonRail(
              key: ClesCoque.reglages,
              icone: Icons.settings_outlined,
              libelle: l10n.sectionReglages,
              actif: false,
              surTap: surReglages,
            ),
            const SizedBox(height: Espacements.s),
          ],
        ),
      ),
    );
  }
}

class _BoutonRail extends StatelessWidget {
  const new({
    required this.icone,
    required this.libelle,
    required this.actif,
    required this.surTap,
    super.key,
  });

  final IconData icone;
  final String libelle;
  final bool actif;
  final VoidCallback surTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: Semantics(
        selected: actif,
        button: true,
        child: InkWell(
          onTap: surTap,
          borderRadius: BorderRadius.circular(Rayons.petit + 2),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Espacements.xs + 2),
            child: Column(
              children: <Widget>[
                AnimatedContainer(
                  duration: Durees.courte,
                  width: 40,
                  height: 30,
                  decoration: BoxDecoration(
                    color: actif ? p.conteneurOr : Colors.transparent,
                    borderRadius: BorderRadius.circular(Rayons.petit + 2),
                    border: actif
                        ? Border.all(color: p.or.withValues(alpha: 0.35))
                        : null,
                  ),
                  child: Icon(
                    icone,
                    size: 19,
                    color: actif ? p.or : p.texteDiscret,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  libelle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10.5,
                    color: actif ? p.texte : p.texteDiscret,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Panneau « Explorateur » : les fiches par type (pastille de couleur,
/// nombre), dépliables ; la fiche ouverte est soulignée. En bas, le
/// manuscrit.
class PanneauExplorateur extends ConsumerStatefulWidget {
  const new({required this.surManuscrit, super.key});

  final VoidCallback surManuscrit;

  @override
  ConsumerState<PanneauExplorateur> createState() => _PanneauExplorateurState();
}

class _PanneauExplorateurState extends ConsumerState<PanneauExplorateur> {
  /// Types dépliés (le premier l'est au départ).
  Set<String>? _ouverts;

  /// Dernière fiche ouverte vue : son type n'est déplié qu'une fois.
  String? _dernierActif;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final StyleUnivers style = StyleUnivers.de(context);
    final PaletteUnivers p = style.palette;
    final RegistreTypes registre = ref.watch(registreTypesProvider);
    final List<ResumeFiche> fiches =
        ref.watch(fichesIndexeesProvider).value ?? const <ResumeFiche>[];
    final String? actif = ref.watch(ongletsProvider.select((e) => e.actif));

    final Map<String, (TypeFiche, List<ResumeFiche>)> parType =
        <String, (TypeFiche, List<ResumeFiche>)>{};
    for (final ResumeFiche f in fiches) {
      final TypeFiche t = registre.typePourFiche(
        code: f.type,
        cheminRelatif: f.chemin,
      );
      (parType[t.code] ??= (t, <ResumeFiche>[])).$2.add(f);
    }
    final List<TypeFiche> types = <TypeFiche>[
      for (final TypeFiche t in registre.types)
        if (parType.containsKey(t.code)) t,
      for (final (TypeFiche t, _) in parType.values)
        if (!registre.types.any((TypeFiche x) => x.code == t.code)) t,
    ];
    // Premier type déplié dès que les fiches sont là.
    if (_ouverts == null && types.isNotEmpty) {
      _ouverts = <String>{types.first.code};
    }
    final Set<String> ouverts = _ouverts ?? <String>{};
    // Le type de la fiche ouverte se déplie pour la montrer.
    for (final (TypeFiche t, List<ResumeFiche> l) in parType.values) {
      if (actif != null && l.any((ResumeFiche f) => f.chemin == actif)) {
        if (_dernierActif != actif) ouverts.add(t.code);
      }
    }
    _dernierActif = actif;

    return Material(
      color: p.surface,
      shape: Border(right: BorderSide(color: p.traitDiscret)),
      child: SizedBox(
        width: 264,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Espacements.m,
                Espacements.m,
                Espacements.m,
                Espacements.s,
              ),
              child: Text(
                l10n.explorateurTitre.toUpperCase(),
                style: style.titreSection,
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: Espacements.s),
                children: <Widget>[
                  for (final TypeFiche t in types) ...<Widget>[
                    _LigneType(
                      key: ClesCoque.type(t.code),
                      libelle: ApparenceFiche.libelleTypePluriel(l10n, t),
                      couleur: ApparenceFiche.couleur(context, t),
                      nombre: parType[t.code]!.$2.length,
                      ouvert: ouverts.contains(t.code),
                      surTap: () => setState(
                        () => ouverts.contains(t.code)
                            ? ouverts.remove(t.code)
                            : ouverts.add(t.code),
                      ),
                    ),
                    if (ouverts.contains(t.code))
                      for (final ResumeFiche f
                          in parType[t.code]!.$2..sort(
                            (ResumeFiche a, ResumeFiche b) => a.titre
                                .toLowerCase()
                                .compareTo(b.titre.toLowerCase()),
                          ))
                        _LigneFiche(
                          key: ClesCoque.fiche(f.chemin),
                          titre: f.titre,
                          actif: f.chemin == actif,
                          surTap: () => unawaited(
                            ActionsFiches.ouvrir(context, f.chemin),
                          ),
                        ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(Espacements.s + 2),
              child: _CarteManuscrit(surTap: widget.surManuscrit),
            ),
          ],
        ),
      ),
    );
  }
}

class _LigneType extends StatelessWidget {
  const new({
    required this.libelle,
    required this.couleur,
    required this.nombre,
    required this.ouvert,
    required this.surTap,
    super.key,
  });

  final String libelle;
  final Color couleur;
  final int nombre;
  final bool ouvert;
  final VoidCallback surTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    return InkWell(
      onTap: surTap,
      borderRadius: BorderRadius.circular(Rayons.petit),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Espacements.s,
          vertical: Espacements.s - 1,
        ),
        child: Row(
          children: <Widget>[
            Icon(
              ouvert ? Icons.expand_more : Icons.chevron_right,
              size: 16,
              color: p.texteDiscret,
            ),
            const SizedBox(width: Espacements.xs),
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: couleur, shape: BoxShape.circle),
            ),
            const SizedBox(width: Espacements.s),
            Expanded(
              child: Text(
                libelle,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '$nombre',
              style: theme.textTheme.labelSmall?.copyWith(
                color: p.texteDiscret,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LigneFiche extends StatelessWidget {
  const new({
    required this.titre,
    required this.actif,
    required this.surTap,
    super.key,
  });

  final String titre;
  final bool actif;
  final VoidCallback surTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    return Padding(
      padding: const EdgeInsets.only(left: Espacements.l, bottom: 1),
      child: Material(
        color: actif ? p.conteneurOr : Colors.transparent,
        borderRadius: BorderRadius.circular(Rayons.petit - 2),
        child: InkWell(
          onTap: surTap,
          borderRadius: BorderRadius.circular(Rayons.petit - 2),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Espacements.s + 2,
              vertical: Espacements.xs + 2,
            ),
            decoration: actif
                ? BoxDecoration(
                    border: Border(left: BorderSide(color: p.or, width: 2)),
                  )
                : null,
            child: Text(
              titre,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 13,
                color: actif ? p.texte : p.texteDiscret,
                fontWeight: actif ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Carte du manuscrit : nombre de mots et de chapitres.
class _CarteManuscrit extends ConsumerWidget {
  const new({required this.surTap});

  final VoidCallback surTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    final ({int chapitres, int mots})? stats = ref
        .watch(statsManuscritProvider)
        .value;
    final String mots = NumberFormat.decimalPattern('fr')
        .format(stats?.mots ?? 0);
    return Material(
      key: ClesCoque.manuscrit,
      color: p.surfaceBasse,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Rayons.moyen),
        side: BorderSide(color: p.traitDiscret),
      ),
      child: InkWell(
        onTap: surTap,
        borderRadius: BorderRadius.circular(Rayons.moyen),
        child: Padding(
          padding: const EdgeInsets.all(Espacements.m - 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.sectionManuscrit,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: p.texteDiscret,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                l10n.manuscritMots(mots),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: Espacements.xs),
              Text(
                l10n.manuscritChapitres(stats?.chapitres ?? 0),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: p.texteDiscret,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
