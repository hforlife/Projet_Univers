import 'package:material_ui/material_ui.dart';
import 'package:projet_univers/core/domain/type_entite.dart';

/// Icône associée à chaque type de fiche.
extension IconeTypeEntite on TypeEntite {
  IconData get icone => switch (this) {
    TypeEntite.personnage => Icons.person_outline,
    TypeEntite.lieu => Icons.place_outlined,
    TypeEntite.faction => Icons.shield_outlined,
    TypeEntite.evenement => Icons.event_outlined,
    TypeEntite.pouvoir => Icons.bolt_outlined,
    TypeEntite.objet => Icons.diamond_outlined,
    TypeEntite.espece => Icons.pets_outlined,
    TypeEntite.note => Icons.sticky_note_2_outlined,
  };
}
