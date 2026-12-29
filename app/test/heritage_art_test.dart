import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spekooh/data/repository_locator.dart';
import 'package:spekooh/screens/home/home_screen.dart';
import 'package:spekooh/screens/home/logged_in_home_screen.dart';
import 'package:spekooh/widgets/account_required_view.dart';
import 'package:spekooh/widgets/heritage_art.dart';

import 'support/l10n_test_app.dart';
import 'support/mock_repository_locator.dart';

void main() {
  setUp(() => RepositoryLocator.debugSetInstance(buildMockRepositoryLocator()));

  testWidgets('the mask appears once on guest Home and the log-in prompt still works', (tester) async {
    var opened = false;
    await tester.pumpWidget(l10nTestApp(HomeScreen(onLogin: () => opened = true)));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(HeritageMask), findsOneWidget);
    await tester.tap(find.text('Log in'));
    expect(opened, isTrue);
  });

  testWidgets('signed-in Home, used every day, carries no mask', (tester) async {
    await tester.pumpWidget(l10nTestApp(LoggedInHomeScreen()));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(HeritageMask), findsNothing);
  });

  testWidgets('the account prompt shows the mask and fits a small phone', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(l10nTestApp(const AccountRequiredView(body: 'Log in to browse papers.')));
    await tester.pump();
    expect(find.byType(HeritageMask), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('line-work stays a background, not a foreground', () {
    expect(heritageLinework().opacity, lessThan(0.25));
  });
}
