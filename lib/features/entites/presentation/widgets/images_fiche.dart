import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';

/// Image d'un fichier du coffre, avec un repli si le fichier manque.
class ImageCoffre extends StatelessWidget {
  const new({required this.chemin, this.hauteur, this.largeur, super.key});

  /// Chemin ABSOLU du fichier.
  final String chemin;
  final double? hauteur;
  final double? largeur;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(Rayons.moyen),
    child: Image.file(
      File(chemin),
      height: hauteur,
      width: largeur,
      fit: BoxFit.cover,
      // Décodage à la taille affichée : économe en mémoire.
      cacheHeight: hauteur == null ? null : (hauteur! * 2).round(),
      errorBuilder: (BuildContext context, Object erreur, StackTrace? pile) =>
          SizedBox(
            height: hauteur,
            width: largeur,
            child: const Center(child: Icon(Icons.broken_image_outlined)),
          ),
    ),
  );
}

/// Image principale de la fiche : aperçu, choix, retrait.
class SectionImagePrincipale extends StatelessWidget {
  const new({
    required this.cheminAbsolu,
    required this.surChoisir,
    required this.surRetirer,
    super.key,
  });

  final String? cheminAbsolu;
  final VoidCallback surChoisir;
  final VoidCallback surRetirer;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? image = cheminAbsolu;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (image != null) ...<Widget>[
          ImageCoffre(chemin: image, hauteur: 220),
          const SizedBox(height: Espacements.s),
        ],
        Wrap(
          spacing: Espacements.s,
          children: <Widget>[
            OutlinedButton.icon(
              onPressed: surChoisir,
              icon: const Icon(Icons.image_outlined),
              label: Text(l10n.ficheChoisirImage),
            ),
            if (image != null)
              TextButton(
                onPressed: surRetirer,
                child: Text(l10n.ficheRetirerImage),
              ),
          ],
        ),
      ],
    );
  }
}

/// Galerie : vignettes, ajout et retrait.
class GalerieFiche extends StatelessWidget {
  const new({
    required this.cheminsAbsolus,
    required this.surAjouter,
    required this.surRetirer,
    super.key,
  });

  final List<String> cheminsAbsolus;
  final VoidCallback surAjouter;

  /// Retire l'image d'indice donné.
  final ValueChanged<int> surRetirer;

  static const double _taille = 96;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Wrap(
      spacing: Espacements.s,
      runSpacing: Espacements.s,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        for (int i = 0; i < cheminsAbsolus.length; i++)
          Stack(
            children: <Widget>[
              ImageCoffre(
                chemin: cheminsAbsolus[i],
                hauteur: _taille,
                largeur: _taille,
              ),
              Positioned(
                top: 0,
                right: 0,
                child: IconButton.filledTonal(
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  tooltip: l10n.ficheRetirerImage,
                  icon: const Icon(Icons.close),
                  onPressed: () => surRetirer(i),
                ),
              ),
            ],
          ),
        OutlinedButton.icon(
          onPressed: surAjouter,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(l10n.ficheAjouterImage),
        ),
      ],
    );
  }
}
