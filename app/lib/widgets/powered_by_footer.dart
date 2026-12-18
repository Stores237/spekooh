import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// "Spekooh · Powered by [S] STORES" with the installed version under it,
/// at the bottom of Settings (same footer as STORES' other app, Huddle).
///
/// The version comes from the installed build itself (package_info_plus),
/// not from pubspec.yaml: beta APKs are built with --build-number
/// overrides, so only the platform knows the real build number.
class PoweredByFooter extends StatelessWidget {
  PoweredByFooter({super.key, Future<PackageInfo>? packageInfo})
      // Errors are swallowed right here, the moment the future exists, so a
      // platform that can't report its version just shows no version line.
      : packageInfo = (packageInfo ?? PackageInfo.fromPlatform()).then<PackageInfo?>((info) => info, onError: (Object _) => null);

  final Future<PackageInfo?> packageInfo;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    const ink = TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary);
    final muted = TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.textSecondary);

    // Full width and centred on its own: Settings lays its content out
    // left-aligned, which pushed this footer to the left edge (seen on
    // beta build 6).
    return Semantics(
      container: true,
      child: SizedBox(
        width: double.infinity,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Spekooh', style: ink),
              Text(' · ${l10n.poweredBy} ', style: muted),
              const _StoresMark(),
              const SizedBox(width: 6),
              const Text('STORES', style: ink),
            ],
          ),
          const SizedBox(height: 6),
          FutureBuilder<PackageInfo?>(
            future: packageInfo,
            builder: (context, snapshot) {
              final info = snapshot.data;
              if (info == null || info.version.isEmpty) return const SizedBox(height: 18);
              final text = info.buildNumber.isEmpty
                  ? l10n.appVersionShort(info.version)
                  : l10n.appVersion(info.version, info.buildNumber);
              return Text(text, key: const ValueKey('app-version'), textAlign: TextAlign.center, style: muted.copyWith(fontSize: 14));
            },
          ),
        ],
      ),
      ),
    );
  }
}

/// The STORES "S": a white letter on a dark rounded square.
class _StoresMark extends StatelessWidget {
  const _StoresMark();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: AppColors.ink900, borderRadius: BorderRadius.circular(6)),
        child: const Text(
          'S',
          style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.white, height: 1),
        ),
      ),
    );
  }
}
