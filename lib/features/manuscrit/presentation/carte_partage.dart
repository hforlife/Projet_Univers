import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/coffres/application/coffres_providers.dart';
import 'package:projet_univers/features/entites/application/manuscrit_service.dart';
import 'package:projet_univers/features/entites/domain/entite.dart';
import 'package:projet_univers/features/export/application/export_visuel.dart';
import 'package:projet_univers/features/export/domain/document_fiche.dart';
import 'package:projet_univers/features/export/presentation/actions_export.dart';

/// Clés des tests.
abstract final class ClesCartePartage {
  static const Key carte = Key('cartePartage.carte');
  static const Key enregistrer = Key('cartePartage.enregistrer');
}

/// Carte d'une fiche à partager : image PNG de 1080 × 1350 (format
/// portrait des réseaux sociaux).
abstract final class CartePartage {
  static const Size taille = Size(1080, 1350);

  /// Aperçu puis enregistrement de la carte de [fiche].
  static Future<void> ouvrir(
    BuildContext context,
    WidgetRef ref,
    Entite fiche,
  ) async {
    final DocumentFiche? doc = ActionsExport.preparerDocument(
      context,
      ref,
      fiche,
    );
    if (doc == null) return;
    final String coffre =
        ref.read(coffreOuvertControleurProvider)?.coffre.nom ?? '';
    await showDialog<void>(
      context: context,
      builder: (BuildContext _) => _DialogueCarte(
        document: doc,
        extrait: extraitTexte(fiche.corps, 260),
        coffre: coffre,
      ),
    );
  }

  /// Image PNG du [RepaintBoundary] de clé [cle], à sa taille logique.
  static Future<Uint8List> enPng(GlobalKey cle) async {
    final RenderRepaintBoundary limite =
        cle.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final ui.Image image = await limite.toImage();
    try {
      final ByteData? octets = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      return octets!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }
}

class _DialogueCarte extends ConsumerStatefulWidget {
  const new({
    required this.document,
    required this.extrait,
    required this.coffre,
  });

  final DocumentFiche document;
  final String extrait;
  final String coffre;

  @override
  ConsumerState<_DialogueCarte> createState() => _DialogueCarteState();
}

class _DialogueCarteState extends ConsumerState<_DialogueCarte> {
  final GlobalKey _cle = GlobalKey(debugLabel: 'carte-partage');
  bool _enCours = false;

  Future<void> _enregistrer() async {
    setState(() => _enCours = true);
    final Uint8List png = await CartePartage.enPng(_cle);
    if (!mounted) return;
    final NavigatorState navigateur = Navigator.of(context);
    await ExportVisuel.enregistrer(
      context,
      ref,
      nom: widget.document.titre,
      format: FormatExport.png,
      octets: png,
    );
    if (mounted) navigateur.pop();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Size ecran = MediaQuery.sizeOf(context);
    final double hauteur = (ecran.height - 260).clamp(240, 560);
    final double largeur =
        hauteur * CartePartage.taille.width / CartePartage.taille.height;
    return AlertDialog(
      title: Text(l10n.cartePartageTitre),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            l10n.cartePartageDetail,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: Espacements.m),
          SizedBox(
            width: largeur,
            height: hauteur,
            child: FittedBox(
              child: RepaintBoundary(
                key: _cle,
                child: SizedBox.fromSize(
                  size: CartePartage.taille,
                  child: CarteFichePartage(
                    key: ClesCartePartage.carte,
                    document: widget.document,
                    extrait: widget.extrait,
                    coffre: widget.coffre,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.manuscritAnnuler),
        ),
        FilledButton.icon(
          key: ClesCartePartage.enregistrer,
          onPressed: _enCours ? null : _enregistrer,
          icon: const Icon(Icons.image_outlined),
          label: Text(l10n.cartePartageEnregistrer),
        ),
      ],
    );
  }
}

/// Carte d'une fiche, dessinée à 1080 × 1350 : image, type, titre,
/// champs principaux, extrait du texte, tags, nom de l'univers.
///
/// Couleurs fixes (pas celles du thème) : la carte est la même en mode
/// clair et sombre.
class CarteFichePartage extends StatelessWidget {
  const new({
    required this.document,
    required this.extrait,
    required this.coffre,
    super.key,
  });

  final DocumentFiche document;
  final String extrait;
  final String coffre;

  static const Color _fond = Color(0xFF15161D);
  static const Color _fondHaut = Color(0xFF232434);
  static const Color _or = Color(0xFFD9B26A);
  static const Color _texte = Color(0xFFF3EEE4);
  static const Color _discret = Color(0xFFA8A398);

  @override
  Widget build(BuildContext context) {
    final DocumentFiche d = document;
    final Uint8List? image = d.couverture;
    const TextStyle base = TextStyle(
      fontFamily: Polices.texte,
      color: _texte,
      decoration: TextDecoration.none,
    );
    final List<(String, String)> champs = d.champs.take(4).toList();
    return DefaultTextStyle(
      style: base,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[_fondHaut, _fond],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(
              height: image == null ? 300 : 600,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  if (image != null)
                    Image.memory(
                      image,
                      fit: BoxFit.cover,
                      errorBuilder: (BuildContext _, Object _, StackTrace? _) =>
                          const SizedBox.shrink(),
                    )
                  else
                    Center(
                      child: Container(
                        width: 200,
                        height: 200,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: _or, width: 4),
                        ),
                        child: Text(
                          d.titre.characters.firstOrNull?.toUpperCase() ?? '',
                          style: const TextStyle(
                            fontFamily: 'NotoSerifDisplay',
                            fontWeight: FontWeight.w700,
                            fontSize: 110,
                            color: _or,
                          ),
                        ),
                      ),
                    ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: <double>[0.55, 1],
                        colors: <Color>[Color(0x00232434), _fondHaut],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(80, 8, 80, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      d.sousTitre.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 28,
                        letterSpacing: 6,
                        fontWeight: FontWeight.w700,
                        color: _or,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      d.titre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'NotoSerifDisplay',
                        fontWeight: FontWeight.w700,
                        fontSize: 78,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 28),
                    for (final (String libelle, String valeur) in champs)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text.rich(
                          TextSpan(
                            children: <InlineSpan>[
                              TextSpan(
                                text: '$libelle   ',
                                style: const TextStyle(color: _discret),
                              ),
                              TextSpan(text: valeur),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 30),
                        ),
                      ),
                    if (extrait.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 18),
                      Expanded(
                        child: Text(
                          extrait,
                          overflow: TextOverflow.fade,
                          style: const TextStyle(
                            fontFamily: 'NotoSerif',
                            fontStyle: FontStyle.italic,
                            fontSize: 32,
                            height: 1.45,
                            color: _texte,
                          ),
                        ),
                      ),
                    ] else
                      const Spacer(),
                    if (d.tags.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 20),
                        child: Wrap(
                          spacing: 14,
                          runSpacing: 10,
                          clipBehavior: Clip.hardEdge,
                          children: <Widget>[
                            for (final String t in d.tags.take(5))
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(40),
                                  border: Border.all(
                                    color: _or.withValues(alpha: 0.7),
                                    width: 2,
                                  ),
                                ),
                                child: Text(
                                  '#$t',
                                  style: const TextStyle(
                                    fontSize: 24,
                                    color: _or,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(80, 24, 80, 56),
              child: Row(
                children: <Widget>[
                  Container(width: 60, height: 3, color: _or),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Text(
                      coffre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 26,
                        letterSpacing: 3,
                        color: _discret,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
