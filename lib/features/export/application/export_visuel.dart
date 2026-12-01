import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/coffre_repository.dart';
import 'package:projet_univers/features/coffres/data/plateforme_coffres.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';

/// Format d'un export visuel (toile, frise).
enum FormatExport {
  png(extension: 'png'),
  svg(extension: 'svg'),
  pdf(extension: 'pdf');

  new({required this.extension});

  final String extension;
}

/// Ce qu'on exporte : la vue à l'écran, ou tout le contenu.
enum ZoneExport { visible, tout }

/// Rendu et enregistrement des exports visuels.
abstract final class ExportVisuel {
  /// Plus grand côté d'une image exportée (mémoire bornée).
  static const double coteMax = 6000;

  /// Rendu PNG de [dessiner] sur [taille] (pixels logiques), à
  /// [densite] pixels par pixel logique.
  static Future<Uint8List> png({
    required Size taille,
    required void Function(Canvas canvas, Size taille) dessiner,
    double densite = 2,
  }) async {
    final double d = math.min(
      densite,
      coteMax / math.max(1, math.max(taille.width, taille.height)),
    );
    final ui.PictureRecorder enregistreur = ui.PictureRecorder();
    final Canvas canvas = Canvas(enregistreur)..scale(d);
    dessiner(canvas, taille);
    final ui.Picture image = enregistreur.endRecording();
    final ui.Image rendu = await image.toImage(
      math.max(1, (taille.width * d).ceil()),
      math.max(1, (taille.height * d).ceil()),
    );
    image.dispose();
    final ByteData? octets = await rendu.toByteData(
      format: ui.ImageByteFormat.png,
    );
    rendu.dispose();
    return octets!.buffer.asUint8List();
  }

  /// Un PDF d'une page à la taille de l'image (proportions gardées).
  static Future<Uint8List> pdf(
    Uint8List png,
    Size taille, {
    String titre = '',
  }) async {
    final pw.Document doc = pw.Document(
      title: titre,
      creator: 'Projet Univers',
    );
    final pw.MemoryImage image = pw.MemoryImage(png);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(taille.width, taille.height),
        margin: pw.EdgeInsets.zero,
        build: (pw.Context _) => pw.Image(image),
      ),
    );
    return await doc.save();
  }

  /// Demande format et zone ; `null` si l'auteur annule.
  static Future<(FormatExport, ZoneExport)?> choisir(BuildContext context) =>
      showDialog<(FormatExport, ZoneExport)>(
        context: context,
        builder: (BuildContext _) => const _DialogueExport(),
      );

  /// Enregistre [octets] sous `<nom>.<extension>` (dialogue de
  /// destination, ou dossier des exports sur mobile) et le signale.
  static Future<void> enregistrer(
    BuildContext context,
    WidgetRef ref, {
    required String nom,
    required FormatExport format,
    required Uint8List octets,
  }) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final PlateformeCoffres plateforme = ref.read(plateformeCoffresProvider);
    final String base = CoffreRepository.nomDeDossier(nom);
    final String fichier =
        '${base.isEmpty ? 'Export' : base}.${format.extension}';
    final String? destination = plateforme.coffresDansDossierAppli
        ? p.join(await plateforme.dossierExports(), fichier)
        : await switch (format) {
            FormatExport.pdf => plateforme.choisirDestinationPdf(
              nomSuggere: fichier,
            ),
            _ => plateforme.choisirDestinationImage(
              nomSuggere: fichier,
              extension: format.extension,
            ),
          };
    if (destination == null || !context.mounted) return;
    try {
      await File(destination).writeAsBytes(octets, flush: true);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.exportVisuelFait(destination))),
      );
    } on FileSystemException catch (erreur, pile) {
      if (!context.mounted) return;
      afficherEchec(
        context,
        EchecFichier(
          message: 'Export impossible.',
          chemin: destination,
          cause: erreur,
          pileAppels: pile,
        ),
      );
    }
  }
}

class _DialogueExport extends StatefulWidget {
  const new();

  @override
  State<_DialogueExport> createState() => _DialogueExportState();
}

class _DialogueExportState extends State<_DialogueExport> {
  FormatExport _format = FormatExport.png;
  ZoneExport _zone = ZoneExport.tout;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    return AlertDialog(
      title: Text(l10n.exportVisuelTitre),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(l10n.exportVisuelFormat, style: theme.textTheme.titleSmall),
          const SizedBox(height: Espacements.xs),
          SegmentedButton<FormatExport>(
            showSelectedIcon: false,
            segments: <ButtonSegment<FormatExport>>[
              for (final FormatExport f in FormatExport.values)
                ButtonSegment<FormatExport>(
                  value: f,
                  label: Text(f.extension.toUpperCase()),
                ),
            ],
            selected: <FormatExport>{_format},
            onSelectionChanged: (Set<FormatExport> s) =>
                setState(() => _format = s.single),
          ),
          const SizedBox(height: Espacements.m),
          Text(l10n.exportVisuelZone, style: theme.textTheme.titleSmall),
          const SizedBox(height: Espacements.xs),
          SegmentedButton<ZoneExport>(
            showSelectedIcon: false,
            segments: <ButtonSegment<ZoneExport>>[
              ButtonSegment<ZoneExport>(
                value: ZoneExport.tout,
                label: Text(l10n.exportVisuelTout),
              ),
              ButtonSegment<ZoneExport>(
                value: ZoneExport.visible,
                label: Text(l10n.exportVisuelVisible),
              ),
            ],
            selected: <ZoneExport>{_zone},
            onSelectionChanged: (Set<ZoneExport> s) =>
                setState(() => _zone = s.single),
          ),
          const SizedBox(height: Espacements.s),
          Text(
            switch (_format) {
              FormatExport.png => l10n.exportVisuelAidePng,
              FormatExport.svg => l10n.exportVisuelAideSvg,
              FormatExport.pdf => l10n.exportVisuelAidePdf,
            },
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const Key('export.valider'),
          onPressed: () => Navigator.of(context).pop((_format, _zone)),
          child: Text(l10n.exportVisuelAction),
        ),
      ],
    );
  }
}
