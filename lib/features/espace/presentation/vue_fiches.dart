import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show SliverConstraints;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/core/widgets/decor_univers.dart';
import 'package:projet_univers/features/calendriers/domain/catalogue_calendriers.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/actions_fiches.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';
import 'package:projet_univers/features/espace/domain/vue_ensemble.dart';
import 'package:projet_univers/features/export/application/preparation_pdf.dart';

/// Clés des widgets, pour les tests.
abstract final class ClesVueFiches {
  static Key segment(String type) => Key('fiches.segment.$type');
  static Key carte(String chemin) => Key('fiches.carte.$chemin');
  static const Key tableau = Key('fiches.tableau');
  static const Key grille = Key('fiches.grille');
  static const Key voirPlus = Key('fiches.voirPlus');
  static const Key sante = Key('fiches.sante');
  static Key santeLigne(String quoi) => Key('fiches.sante.$quoi');
}

/// Barre de répartition des fiches par type : un segment coloré par type
/// (largeur proportionnelle), puis la légende. Un clic filtre sur ce
/// type ; un second clic retire le filtre.
class BarreRepartition extends StatelessWidget {
  const new({
    required this.types,
    required this.selection,
    required this.surType,
    super.key,
  });

  /// Types présents, avec leur nombre de fiches, dans l'ordre.
  final List<(TypeFiche, int)> types;
  final Set<String> selection;
  final ValueChanged<String> surType;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    final int total = types.fold(0, (int s, (TypeFiche, int) t) => s + t.$2);
    if (total == 0) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 8,
            child: Row(
              children: <Widget>[
                for (final (TypeFiche t, int n) in types)
                  Expanded(
                    flex: n,
                    child: Tooltip(
                      message:
                          '${ApparenceFiche.libelleTypePluriel(l10n, t)}'
                          ' · $n',
                      child: InkWell(
                        onTap: () => surType(t.code),
                        child: Container(
                          margin: const EdgeInsets.only(right: 2),
                          color: ApparenceFiche.couleur(context, t).withValues(
                            alpha:
                                selection.isEmpty || selection.contains(t.code)
                                ? 1
                                : 0.25,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Espacements.s),
        Wrap(
          spacing: Espacements.xs + 2,
          runSpacing: Espacements.xs + 2,
          children: <Widget>[
            for (final (TypeFiche t, int n) in types)
              _PastilleType(
                key: ClesVueFiches.segment(t.code),
                libelle: ApparenceFiche.libelleTypePluriel(l10n, t),
                nombre: n,
                couleur: ApparenceFiche.couleur(context, t),
                active: selection.contains(t.code),
                attenuee: selection.isNotEmpty && !selection.contains(t.code),
                surTap: () => surType(t.code),
                theme: theme,
                palette: p,
              ),
          ],
        ),
      ],
    );
  }
}

class _PastilleType extends StatelessWidget {
  const new({
    required this.libelle,
    required this.nombre,
    required this.couleur,
    required this.active,
    required this.attenuee,
    required this.surTap,
    required this.theme,
    required this.palette,
    super.key,
  });

  final String libelle;
  final int nombre;
  final Color couleur;
  final bool active;
  final bool attenuee;
  final VoidCallback surTap;
  final ThemeData theme;
  final PaletteUnivers palette;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: active,
    child: InkWell(
      onTap: surTap,
      borderRadius: BorderRadius.circular(Rayons.petit),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: active ? couleur.withValues(alpha: 0.16) : null,
          borderRadius: BorderRadius.circular(Rayons.petit),
          border: Border.all(
            color: active
                ? couleur.withValues(alpha: 0.6)
                : palette.traitDiscret,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: couleur.withValues(alpha: attenuee ? 0.4 : 1),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              libelle,
              style: theme.textTheme.labelSmall?.copyWith(
                color: attenuee ? palette.texteDiscret : palette.texte,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              '$nombre',
              style: theme.textTheme.labelSmall?.copyWith(
                color: palette.texteDiscret,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Texte d'une valeur de champ (choix traduits, dates lisibles).
String texteChamp(
  AppLocalizations l10n,
  CatalogueCalendriers calendriers,
  DefinitionChamp c,
  Object? v,
) => PreparationPdf.enTexte(
  v,
  option: c.type == TypeChamp.choix
      ? (String x) => ApparenceFiche.libelleOption(l10n, x)
      : null,
  ouiNon: (l10n.exportOui, l10n.exportNon),
  date: calendriers.formaterValeur,
);

/// Barre de complétude (0 à 1).
class BarreCompletude extends StatelessWidget {
  const new({required this.taux, this.largeur = 64, super.key});

  final double taux;
  final double largeur;

  @override
  Widget build(BuildContext context) {
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    final Color c = taux < VueEnsemble.seuilACompleter
        ? p.or
        : (taux < 0.6 ? p.pourpre : const Color(0xFF4CC38A));
    return Tooltip(
      message: '${(taux * 100).round()} %',
      child: Container(
        width: largeur,
        height: 5,
        decoration: BoxDecoration(
          color: p.traitDiscret,
          borderRadius: BorderRadius.circular(3),
        ),
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: taux.clamp(0.04, 1),
          child: Container(
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
      ),
    );
  }
}

/// Carte d'une fiche : initiales, titre, type et statut, deux champs
/// clés, nombre de liens et complétude. Une fiche presque vide est mise
/// en avant, avec une question guide pour commencer.
class CarteFicheResume extends StatelessWidget {
  const new({
    required this.fiche,
    required this.type,
    required this.calendriers,
    super.key,
  });

  final FicheDetaillee fiche;
  final TypeFiche type;
  final CatalogueCalendriers calendriers;

  static const String cleStatut = 'statut';

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    final Color couleur = ApparenceFiche.couleur(context, type);
    final double taux = VueEnsemble.completude(fiche, type);
    final bool aCompleter = taux < VueEnsemble.seuilACompleter;
    final Object? statut = fiche.champs[cleStatut];
    final List<DefinitionChamp> champs = VueEnsemble.champsAffiches(
      fiche,
      type,
      exclus: const <String>{cleStatut},
    );
    final List<String> questions = type.clesQuestions;
    return Material(
      key: ClesVueFiches.carte(fiche.chemin),
      color: aCompleter
          ? Color.alphaBlend(p.or.withValues(alpha: 0.05), p.surfaceBasse)
          : p.surfaceBasse,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Rayons.moyen),
        side: BorderSide(
          color: aCompleter ? p.or.withValues(alpha: 0.6) : p.traitDiscret,
        ),
      ),
      child: InkWell(
        onTap: () => unawaited(ActionsFiches.ouvrir(context, fiche.chemin)),
        borderRadius: BorderRadius.circular(Rayons.moyen),
        child: Padding(
          padding: const EdgeInsets.all(Espacements.m - 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Medaillon(couleur: couleur, texte: fiche.titre, taille: 36),
                  const SizedBox(width: Espacements.s + 2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          fiche.titre,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          <String>[
                            ApparenceFiche.libelleType(l10n, type),
                            if (statut is String && statut.trim().isNotEmpty)
                              ApparenceFiche.libelleOption(l10n, statut.trim()),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: couleur,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Espacements.s + 2),
              if (aCompleter && questions.isNotEmpty)
                Text(
                  l10n.fichesACommencer(l10n.questionGuide(questions.first)),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: p.texteDiscret,
                    fontStyle: FontStyle.italic,
                  ),
                )
              else
                for (final DefinitionChamp c in champs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text.rich(
                      TextSpan(
                        children: <InlineSpan>[
                          TextSpan(
                            text: '${ApparenceFiche.libelleChamp(l10n, c)}  ',
                            style: TextStyle(color: p.texteDiscret),
                          ),
                          TextSpan(
                            text: texteChamp(
                              l10n,
                              calendriers,
                              c,
                              fiche.champs[c.cle],
                            ),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color:
                                  c.type == TypeChamp.lien ||
                                      c.type == TypeChamp.listeLiens
                                  ? p.or
                                  : p.texte,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
              const Spacer(),
              Row(
                children: <Widget>[
                  Icon(Icons.link, size: 14, color: p.texteDiscret),
                  const SizedBox(width: 4),
                  Text(
                    l10n.grapheLiensNombre(fiche.liens),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: p.texteDiscret,
                    ),
                  ),
                  const Spacer(),
                  BarreCompletude(taux: taux),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Grille de cartes, autant de colonnes que la largeur le permet.
class GrilleFiches extends StatelessWidget {
  const new({
    required this.fiches,
    required this.typeDe,
    required this.calendriers,
    super.key,
  });

  final List<FicheDetaillee> fiches;
  final TypeFiche Function(FicheDetaillee f) typeDe;
  final CatalogueCalendriers calendriers;

  static const double largeurMin = 230;
  static const double hauteur = 168;

  static const double ecart = Espacements.s + 2;

  /// Nombre de colonnes pour une largeur disponible.
  static int colonnes(double largeur) =>
      ((largeur + ecart) / (largeurMin + ecart)).floor().clamp(1, 6);

  /// Grille paresseuse (seules les cartes visibles sont construites),
  /// dans une [CustomScrollView]. Centrée dans [largeurMax].
  static Widget sliver({
    required List<FicheDetaillee> fiches,
    required TypeFiche Function(FicheDetaillee f) typeDe,
    required CatalogueCalendriers calendriers,
    double largeurMax = Largeurs.pageMax,
  }) => SliverLayoutBuilder(
    builder: (BuildContext context, SliverConstraints c) {
      final double marge = math.max(0, (c.crossAxisExtent - largeurMax) / 2);
      return SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: marge),
        sliver: SliverGrid.builder(
          key: ClesVueFiches.grille,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: colonnes(c.crossAxisExtent - 2 * marge),
            mainAxisSpacing: ecart,
            crossAxisSpacing: ecart,
            mainAxisExtent: hauteur,
          ),
          itemCount: fiches.length,
          itemBuilder: (BuildContext context, int i) => CarteFicheResume(
            key: ValueKey<String>(fiches[i].id),
            fiche: fiches[i],
            type: typeDe(fiches[i]),
            calendriers: calendriers,
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) => CustomScrollView(
    shrinkWrap: true,
    slivers: <Widget>[
      sliver(fiches: fiches, typeDe: typeDe, calendriers: calendriers),
    ],
  );
}

/// Colonnes fixes du tableau (les champs du type suivent).
enum ColonneTableau { titre, type, statut, liens, completude, modifiee }

/// Tableau dense des fiches, colonnes triables. Avec [surSelection], les
/// lignes se cochent (modification groupée) et un clic sur le titre
/// ouvre la fiche.
class TableauFiches extends StatefulWidget {
  const new({
    required this.fiches,
    required this.typeDe,
    this.limite,
    this.champs = const <DefinitionChamp>[],
    this.texteChamp,
    this.selection = const <String>{},
    this.surSelection,
    super.key,
  });

  final List<FicheDetaillee> fiches;
  final TypeFiche Function(FicheDetaillee f) typeDe;

  /// Nombre de lignes montrées (après tri) ; `null` : toutes.
  final int? limite;

  /// Colonnes en plus : champs du type affiché (un seul type filtré).
  final List<DefinitionChamp> champs;

  /// Texte d'une valeur de champ (choix traduits, dates lisibles).
  final String Function(DefinitionChamp c, Object? v)? texteChamp;

  /// Chemins des fiches cochées.
  final Set<String> selection;
  final ValueChanged<Set<String>>? surSelection;

  static LocalKey ligne(String chemin) =>
      ValueKey<String>('fiches.tableau.ligne.$chemin');
  static Key titre(String chemin) => Key('fiches.tableau.titre.$chemin');

  @override
  State<TableauFiches> createState() => _TableauFichesState();
}

class _TableauFichesState extends State<TableauFiches> {
  /// Colonne triée : d'abord les colonnes fixes, puis les champs.
  int _colonne = ColonneTableau.titre.index;
  bool _croissant = true;

  @override
  void didUpdateWidget(TableauFiches ancien) {
    super.didUpdateWidget(ancien);
    if (_colonne >= ColonneTableau.values.length + widget.champs.length) {
      _colonne = ColonneTableau.titre.index;
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final DateFormat format = DateFormat.yMMMd('fr');
    final int fixes = ColonneTableau.values.length;
    String statut(FicheDetaillee f) => switch (f.champs['statut']) {
      final String s when s.trim().isNotEmpty => ApparenceFiche.libelleOption(
        l10n,
        s.trim(),
      ),
      _ => '',
    };
    String champ(FicheDetaillee f, DefinitionChamp c) {
      final Object? v = f.champs[c.cle];
      if (v == null) return '';
      return widget.texteChamp?.call(c, v) ?? '$v';
    }

    Comparable<Object> cle(FicheDetaillee f) {
      if (_colonne >= fixes) {
        return champ(f, widget.champs[_colonne - fixes]).toLowerCase();
      }
      return switch (ColonneTableau.values[_colonne]) {
        ColonneTableau.titre => f.titre.toLowerCase(),
        ColonneTableau.type => ApparenceFiche.libelleType(
          l10n,
          widget.typeDe(f),
        ),
        ColonneTableau.statut => statut(f),
        ColonneTableau.liens => f.liens,
        ColonneTableau.completude => VueEnsemble.completude(
          f,
          widget.typeDe(f),
        ),
        ColonneTableau.modifiee =>
          f.resume.modifieLe?.millisecondsSinceEpoch ?? 0,
      };
    }

    final List<FicheDetaillee> lignes = <FicheDetaillee>[...widget.fiches]
      ..sort((FicheDetaillee a, FicheDetaillee b) {
        final int c = cle(a).compareTo(cle(b));
        return _croissant ? c : -c;
      });

    DataColumn colonne(String nom, int indice, {bool nombre = false}) =>
        DataColumn(
          label: Text(nom),
          numeric: nombre,
          onSort: (int _, bool croissant) => setState(() {
            _colonne = indice;
            _croissant = croissant;
          }),
        );

    final ValueChanged<Set<String>>? surSelection = widget.surSelection;
    void basculer(String chemin, bool? coche) {
      if (surSelection == null) return;
      final Set<String> s = <String>{...widget.selection};
      (coche ?? false) ? s.add(chemin) : s.remove(chemin);
      surSelection(s);
    }

    final List<FicheDetaillee> montrees = lignes
        .take(widget.limite ?? lignes.length)
        .toList();

    return Card(
      key: ClesVueFiches.tableau,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          sortColumnIndex: _colonne,
          sortAscending: _croissant,
          headingTextStyle: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          dataRowMinHeight: 44,
          dataRowMaxHeight: 48,
          showCheckboxColumn: surSelection != null,
          onSelectAll: surSelection == null
              ? null
              : (bool? tout) => surSelection(
                  (tout ?? false)
                      ? <String>{
                          for (final FicheDetaillee f in montrees) f.chemin,
                        }
                      : <String>{},
                ),
          columns: <DataColumn>[
            colonne(l10n.tableauTitre, ColonneTableau.titre.index),
            colonne(l10n.tableauType, ColonneTableau.type.index),
            colonne(l10n.tableauStatut, ColonneTableau.statut.index),
            colonne(
              l10n.tableauLiens,
              ColonneTableau.liens.index,
              nombre: true,
            ),
            colonne(l10n.tableauCompletude, ColonneTableau.completude.index),
            colonne(l10n.tableauModifiee, ColonneTableau.modifiee.index),
            for (final (int i, DefinitionChamp c) in widget.champs.indexed)
              colonne(ApparenceFiche.libelleChamp(l10n, c), fixes + i),
          ],
          rows: <DataRow>[
            for (final FicheDetaillee f in montrees)
              DataRow(
                key: TableauFiches.ligne(f.chemin),
                selected: widget.selection.contains(f.chemin),
                onSelectChanged: surSelection == null
                    ? (_) => unawaited(ActionsFiches.ouvrir(context, f.chemin))
                    : (bool? coche) => basculer(f.chemin, coche),
                cells: <DataCell>[
                  DataCell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: ApparenceFiche.couleur(
                              context,
                              widget.typeDe(f),
                            ),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: Espacements.s),
                        Text(
                          f.titre,
                          key: TableauFiches.titre(f.chemin),
                          style: theme.textTheme.labelLarge?.copyWith(
                            decoration: surSelection == null
                                ? null
                                : TextDecoration.underline,
                            decorationColor: theme.colorScheme.outline,
                          ),
                        ),
                      ],
                    ),
                    // En mode sélection, le titre ouvre la fiche.
                    onTap: surSelection == null
                        ? null
                        : () => unawaited(
                            ActionsFiches.ouvrir(context, f.chemin),
                          ),
                  ),
                  DataCell(
                    Text(ApparenceFiche.libelleType(l10n, widget.typeDe(f))),
                  ),
                  DataCell(Text(statut(f))),
                  DataCell(Text('${f.liens}')),
                  DataCell(
                    BarreCompletude(
                      taux: VueEnsemble.completude(f, widget.typeDe(f)),
                      largeur: 80,
                    ),
                  ),
                  DataCell(
                    Text(
                      f.resume.modifieLe == null
                          ? ''
                          : format.format(f.resume.modifieLe!.toLocal()),
                    ),
                  ),
                  for (final DefinitionChamp c in widget.champs)
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: Text(
                          champ(f, c),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Ce que montre un clic sur une ligne de « Santé de l'univers ».
enum FiltreSante { orphelines, liensCasses, sansObjectif, aCompleter }

/// Panneau latéral : fiches récemment modifiées et santé de l'univers.
class PanneauSante extends StatelessWidget {
  const new({
    required this.fiches,
    required this.sante,
    required this.filtre,
    required this.surFiltre,
    super.key,
  });

  final List<FicheDetaillee> fiches;
  final SanteUnivers sante;
  final FiltreSante? filtre;
  final ValueChanged<FiltreSante?> surFiltre;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    final List<FicheDetaillee> recentes =
        <FicheDetaillee>[
          for (final FicheDetaillee f in fiches)
            if (f.resume.modifieLe != null) f,
        ]..sort(
          (FicheDetaillee a, FicheDetaillee b) =>
              b.resume.modifieLe!.compareTo(a.resume.modifieLe!),
        );

    Widget carte(String titre, List<Widget> enfants, {Key? key}) => Card(
      key: key,
      margin: const EdgeInsets.only(bottom: Espacements.m),
      child: Padding(
        padding: const EdgeInsets.all(Espacements.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              titre,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: Espacements.s),
            ...enfants,
          ],
        ),
      ),
    );

    Widget ligne(
      String quoi,
      int n,
      String texte,
      IconData icone,
      FiltreSante? f,
    ) {
      final bool actif = f != null && filtre == f;
      final Color c = n == 0 ? const Color(0xFF4CC38A) : p.pourpre;
      return InkWell(
        key: ClesVueFiches.santeLigne(quoi),
        onTap: f == null || n == 0 ? null : () => surFiltre(actif ? null : f),
        borderRadius: BorderRadius.circular(Rayons.petit),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: Espacements.s,
            vertical: Espacements.s - 1,
          ),
          decoration: actif
              ? BoxDecoration(
                  color: p.conteneurOr,
                  borderRadius: BorderRadius.circular(Rayons.petit),
                )
              : null,
          child: Row(
            children: <Widget>[
              Icon(
                n == 0 ? Icons.check_circle_outline : icone,
                size: 17,
                color: c,
              ),
              const SizedBox(width: Espacements.s),
              Expanded(child: Text(texte, style: theme.textTheme.bodySmall)),
              if (f != null && n > 0)
                Icon(
                  actif ? Icons.close : Icons.chevron_right,
                  size: 16,
                  color: p.texteDiscret,
                ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        0,
        Espacements.l,
        Espacements.l,
        Espacements.l,
      ),
      children: <Widget>[
        carte(l10n.fichesRecentes, <Widget>[
          for (final FicheDetaillee f in recentes.take(5))
            InkWell(
              onTap: () => unawaited(ActionsFiches.ouvrir(context, f.chemin)),
              borderRadius: BorderRadius.circular(Rayons.petit),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
                child: Text(
                  f.titre,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ]),
        carte(l10n.santeTitre, key: ClesVueFiches.sante, <Widget>[
          ligne(
            'orphelines',
            sante.orphelines.length,
            l10n.santeOrphelines(sante.orphelines.length),
            Icons.link_off,
            FiltreSante.orphelines,
          ),
          ligne(
            'casses',
            sante.liensCasses,
            l10n.santeLiensCasses(sante.liensCasses),
            Icons.broken_image_outlined,
            FiltreSante.liensCasses,
          ),
          ligne(
            'objectif',
            sante.sansObjectif.length,
            l10n.santeSansObjectif(sante.sansObjectif.length),
            Icons.flag_outlined,
            FiltreSante.sansObjectif,
          ),
          ligne(
            'completer',
            sante.aCompleter.length,
            l10n.santeACompleter(sante.aCompleter.length),
            Icons.edit_note,
            FiltreSante.aCompleter,
          ),
          const SizedBox(height: Espacements.xs),
          Text(
            l10n.santeAide,
            style: theme.textTheme.labelSmall?.copyWith(color: p.texteDiscret),
          ),
        ]),
      ],
    );
  }
}
