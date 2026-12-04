import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:projet_univers/core/erreurs/journal_erreurs.dart';
import 'package:projet_univers/core/fichiers/ecriture_atomique.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/result/failure.dart';
import 'package:projet_univers/core/routing/route_app.dart';
import 'package:projet_univers/core/routing/routeur_provider.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/aide/data/guide_pdf.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/coffres/data/plateforme_coffres.dart';
import 'package:projet_univers/features/coffres/presentation/message_echec.dart';
import 'package:projet_univers/features/entites/presentation/editeur/apercu_markdown.dart';
import 'package:projet_univers/features/export/presentation/actions_export.dart';

/// Clés de test du guide.
abstract final class ClesGuide {
  static const Key ecran = Key('guide.ecran');
  static const Key pdf = Key('guide.pdf');
}

/// Ouvre le guide du débutant.
void ouvrirGuide(BuildContext context) => unawaited(
  ProviderScope.containerOf(
    context,
    listen: false,
  ).read(routeurProvider).push<void>(RouteApp.guide.chemin),
);

/// Guide du débutant illustré (GUIDE.md et ses captures, livrés avec
/// l'appli) : lecture, et enregistrement en PDF.
class GuideScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends ConsumerState<GuideScreen> {
  late final Future<String> _texte = rootBundle.loadString(GuidePdf.source);
  bool _enCours = false;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Scaffold(
      key: ClesGuide.ecran,
      appBar: AppBar(
        title: Text(l10n.guideTitre),
        actions: <Widget>[
          IconButton(
            key: ClesGuide.pdf,
            tooltip: l10n.guidePdf,
            icon: _enCours
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.picture_as_pdf_outlined),
            onPressed: _enCours ? null : () => unawaited(_enregistrerPdf()),
          ),
          const SizedBox(width: Espacements.s),
        ],
      ),
      body: FutureBuilder<String>(
        future: _texte,
        builder: (BuildContext context, AsyncSnapshot<String> s) {
          final String? texte = s.data;
          if (texte == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Markdown(
                data: texte,
                selectable: true,
                padding: const EdgeInsets.fromLTRB(
                  Espacements.l,
                  Espacements.m,
                  Espacements.l,
                  Espacements.xl,
                ),
                styleSheet: ApercuMarkdown.feuille(context),
                imageBuilder: (Uri uri, String? titre, String? alt) =>
                    _Capture(chemin: uri.toString(), legende: alt),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _enregistrerPdf() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ScaffoldMessengerState messager = ScaffoldMessenger.of(context);
    final PlateformeCoffres plateforme = ref.read(plateformeCoffresProvider);
    const String nom = 'Guide Projet Univers.pdf';
    final String? destination = plateforme.coffresDansDossierAppli
        ? p.join(await plateforme.dossierExports(), nom)
        : await plateforme.choisirDestinationPdf(nomSuggere: nom);
    if (destination == null || !mounted) return;
    setState(() => _enCours = true);
    Failure? echec;
    try {
      final String texte = await _texte;
      final Map<String, Uint8List> images = <String, Uint8List>{
        for (final String chemin in GuidePdf.images(texte))
          chemin: (await rootBundle.load(chemin)).buffer.asUint8List(),
      };
      final Uint8List octets = await GuidePdf.generer(
        markdown: texte,
        images: images,
        polices: await chargerPolicesPdf(),
        pied: l10n.guidePied,
      );
      await EcritureAtomique.ecrireOctets(destination, octets);
    } on Object catch (erreur, pile) {
      echec = EchecFichier(
        message: 'Enregistrement du guide impossible.',
        chemin: destination,
        cause: erreur,
        pileAppels: pile,
      );
      JournalErreurs.consigner(echec);
    }
    if (!mounted) return;
    setState(() => _enCours = false);
    if (echec != null) {
      afficherEchec(context, echec);
      return;
    }
    messager.showSnackBar(
      SnackBar(content: Text(l10n.guidePdfTermine(destination))),
    );
  }
}

/// Capture d'écran du guide, encadrée, avec sa légende.
class _Capture extends StatelessWidget {
  const new({required this.chemin, required this.legende});

  final String chemin;
  final String? legende;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Espacements.s),
      child: Column(
        children: <Widget>[
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 460),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: theme.colorScheme.outlineVariant),
                borderRadius: BorderRadius.circular(Rayons.petit),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(Rayons.petit),
                child: Image.asset(
                  chemin,
                  semanticLabel: legende,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
          if (legende case final String l when l.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Espacements.xs),
              child: Text(
                l,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
