import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/l10n/generated/app_localizations.dart';
import 'package:projet_univers/core/theme/jetons_design.dart';
import 'package:projet_univers/features/entites/domain/definition_champ.dart';
import 'package:projet_univers/features/entites/domain/registre_types.dart';
import 'package:projet_univers/features/entites/domain/type_fiche.dart';
import 'package:projet_univers/features/entites/presentation/apparence_fiche.dart';

/// Choix fait dans la feuille « Nouvelle fiche ».
sealed class ChoixType {
  const new();
}

final class TypeExistant extends ChoixType {
  const new(this.type);
  final TypeFiche type;
}

final class NouveauType extends ChoixType {
  const new();
}

/// Dialogues de la feature fiches.
abstract final class DialoguesFiche {
  /// Feuille de choix du type (types du coffre + « Nouveau type… »).
  static Future<ChoixType?> choisirType(
    BuildContext context,
    RegistreTypes registre,
  ) => showModalBottomSheet<ChoixType>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (BuildContext context) {
      final AppLocalizations l10n = AppLocalizations.of(context);
      return SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Espacements.m),
              child: Text(
                l10n.ficheChoisirType,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final TypeFiche t in registre.types)
              ListTile(
                key: ValueKey<String>('choix-type-${t.code}'),
                leading: Icon(
                  ApparenceFiche.icone(t),
                  color: ApparenceFiche.couleur(context, t),
                ),
                title: Text(ApparenceFiche.libelleType(l10n, t)),
                onTap: () => Navigator.of(context).pop(TypeExistant(t)),
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.add),
              title: Text(l10n.ficheNouveauType),
              onTap: () => Navigator.of(context).pop(const NouveauType()),
            ),
          ],
        ),
      );
    },
  );

  /// Demande un texte non vide ; `null` si annulé.
  static Future<String?> demanderTexte(
    BuildContext context, {
    required String titre,
    required String libelle,
    required String messageVide,
    String? Function(String valeur)? valider,
    String valeurInitiale = '',
    String? action,
    String? aide,
  }) => showDialog<String>(
    context: context,
    builder: (BuildContext context) => _DialogueTexte(
      titre: titre,
      libelle: libelle,
      messageVide: messageVide,
      valider: valider,
      valeurInitiale: valeurInitiale,
      action: action,
      aide: aide,
    ),
  );

  /// Nouveau champ personnalisé pour [type] ; `null` si annulé.
  static Future<DefinitionChamp?> nouveauChamp(
    BuildContext context,
    TypeFiche type,
  ) => showDialog<DefinitionChamp>(
    context: context,
    builder: (BuildContext context) => _DialogueNouveauChamp(type: type),
  );

  static Future<bool> confirmer(
    BuildContext context, {
    required String titre,
    required String message,
    required String action,
  }) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? r = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(titre),
        content: Text(message),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.ficheAnnuler),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return r ?? false;
  }

  /// Choix d'un dossier parmi [dossiers].
  static Future<String?> choisirDossier(
    BuildContext context,
    List<String> dossiers,
  ) => showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (BuildContext context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: <Widget>[
          for (final String d in dossiers)
            ListTile(
              leading: const Icon(Icons.folder_outlined),
              title: Text(d),
              onTap: () => Navigator.of(context).pop(d),
            ),
        ],
      ),
    ),
  );
}

class _DialogueTexte extends StatefulWidget {
  const new({
    required this.titre,
    required this.libelle,
    required this.messageVide,
    this.valider,
    this.valeurInitiale = '',
    this.action,
    this.aide,
  });

  final String titre;
  final String libelle;
  final String messageVide;
  final String? Function(String valeur)? valider;
  final String valeurInitiale;
  final String? action;
  final String? aide;

  @override
  State<_DialogueTexte> createState() => _DialogueTexteState();
}

class _DialogueTexteState extends State<_DialogueTexte> {
  final GlobalKey<FormState> _formulaire = GlobalKey<FormState>();
  late final TextEditingController _texte = TextEditingController(
    text: widget.valeurInitiale,
  );

