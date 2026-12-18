import 'package:flutter/material.dart';

import '../data/accent_controller.dart';
import 'app_colors.dart';

/// One colour of the curated palette a student picks their app colour
/// from (Edit Profile). Each is a ramp matching the gold tokens' roles in
/// DESIGN.md, so swapping it in keeps every screen's contrast intact:
/// [tint] light fills, [soft] soft accents, [light] outlines and gradient
/// start, [primary] main accent, [strong] deeper accent, [deep] link text
/// and gradient end (dark enough for text on the light surfaces).
class AccentSwatch {
  const AccentSwatch({
    required this.key,
    required this.tint,
    required this.soft,
    required this.light,
    required this.primary,
    required this.strong,
    required this.deep,
  });

  /// Stored on the account (User.accent_colors); never rename a key.
  final String key;
  final Color tint;
  final Color soft;
  final Color light;
  final Color primary;
  final Color strong;
  final Color deep;
}

/// Order is the order shown in the picker. Gold is Spekooh's own ramp and
/// the default. Keep keys in sync with backend ACCENT_COLOR_KEYS.
const accentPalette = <AccentSwatch>[
  AccentSwatch(key: 'gold', tint: AppColors.gold50, soft: AppColors.gold200, light: AppColors.gold400, primary: AppColors.gold500, strong: AppColors.gold600, deep: AppColors.gold700),
  AccentSwatch(key: 'orange', tint: Color(0xFFFFF1E6), soft: Color(0xFFFDC9A0), light: Color(0xFFF59E4C), primary: Color(0xFFE0731C), strong: Color(0xFFBF5B10), deep: Color(0xFF94440C)),
  AccentSwatch(key: 'coral', tint: Color(0xFFFBE3D8), soft: Color(0xFFF4B4A0), light: Color(0xFFE9805F), primary: Color(0xFFD1603C), strong: Color(0xFFB14A2B), deep: Color(0xFF8C3820)),
  AccentSwatch(key: 'rose', tint: Color(0xFFFDEBF1), soft: Color(0xFFF3B0C8), light: Color(0xFFE5729D), primary: Color(0xFFCF4F80), strong: Color(0xFFAE3A67), deep: Color(0xFF882C50)),
  AccentSwatch(key: 'mauve', tint: Color(0xFFF1E4EE), soft: Color(0xFFDDBAD5), light: Color(0xFFBF8FB5), primary: Color(0xFFA6709B), strong: Color(0xFF7D5474), deep: Color(0xFF613F5A)),
  AccentSwatch(key: 'indigo', tint: Color(0xFFEEF0FD), soft: Color(0xFFC3C8F6), light: Color(0xFF8790EE), primary: Color(0xFF6068DC), strong: Color(0xFF4A50C0), deep: Color(0xFF393D96)),
  AccentSwatch(key: 'blue', tint: Color(0xFFE6F1FC), soft: Color(0xFFADCFF4), light: Color(0xFF5AA2E6), primary: Color(0xFF2E80CF), strong: Color(0xFF2067AE), deep: Color(0xFF194F86)),
  AccentSwatch(key: 'teal', tint: Color(0xFFE2F4F1), soft: Color(0xFFA2DAD1), light: Color(0xFF3DB8A6), primary: Color(0xFF11998A), strong: Color(0xFF007F70), deep: Color(0xFF00665B)),
  AccentSwatch(key: 'green', tint: AppColors.green100, soft: Color(0xFFC6DCA0), light: Color(0xFF8CBA58), primary: AppColors.green500, strong: AppColors.green600, deep: Color(0xFF3A5E27)),
  AccentSwatch(key: 'ink', tint: Color(0xFFF0EBE2), soft: Color(0xFFD2C7B5), light: Color(0xFF85745D), primary: AppColors.ink700, strong: AppColors.ink800, deep: AppColors.ink900),
];

AccentSwatch? accentSwatchFor(String key) {
  for (final swatch in accentPalette) {
    if (swatch.key == key) return swatch;
  }
  return null;
}

/// A student's app colour: one swatch (solid) or two (a gradient from the
/// first to the second). Solid roles come from the first swatch; gradients
/// run from the first swatch's light shade to the last swatch's deep one,
/// the same way Spekooh's own gold gradient runs gold400 to gold700.
class AccentTheme {
  AccentTheme(List<AccentSwatch> swatches) : swatches = swatches.isEmpty ? [accentPalette.first] : swatches.take(2).toList();

  static final AccentTheme spekoohGold = AccentTheme([accentPalette.first]);

  /// Unknown keys (e.g. an older app reading a newer palette) are skipped.
  factory AccentTheme.fromKeys(List<String> keys) =>
      AccentTheme([for (final k in keys) ?accentSwatchFor(k)]);

  final List<AccentSwatch> swatches;

  List<String> get keys => [for (final s in swatches) s.key];
  bool get isDefault => keys.length == 1 && keys.single == 'gold';
  AccentSwatch get _first => swatches.first;
  AccentSwatch get _last => swatches.last;

  LinearGradient _gradient(Color a, Color b) =>
      LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a, b]);

  LinearGradient get gradient => _gradient(_first.light, _last.deep);
  LinearGradient get deepGradient => _gradient(_first.primary, _last.deep);
  LinearGradient get softGradient => _gradient(_first.tint, _last.soft);
}

/// The live app colour, read wherever the gold accent used to be hard-coded.
/// Not const: when it changes, AccentScope rebuilds every widget in place.
abstract final class Accent {
  static AccentTheme get _theme => AccentController.instance.theme;
  static AccentSwatch get _s => _theme.swatches.first;

  static Color get tint => _s.tint;
  static Color get soft => _s.soft;
  static Color get light => _s.light;
  static Color get primary => _s.primary;
  static Color get strong => _s.strong;
  static Color get deep => _s.deep;
  static LinearGradient get gradient => _theme.gradient;
  static LinearGradient get deepGradient => _theme.deepGradient;
  static LinearGradient get softGradient => _theme.softGradient;
}
