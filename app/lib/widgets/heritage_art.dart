import 'package:flutter/material.dart';

/// Spekooh's own African-inspired artwork (owner request, 2026-12-29),
/// drawn for this app rather than traced from the owner's reference mural,
/// which is another artist's work. Sources: `branding_src/heritage_*.svg`.
///
/// Dosage rule (DESIGN.md "Heritage art"): at most one mask on a screen,
/// line-work only behind dark cards and the splash, never behind body text
/// on a light background.
class HeritageMask extends StatelessWidget {
  const HeritageMask({super.key, this.height = 96});

  final double height;

  @override
  Widget build(BuildContext context) {
    // Decorative: a screen reader has nothing useful to say about it.
    return Image.asset('assets/heritage/mask.png', height: height, excludeFromSemantics: true);
  }
}

/// The quarter-circle line-work, drawn into a corner of a decorated box. A
/// background image rather than a widget, so it never affects layout or taps
/// and is clipped by the box's own rounded corners.
DecorationImage heritageLinework({double opacity = 0.14, double width = 270, Color? color}) {
  return DecorationImage(
    image: const AssetImage('assets/heritage/linework.png'),
    alignment: Alignment.topRight,
    fit: BoxFit.none,
    scale: 720 / width, // the file is 720px wide
    opacity: opacity,
    colorFilter: color == null ? null : ColorFilter.mode(color, BlendMode.srcIn),
  );
}
