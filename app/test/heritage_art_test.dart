import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spekooh/data/repositories/assistant_repository.dart';
import 'package:spekooh/data/repository_locator.dart';
import 'package:spekooh/screens/home/home_screen.dart';
import 'package:spekooh/screens/home/logged_in_home_screen.dart';
import 'package:spekooh/data/repositories/papers_repository.dart';
import 'package:spekooh/models/exam_taxonomy.dart';
import 'package:spekooh/models/subject.dart';
import 'package:spekooh/screens/assistant/assistant_chat_screen.dart';
import 'package:spekooh/screens/forum/forum_screen.dart';
import 'package:spekooh/screens/papers/papers_screen.dart';
import 'package:spekooh/screens/submit/submit_screen.dart';
import 'package:spekooh/widgets/account_required_view.dart';
import 'package:spekooh/widgets/heritage_art.dart';

import 'support/l10n_test_app.dart';
import 'support/mock_repository_locator.dart';

/// A level nobody has a paper for yet, the normal case for most of
/// University once subjects are listed by level.
class _NoSubjectsRepository extends MockPapersRepository {
  ({String examType, String? track})? asked;

  @override
  Future<List<Subject>> getSubjects(ExamType examType, {String? track}) async {
    asked = (examType: examType.name, track: track);
    return const [];
  }
}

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

  for (final (name, build) in <(String, Widget Function())>[
    ('AI chat', () => AssistantChatScreen(repository: MockAssistantRepository())),
    ('Contribution', () => SubmitScreen()),
  ]) {
    testWidgets('$name shows the mask once and fits a small phone', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(l10nTestApp(build()));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(HeritageMask), findsOneWidget);
    });
  }

  testWidgets('Forum has the banner, and no mask while there are posts to read', (tester) async {
    await tester.pumpWidget(l10nTestApp(ForumScreen()));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(HeritageBanner), findsOneWidget);
    expect(find.byType(HeritageMask), findsNothing);
  });

  testWidgets('Papers asks for the subjects of the chosen level and says so when there are none', (tester) async {
    final repository = _NoSubjectsRepository();
    await tester.pumpWidget(l10nTestApp(PapersScreen(repository: repository)));
    await tester.pumpAndSettle();
    for (final step in ['University', 'Anglophone', 'Semester 1 Exam', 'M1']) {
      await tester.ensureVisible(find.text(step).first);
      await tester.tap(find.text(step).first);
      await tester.pumpAndSettle();
    }
    expect(repository.asked, (examType: 'Semester 1 Exam', track: 'M1'));
    expect(find.text('No subjects here yet'), findsOneWidget);
    expect(find.textContaining('no papers for M1 yet'), findsOneWidget);
  });
}
