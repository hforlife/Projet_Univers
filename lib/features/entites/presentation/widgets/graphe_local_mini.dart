import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/features/entites/application/entites_providers.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';
import 'package:projet_univers/features/graphe/application/graphe_providers.dart';
import 'package:projet_univers/features/graphe/domain/graphe_donnees.dart';

/// Graphe local d'une fiche, en miniature : la fiche au centre, ses
/// voisines en cercle, puis (profondeur 2) les voisines de celles-ci.
class GrapheLocalMini extends ConsumerWidget {
  const new({
    required this.id,
    this.profondeur = profondeurMax,
    this.surRelier,
    this.hauteur = 190,
    super.key,
  });

  final String id;

  /// 1 : voisines directes seulement ; 2 : plus leurs voisines.
  final int profondeur;

  /// Action de l'état vide « Relier à une autre fiche » (aucun bouton si
  /// `null`).
  final VoidCallback? surRelier;
  final double hauteur;

  /// Profondeurs proposées : au-delà, la miniature devient illisible
  /// (le graphe complet va jusqu'à 3).
  static const int profondeurMax = 2;

  /// Clé du bouton de l'état vide.
  static const Key cleRelier = Key('grapheLocalMini.relier');

  /// Voisins au plus de 8 + 12, pour rester lisible.
  static const int maxNiveau1 = 8;
  static const int maxNiveau2 = 12;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Toiles affichées comme nœuds : il faut le graphe complet ; sinon le
    // voisinage de la fiche suffit (quelques lignes de l'index).
    final GrapheDonnees? g = ref.watch(toilesDansGrapheProvider)
        ? ref.watch(grapheCoffreProvider).value
        : ref.watch(grapheLocalProvider(id, profondeur)).value;
    final RegistreTypes registre = ref.watch(registreTypesProvider);
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    final int? centre = g?.indiceDe(id);
    if (g == null || centre == null) return SizedBox(height: hauteur);

    final _Adjacence adj = _Adjacence.de(g);
    final Map<int, Set<int>> voisins = adj.voisins;
    final Map<(int, int), AreteGraphe> aretes = adj.aretes;
    int degre(int i) => voisins[i]?.length ?? 0;
    final List<int> niveau1 = (voisins[centre]?.toList() ?? <int>[])
      ..sort((int a, int b) => degre(b).compareTo(degre(a)));
    final List<int> n1 = niveau1.take(maxNiveau1).toList();
    final List<int> n2 = <int>[];
    for (final int v in profondeur >= 2 ? n1 : const <int>[]) {
      for (final int w in voisins[v] ?? const <int>{}) {
        if (w != centre && !n1.contains(w) && !n2.contains(w)) n2.add(w);
      }
    }
    final List<int> n2r = n2.take(maxNiveau2).toList();
    if (n1.isEmpty) return _vide(context);

    Color couleur(int i) {
      final NoeudGraphe n = g.noeuds[i];
      final TypeFiche t = registre.typePourFiche(
        code: n.type,
        cheminRelatif: n.chemin,
      );
      return ApparenceFiche.couleur(context, t);
    }

    return SizedBox(
      height: hauteur,
      child: CustomPaint(
        size: Size.infinite,
        painter: _PeintreGrapheLocal(
          centre: (centre, g.noeuds[centre].titre, couleur(centre)),
          niveau1: <(int, String, Color)>[
            for (final int i in n1) (i, g.noeuds[i].titre, couleur(i)),
          ],
          niveau2: <(int, Color)>[for (final int i in n2r) (i, couleur(i))],
          aretes: aretes,
          palette: p,
          style: Theme.of(context).textTheme.labelSmall!,
        ),
      ),
    );
  }

  /// État vide : une phrase et, si possible, l'action pour relier.
  Widget _vide(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppLocalizations l10n = AppLocalizations.of(context);
    final VoidCallback? relier = surRelier;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Espacements.m),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.hub_outlined, size: 32, color: theme.colorScheme.outline),
          const SizedBox(height: Espacements.s),
          Text(
            l10n.ficheGrapheVide,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (relier != null) ...<Widget>[
            const SizedBox(height: Espacements.s),
            FilledButton.tonalIcon(
              key: cleRelier,
              onPressed: relier,
              icon: const Icon(Icons.add_link),
              label: Text(l10n.relationsAjouter),
            ),
          ],
        ],
      ),
    );
  }
}

/// Voisins et arêtes (non orientées) d'un graphe, calculés une fois par
/// instance de [GrapheDonnees].
class _Adjacence {
  new _(GrapheDonnees g) {
    for (final AreteGraphe a in g.aretes) {
      (voisins[a.source] ??= <int>{}).add(a.cible);
      (voisins[a.cible] ??= <int>{}).add(a.source);
      final (int, int) k = a.source < a.cible
          ? (a.source, a.cible)
          : (a.cible, a.source);
      // Une relation typée l'emporte sur un simple lien.
      if (aretes[k] == null || a.genre == GenreArete.relation) aretes[k] = a;
    }
  }

