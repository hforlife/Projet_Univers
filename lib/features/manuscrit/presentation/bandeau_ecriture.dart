import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/core/theme/style_univers.dart';
import 'package:projet_univers/features/manuscrit/domain/journal_ecriture.dart';
import 'package:projet_univers/features/manuscrit/presentation/libelles_manuscrit.dart';

/// Statistiques d'écriture en tête du manuscrit : mots du jour (et
/// objectif), série de jours, avancement du tome ; en Mode Avancé, les
/// 14 derniers jours en petit graphique.
class BandeauEcriture extends StatelessWidget {
  const new({
    required this.journal,
    required this.reglages,
    required this.total,
    required this.chapitres,
    required this.aujourdhui,
    this.avance = false,
    super.key,
  });

  final JournalEcriture journal;
  final ReglagesManuscrit reglages;

  /// Mots de tout le manuscrit.
  final int total;
  final int chapitres;
  final DateTime aujourdhui;
  final bool avance;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final PaletteUnivers p = StyleUnivers.de(context).palette;
    final int jour = journal.motsDuJour(aujourdhui);
    final int? objectifJour = reglages.objectifJour;
    final int? objectifTome = reglages.objectifTome;
    final int serie = journal.serie(aujourdhui, objectif: objectifJour);
    final bool atteint = objectifJour != null && jour >= objectifJour;

    Widget tuile({required IconData icone, required List<Widget> enfants}) =>
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 200, maxWidth: 320),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icone, size: 22, color: p.or),
              const SizedBox(width: Espacements.s),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: enfants,
                ),
              ),
            ],
          ),
        );

    return Card(
      key: ClesManuscrit.bandeau,
      margin: const EdgeInsets.fromLTRB(
        Espacements.m,
        Espacements.s,
        Espacements.m,
        0,
      ),
      child: Padding(
        padding: const EdgeInsets.all(Espacements.m),
        child: Wrap(
          spacing: Espacements.xl,
          runSpacing: Espacements.m,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            tuile(
              icone: atteint
                  ? Icons.emoji_events_outlined
                  : Icons.edit_outlined,
              enfants: <Widget>[
                Text(
                  l10n.manuscritMotsAujourdhui(jour),
                  style: theme.textTheme.titleMedium,
                ),
                if (objectifJour != null) ...<Widget>[
                  Text(
                    l10n.manuscritObjectifJour(objectifJour),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    width: 180,
                    child: LinearProgressIndicator(
                      value: (jour / objectifJour).clamp(0, 1),
                      minHeight: 5,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ],
              ],
            ),
            tuile(
              icone: Icons.local_fire_department_outlined,
              enfants: <Widget>[
                Text(
                  l10n.manuscritSerie(serie),
                  style: theme.textTheme.titleSmall,
                ),
                if (avance)
                  Text(
                    l10n.manuscritMoyenne(journal.moyenne(aujourdhui, 30)),
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
            tuile(
              icone: Icons.menu_book_outlined,
              enfants: <Widget>[
                if (objectifTome == null)
                  Text(
                    l10n.manuscritTotal(l10n.compteurMots(total), chapitres),
                    style: theme.textTheme.titleSmall,
                  )
                else ...<Widget>[
                  Text(
                    l10n.manuscritTome(total, objectifTome),
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    width: 180,
                    child: LinearProgressIndicator(
                      value: (total / objectifTome).clamp(0, 1),
                      minHeight: 5,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ],
              ],
            ),
            if (avance)
              Tooltip(
                message: l10n.manuscritHistorique,
                child: SizedBox(
                  width: 196,
                  height: 44,
                  child: CustomPaint(
                    painter: _Histogramme(
                      jours: journal.derniersJours(aujourdhui, 14),
                      objectif: objectifJour,
                      couleur: p.or,
                      trait: p.traitDiscret,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Barres des mots écrits par jour ; trait de l'objectif.
class _Histogramme extends CustomPainter {
  const new({
    required this.jours,
    required this.objectif,
    required this.couleur,
    required this.trait,
  });

  final List<MotsDuJour> jours;
  final int? objectif;
  final Color couleur;
  final Color trait;

  @override
  void paint(Canvas canvas, Size taille) {
    if (jours.isEmpty) return;
    final int max = math.max(
      objectif ?? 1,
      jours.map((MotsDuJour j) => j.mots).fold<int>(1, math.max),
    );
    final double largeur = taille.width / jours.length;
    final Paint barre = Paint()..color = couleur;
    final Paint vide = Paint()..color = trait;
    for (int i = 0; i < jours.length; i++) {
      final double h = jours[i].mots == 0
          ? 2
          : math.max(3, taille.height * jours[i].mots / max);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * largeur + 2, taille.height - h, largeur - 4, h),
          const Radius.circular(2),
        ),
        jours[i].mots == 0 ? vide : barre,
      );
    }
    final int? o = objectif;
    if (o != null) {
      final double y = taille.height - taille.height * o / max;
      canvas.drawLine(
        Offset(0, y),
        Offset(taille.width, y),
        Paint()
          ..color = trait
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(_Histogramme old) =>
      old.jours != jours || old.objectif != objectif || old.couleur != couleur;
}
