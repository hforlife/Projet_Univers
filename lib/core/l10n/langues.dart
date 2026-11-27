import 'package:flutter/widgets.dart';

/// Langues gérées par l'interface, dans l'ordre de préférence.
///
/// Le français est en tête : quand la langue de l'appareil n'est pas
/// gérée, Flutter retombe sur la première entrée de cette liste.
const List<Locale> languesSupportees = <Locale>[Locale('fr'), Locale('en')];
