import 'package:flutter/material.dart';
import '../widgets/icon_chip.dart';

class Subject {
  const Subject({
    this.id = 0,
    required this.key,
    required this.title,
    required this.tint,
    required this.icon,
    required this.code,
  });

  final int id;
  final String key;
  final String title;
  final IconChipTint tint;
  final IconData icon;
  final String code;

  /// Whether every word of [query] is in the name or the paper reference
  /// ([code], e.g. 0580). Ignores case, accents and dashes, so "francais"
  /// finds Français and "histoire geo" finds Histoire-Géo.
  bool matches(String query) {
    final text = _fold('$title $code');
    return _fold(query).split(' ').every(text.contains);
  }

  static String _fold(String value) {
    const from = 'àâäáãçéèêëîïíìôöóòõùûüúñ';
    const to = 'aaaaaceeeeiiiiooooouuuun';
    var text = value.toLowerCase().replaceAll('œ', 'oe').replaceAll('æ', 'ae');
    for (var i = 0; i < from.length; i++) {
      text = text.replaceAll(from[i], to[i]);
    }
    return text.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  }
}
