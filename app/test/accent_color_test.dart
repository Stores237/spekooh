import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spekooh/data/accent_controller.dart';
import 'package:spekooh/data/repositories/profile_repository.dart';
import 'package:spekooh/data/token_storage.dart';
import 'package:spekooh/models/spekooh_user.dart';
import 'package:spekooh/sheets/edit_profile_sheet.dart';
import 'package:spekooh/theme/accent.dart';
import 'package:spekooh/theme/accent_scope.dart';
import 'package:spekooh/theme/app_colors.dart';
import 'package:spekooh/widgets/accent_picker.dart';

import 'support/l10n_test_app.dart';

void main() {
  late InMemoryTokenStorage storage;

  setUp(() {
    storage = InMemoryTokenStorage();
    AccentController.debugSetInstance(AccentController(storage: storage));
  });

  group('AccentTheme', () {
    test('defaults to Spekooh gold, matching the original gold gradient', () {
      final gold = AccentTheme.spekoohGold;
      expect(gold.isDefault, isTrue);
      expect(gold.gradient.colors, [AppColors.gold400, AppColors.gold700]);
      expect(AccentTheme.fromKeys(const []).keys, ['gold']);
    });

    test('two colours make a gradient from the first to the second', () {
      final theme = AccentTheme.fromKeys(const ['teal', 'blue']);
      expect(theme.gradient.colors, [accentSwatchFor('teal')!.light, accentSwatchFor('blue')!.deep]);
    });

    test('unknown keys are skipped instead of crashing', () {
      expect(AccentTheme.fromKeys(const ['neon', 'rose']).keys, ['rose']);
    });

    test('every palette key is unique and matches the backend list', () {
      expect(accentPalette.map((s) => s.key).toList(), ['gold', 'orange', 'coral', 'rose', 'mauve', 'indigo', 'blue', 'teal', 'green', 'ink']);
    });

    test('link text (deep) stays readable on the light surfaces for every colour', () {
      double luminance(Color c) => c.computeLuminance();
      double contrast(Color a, Color b) {
        final hi = luminance(a) > luminance(b) ? luminance(a) : luminance(b);
        final lo = luminance(a) > luminance(b) ? luminance(b) : luminance(a);
        return (hi + 0.05) / (lo + 0.05);
      }

      for (final s in accentPalette) {
        expect(contrast(s.deep, AppColors.surfaceCard), greaterThanOrEqualTo(4.5), reason: s.key);
        expect(contrast(s.deep, s.tint), greaterThanOrEqualTo(4.5), reason: '${s.key} on its own tint');
      }
    });
  });

  group('AccentController', () {
    test('saves the choice on the device and restores it on the next start', () async {
      await AccentController.instance.setColors(const ['teal', 'blue']);
      expect(Accent.primary, accentSwatchFor('teal')!.primary);

      final restarted = AccentController(storage: storage);
      await restarted.bootstrap();
      expect(restarted.theme.keys, ['teal', 'blue']);
    });

    test("the account's colour wins when it arrives", () async {
      await AccentController.instance.setColors(const ['rose']);
      await AccentController.instance.syncFromAccount(const ['green']);
      expect(AccentController.instance.theme.keys, ['green']);
      await AccentController.instance.syncFromAccount(const []);
      expect(AccentController.instance.theme.isDefault, isTrue);
    });
  });

  group('AccentPicker', () {
    testWidgets('one tap is solid, a second makes a gradient, a third replaces the second', (tester) async {
      var selected = <String>[];
      await tester.pumpWidget(l10nTestApp(Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => AccentPicker(selected: selected, onChanged: (k) => setState(() => selected = k)),
        ),
      )));

      await tester.tap(find.byKey(const ValueKey('accent-teal')));
      await tester.pump();
      expect(selected, ['teal']);

      await tester.tap(find.byKey(const ValueKey('accent-blue')));
      await tester.pump();
      expect(selected, ['teal', 'blue']);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('accent-rose')));
      await tester.pump();
      expect(selected, ['teal', 'rose']);

      await tester.tap(find.byKey(const ValueKey('accent-teal')));
      await tester.pump();
      expect(selected, ['rose']);

      await tester.tap(find.byKey(const ValueKey('accent-reset')));
      await tester.pump();
      expect(selected, isEmpty);
    });
  });

  group('Edit Profile', () {
    Future<MockProfileRepository> openSheet(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final repo = MockProfileRepository();
      await tester.pumpWidget(l10nTestApp(Scaffold(
        body: EditProfileSheet(user: const SpekoohUser(name: 'Ama', joinDate: '2026-01', submissionsCount: 0, quizzesCount: 0, redeemCode: '', redeemCodeSubtitle: ''), repository: repo),
      )));
      await tester.pump();
      return repo;
    }

    testWidgets('saving applies the colour app-wide and stores it on the account', (tester) async {
      final repo = await openSheet(tester);
      expect(find.text('App colour'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('accent-teal')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('accent-indigo')));
      await tester.pump();
      // Only a preview until Save.
      expect(AccentController.instance.theme.isDefault, isTrue);

      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();

      expect(repo.savedAccentColors, ['teal', 'indigo']);
      expect(AccentController.instance.theme.keys, ['teal', 'indigo']);
    });

    testWidgets('an unchanged colour is not re-saved', (tester) async {
      final repo = await openSheet(tester);
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(repo.savedAccentColors, isNull);
    });
  });

  testWidgets('AccentScope repaints in the new colour without losing screen state', (tester) async {
    await tester.pumpWidget(AccentScope(
      child: MaterialApp(
        home: Scaffold(
          body: Column(children: [
            const _AccentSwatchProbe(),
            const TextField(key: ValueKey('typed')),
          ]),
        ),
      ),
    ));
    await tester.enterText(find.byKey(const ValueKey('typed')), 'still here');
    expect(tester.widget<ColoredBox>(find.byKey(const ValueKey('probe'))).color, AppColors.gold500);

    await AccentController.instance.setColors(const ['green']);
    await tester.pump();

    expect(tester.widget<ColoredBox>(find.byKey(const ValueKey('probe'))).color, accentSwatchFor('green')!.primary);
    expect(find.text('still here'), findsOneWidget);
  });
}

/// Const, like many widgets in the app: only AccentScope's forced rebuild
/// can make it pick up a new colour.
class _AccentSwatchProbe extends StatelessWidget {
  const _AccentSwatchProbe();

  @override
  Widget build(BuildContext context) => ColoredBox(key: const ValueKey('probe'), color: Accent.primary, child: const SizedBox(width: 10, height: 10));
}