  @override
  void dispose() {
    _texte.dispose();
    super.dispose();
  }

  void _valider() {
    if (_formulaire.currentState?.validate() ?? false) {
      Navigator.of(context).pop(_texte.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.titre),
      content: Form(
        key: _formulaire,
        child: TextFormField(
          key: const Key('dialogue.texte'),
          controller: _texte,
          autofocus: true,
          decoration: InputDecoration(
            labelText: widget.libelle,
            helperText: widget.aide,
            helperMaxLines: 3,
          ),
          onFieldSubmitted: (_) => _valider(),
          validator: (String? v) {
            final String t = (v ?? '').trim();
            if (t.isEmpty) return widget.messageVide;
            return widget.valider?.call(t);
          },
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.ficheAnnuler),
        ),
        FilledButton(
          key: const Key('dialogue.valider'),
          onPressed: _valider,
          child: Text(widget.action ?? l10n.actionCreer),
        ),
      ],
    );
  }
}

class _DialogueNouveauChamp extends StatefulWidget {
  const new({required this.type});

  final TypeFiche type;

  @override
  State<_DialogueNouveauChamp> createState() => _DialogueNouveauChampState();
}

class _DialogueNouveauChampState extends State<_DialogueNouveauChamp> {
  final GlobalKey<FormState> _formulaire = GlobalKey<FormState>();
  final TextEditingController _libelle = TextEditingController();
  final TextEditingController _options = TextEditingController();
  TypeChamp _type = TypeChamp.texte;

  @override
  void dispose() {
    _libelle.dispose();
    _options.dispose();
    super.dispose();
  }

  String? _erreurCle(AppLocalizations l10n, String libelle) {
    final String cle = DefinitionChamp.cleDepuisLibelle(libelle);
    if (cle.isEmpty) return l10n.champNouveauInvalide;
    if (DefinitionChamp.clesReservees.contains(cle)) {
      return l10n.champNouveauInvalide;
    }
    if (widget.type.champ(cle) != null) return l10n.champNouveauInvalide;
    return null;
  }

  void _valider() {
    if (!(_formulaire.currentState?.validate() ?? false)) return;
    final String libelle = _libelle.text.trim();
    Navigator.of(context).pop(
      DefinitionChamp(
        cle: DefinitionChamp.cleDepuisLibelle(libelle),
        type: _type,
        libelle: libelle,
        options: _type == TypeChamp.choix
            ? <String>[
                for (final String o in _options.text.split(','))
                  if (o.trim().isNotEmpty) o.trim(),
              ]
            : const <String>[],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.champNouveauTitre),
      content: Form(
        key: _formulaire,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextFormField(
              controller: _libelle,
              autofocus: true,
              decoration: InputDecoration(labelText: l10n.champNouveauLibelle),
              validator: (String? v) {
                final String t = (v ?? '').trim();
                if (t.isEmpty) return l10n.champNouveauInvalide;
                return _erreurCle(l10n, t);
              },
            ),
            const SizedBox(height: Espacements.m),
            DropdownButtonFormField<TypeChamp>(
              initialValue: _type,
              decoration: InputDecoration(labelText: l10n.champNouveauType),
              items: <DropdownMenuItem<TypeChamp>>[
                for (final TypeChamp t in TypeChamp.values)
                  DropdownMenuItem<TypeChamp>(
                    value: t,
                    child: Text(ApparenceFiche.libelleTypeChamp(l10n, t)),
                  ),
              ],
              onChanged: (TypeChamp? t) {
                if (t != null) setState(() => _type = t);
              },
            ),
            if (_type == TypeChamp.choix) ...<Widget>[
              const SizedBox(height: Espacements.m),
              TextFormField(
                controller: _options,
                decoration: InputDecoration(
                  labelText: l10n.champNouveauOptions,
                  hintText: l10n.champNouveauOptionsIndice,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.ficheAnnuler),
        ),
        FilledButton(onPressed: _valider, child: Text(l10n.actionCreer)),
      ],
    );
  }
}
