import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n/app_localizations.dart';
import '../theme/accent.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Edit Profile's app colour picker. Tap one swatch for a solid colour, a
/// second to blend the two into a gradient (numbered 1 and 2 in order),
/// tap a chosen one again to drop it. The preview shows a primary button,
/// a tinted chip and a link in the colour exactly as the app will draw them.
class AccentPicker extends StatelessWidget {
  const AccentPicker({super.key, required this.selected, required this.onChanged, this.enabled = true});

  /// Palette keys: empty means Spekooh gold.
  final List<String> selected;
  final ValueChanged<List<String>> onChanged;
  final bool enabled;

  void _tap(String key) {
    final next = [...selected];
    if (next.contains(key)) {
      next.remove(key);
    } else if (next.length < 2) {
      next.add(key);
    } else {
      next[1] = key;
    }
    onChanged(next);
  }

  static String swatchName(AppLocalizations l10n, String key) => switch (key) {
        'gold' => l10n.accentGold,
        'orange' => l10n.accentOrange,
        'coral' => l10n.accentCoral,
        'rose' => l10n.accentRose,
        'mauve' => l10n.accentMauve,
        'indigo' => l10n.accentIndigo,
        'blue' => l10n.accentBlue,
        'teal' => l10n.accentTeal,
        'green' => l10n.accentGreen,
        'ink' => l10n.accentInk,
        _ => key,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = selected.isEmpty ? AccentTheme.spekoohGold : AccentTheme.fromKeys(selected);
    final first = theme.swatches.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.accentPickerHint, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 12, color: AppColors.textSecondary)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final swatch in accentPalette)
              _SwatchDot(
                key: ValueKey('accent-${swatch.key}'),
                swatch: swatch,
                order: selected.indexOf(swatch.key) + 1,
                label: swatchName(l10n, swatch.key),
                onTap: enabled ? () => _tap(swatch.key) : null,
              ),
          ],
        ),
        const SizedBox(height: 14),
        // Live preview, drawn from the picked colours only.
        Container(
          key: const ValueKey('accent-preview'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.surfaceBg, borderRadius: BorderRadius.circular(16)),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(gradient: theme.gradient, borderRadius: BorderRadius.circular(999)),
                  child: Text(l10n.accentPreviewButton, style: TextStyle(fontFamily: plusJakartaSansFamily, color: AppColors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: first.tint, borderRadius: BorderRadius.circular(12)),
                child: Icon(LucideIcons.bookOpen, size: 18, color: first.deep),
              ),
              const SizedBox(width: 12),
              Text(l10n.accentPreviewLink, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 13, fontWeight: FontWeight.w700, color: first.deep)),
            ],
          ),
        ),
        if (selected.isNotEmpty && !theme.isDefault)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const ValueKey('accent-reset'),
              onPressed: enabled ? () => onChanged(const []) : null,
              child: Text(l10n.accentReset, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.gold700)),
            ),
          ),
      ],
    );
  }
}

class _SwatchDot extends StatelessWidget {
  const _SwatchDot({super.key, required this.swatch, required this.order, required this.label, required this.onTap});

  final AccentSwatch swatch;

  /// 1 or 2 when picked (its place in the gradient), 0 otherwise.
  final int order;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final picked = order > 0;
    return Semantics(
      button: true,
      selected: picked,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 44,
          height: 44,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: picked ? AppColors.ink900 : AppColors.borderSubtle, width: picked ? 2.5 : 1.5),
          ),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [swatch.light, swatch.deep]),
            ),
            alignment: Alignment.center,
            child: picked
                ? Text('$order', style: TextStyle(fontFamily: plusJakartaSansFamily, color: AppColors.white, fontWeight: FontWeight.w800, fontSize: 14))
                : null,
          ),
        ),
      ),
    );
  }
}
