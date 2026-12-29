import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'heritage_pattern_strip.dart';

/// Spekooh's own African-inspired artwork (owner request, 2026-12-29),
/// drawn for this app rather than traced from the owner's reference mural,
/// which is another artist's work. Sources: `branding_src/heritage_*.svg`.
///
/// Dosage rule (DESIGN.md "Heritage art"): at most one mask on a screen, and
/// only where someone arrives or where there is nothing to show yet; line-work
/// only behind dark cards and the splash, never behind text on a light
/// background.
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

/// The dark title card at the top of a section (Forum, Contribution): title,
/// optional subtitle, quiet line-work and the woven strip along its foot.
class HeritageBanner extends StatelessWidget {
  const HeritageBanner({super.key, required this.title, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      decoration: BoxDecoration(color: AppColors.ink900, borderRadius: BorderRadius.circular(18), image: heritageLinework(width: 200)),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontFamily: plusJakartaSansFamily, fontWeight: FontWeight.w800, fontSize: 20, color: AppColors.white)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(subtitle!, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 12, color: AppColors.textOnDarkMuted)),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 12), trailing!],
            ],
          ),
          const SizedBox(height: 10),
          const HeritagePatternStrip.onDark(height: 12),
        ],
      ),
    );
  }
}

/// An honest "nothing here yet" with the mask above it, instead of a grey
/// icon. [title] is optional; the message is always the screen's own words.
class HeritageEmptyState extends StatelessWidget {
  const HeritageEmptyState({super.key, this.title, required this.message});

  final String? title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const HeritageMask(height: 112),
            const SizedBox(height: 14),
            if (title != null) ...[
              Text(title!, textAlign: TextAlign.center, style: TextStyle(fontFamily: plusJakartaSansFamily, fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.textPrimary)),
              const SizedBox(height: 4),
            ],
            Text(message, textAlign: TextAlign.center, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 13, color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }
}