  factory de(GrapheDonnees g) => _caches[g] ??= _Adjacence._(g);

  static final Expando<_Adjacence> _caches = Expando<_Adjacence>();

  final Map<int, Set<int>> voisins = <int, Set<int>>{};
  final Map<(int, int), AreteGraphe> aretes = <(int, int), AreteGraphe>{};
}

class _PeintreGrapheLocal extends CustomPainter {
  new({
    required this.centre,
    required this.niveau1,
    required this.niveau2,
    required this.aretes,
    required this.palette,
    required this.style,
  });

  final (int, String, Color) centre;
  final List<(int, String, Color)> niveau1;
  final List<(int, Color)> niveau2;
  final Map<(int, int), AreteGraphe> aretes;
  final PaletteUnivers palette;
  final TextStyle style;

  @override
  void paint(Canvas canvas, Size taille) {
    final Offset c = taille.center(Offset.zero);
    final double r1 = math.min(taille.width, taille.height) * 0.34;
    final double r2 = math.min(taille.width / 2, taille.height / 2) * 0.92;
    final Map<int, Offset> pos = <int, Offset>{centre.$1: c};
    for (int k = 0; k < niveau1.length; k++) {
      final double a = -math.pi / 2 + 2 * math.pi * k / niveau1.length;
      pos[niveau1[k].$1] =
          c + Offset(math.cos(a) * r1 * 1.25, math.sin(a) * r1);
    }
    for (int k = 0; k < niveau2.length; k++) {
      final double a =
          -math.pi / 2 +
          math.pi / niveau2.length +
          2 * math.pi * k / niveau2.length;
      pos[niveau2[k].$1] =
          c + Offset(math.cos(a) * r2 * 1.35, math.sin(a) * r2);
    }

    // Arêtes entre nœuds affichés.
    for (final MapEntry<(int, int), AreteGraphe> e in aretes.entries) {
      final Offset? a = pos[e.key.$1];
      final Offset? b = pos[e.key.$2];
      if (a == null || b == null) continue;
      final String? rel = e.value.typeRelation;
      // Seules les arêtes qui partent du centre ou du premier cercle :
      // le second cercle reste un halo, pas une pelote.
      final bool centrale =
          e.key.$1 == centre.$1 ||
          e.key.$2 == centre.$1 ||
          niveau1.any(((int, String, Color) n) => n.$1 == e.key.$1) &&
              niveau1.any(((int, String, Color) n) => n.$1 == e.key.$2);
      final bool vers2 = !centrale;
      final Color couleur = rel == null
          ? palette.trait
          : JetonsDesign.couleurRelation(
              palette.texte.computeLuminance() > 0.5
                  ? Brightness.dark
                  : Brightness.light,
              rel,
            );
      if (vers2 && rel == null) continue;
      canvas.drawLine(
        a,
        b,
        Paint()
          ..color = couleur.withValues(
            alpha: vers2 ? 0.35 : (rel == null ? 0.6 : 0.8),
          )
          ..strokeWidth = vers2 ? 0.8 : (rel == null ? 1 : 1.4),
      );
    }

    void noeud(Offset o, double r, Color couleur, {bool halo = false}) {
      if (halo) {
        canvas.drawCircle(
          o,
          r + 6,
          Paint()..color = couleur.withValues(alpha: 0.22),
        );
      }
      canvas
        ..drawCircle(o, r, Paint()..color = couleur)
        ..drawCircle(
          o,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = palette.surfaceBasse,
        );
    }

    for (final (int i, Color couleur) in niveau2) {
      noeud(pos[i]!, 4, couleur.withValues(alpha: 0.8));
    }
    for (final (int i, String titre, Color couleur) in niveau1) {
      noeud(pos[i]!, 7, couleur);
      _libelle(canvas, titre, pos[i]! + const Offset(0, 10), taille.width / 3);
    }
    noeud(c, 12, centre.$3, halo: true);
    _libelle(
      canvas,
      centre.$2,
      c + const Offset(0, 17),
      taille.width / 2,
      gras: true,
    );
  }

  void _libelle(
    Canvas canvas,
    String texte,
    Offset haut,
    double largeurMax, {
    bool gras = false,
  }) {
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: texte,
        style: style.copyWith(
          fontSize: gras ? 11 : 9.5,
          fontWeight: gras ? FontWeight.w700 : FontWeight.w500,
          color: gras ? palette.texte : palette.texteDiscret,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: largeurMax);
    tp.paint(canvas, haut - Offset(tp.width / 2, 0));
  }

  @override
  bool shouldRepaint(_PeintreGrapheLocal old) =>
      old.centre != centre ||
      old.niveau1.length != niveau1.length ||
      old.niveau2.length != niveau2.length ||
      old.palette != palette;
}
