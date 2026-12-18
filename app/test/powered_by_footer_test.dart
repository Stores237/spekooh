import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:spekooh/widgets/powered_by_footer.dart';

import 'support/l10n_test_app.dart';

PackageInfo _info({required String version, required String build}) =>
    PackageInfo(appName: 'Spekooh', packageName: 'com.spekooh.spekooh', version: version, buildNumber: build);

void main() {
  testWidgets('shows the brand line and the installed version with its build number', (tester) async {
    await tester.pumpWidget(l10nTestApp(Scaffold(body: PoweredByFooter(packageInfo: Future.value(_info(version: '1.0.0', build: '5'))))));
    await tester.pump();

    expect(find.text('Spekooh'), findsOneWidget);
    expect(find.text(' · Powered by '), findsOneWidget);
    expect(find.text('S'), findsOneWidget);
    expect(find.text('STORES'), findsOneWidget);
    expect(find.text('Version 1.0.0 (5)'), findsOneWidget);
  });

  testWidgets('leaves the build number out when the platform has none (web)', (tester) async {
    await tester.pumpWidget(l10nTestApp(Scaffold(body: PoweredByFooter(packageInfo: Future.value(_info(version: '1.0.0', build: ''))))));
    await tester.pump();
    expect(find.text('Version 1.0.0'), findsOneWidget);
  });

  testWidgets('still shows the brand line if the version cannot be read', (tester) async {
    await tester.pumpWidget(l10nTestApp(Scaffold(body: PoweredByFooter(packageInfo: Future.error(Exception('no plugin'))))));
    await tester.pump();
    expect(find.text('STORES'), findsOneWidget);
    expect(find.byKey(const ValueKey('app-version')), findsNothing);
  });

  testWidgets('stays centred on the screen inside a left-aligned column, like Settings', (tester) async {
    tester.view.physicalSize = const Size(800, 800); // wide enough for one line in the test font
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(l10nTestApp(Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [PoweredByFooter(packageInfo: Future.value(_info(version: '1.0.0', build: '6')))],
      ),
    )));
    await tester.pump();

    final screenCentre = tester.view.physicalSize.width / 2;
    final version = tester.getRect(find.text('Version 1.0.0 (6)'));
    // The brand line's visible content and the version are both centred.
    final brandLeft = tester.getTopLeft(find.text('Spekooh')).dx;
    final brandRight = tester.getTopRight(find.text('STORES')).dx;
    expect(((brandLeft + brandRight) / 2 - screenCentre).abs(), lessThan(2));
    expect((version.center.dx - screenCentre).abs(), lessThan(2));
  });
}
