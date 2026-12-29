import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:spekooh/data/repositories/papers_repository.dart';
import 'package:spekooh/models/exam_taxonomy.dart';
import 'package:spekooh/models/subject.dart';
import 'package:spekooh/screens/papers/papers_screen.dart';
import 'package:spekooh/widgets/icon_chip.dart';
import 'package:spekooh/widgets/search_input.dart';

import 'support/l10n_test_app.dart';

Subject _subject(String title, [String code = '']) =>
    Subject(key: title, title: title, code: code, tint: IconChipTint.blue, icon: LucideIcons.zap);

class _CountingRepository extends MockPapersRepository {
  _CountingRepository(this.subjects);

  final List<Subject> subjects;
  int requests = 0;

  @override
  Future<List<Subject>> getSubjects(ExamType examType, {String? track}) async {
    requests++;
    return subjects;
  }
}

Future<void> _openM1(WidgetTester tester) async {
  for (final step in ['University', 'Anglophone', 'Semester 1 Exam', 'M1']) {
    await tester.ensureVisible(find.text(step).first);
    await tester.tap(find.text(step).first);
    await tester.pumpAndSettle();
  }
}

void main() {
  const button = Key('subjectSearchButton');

  test('a subject matches on name or reference, ignoring case, accents and dashes', () {
    expect(_subject('Physics', '0580').matches('0580'), isTrue);
    expect(_subject('Physics', '0580').matches('PHYS'), isTrue);
    expect(_subject('Français').matches('francais'), isTrue);
    expect(_subject('Histoire-Géo').matches('histoire geo'), isTrue);
    expect(_subject('Intelligent system and machine learning').matches('machine intelligent'), isTrue);
    expect(_subject('Physics', '0580').matches('0581'), isFalse);
    expect(_subject('Physics').matches('  '), isTrue);
  });

  testWidgets('University M1: the button opens a search bar that finds by name or reference', (tester) async {
    final repository = _CountingRepository([_subject('Recommender System', 'CS501'), _subject('Prescriptive Analytics', 'CS502')]);
    final screen = GlobalKey<PapersScreenState>();
    await tester.pumpWidget(l10nTestApp(PapersScreen(key: screen, repository: repository)));
    await tester.pumpAndSettle();
    await _openM1(tester);

    // Only the button at first, no bar.
    expect(find.byKey(button), findsOneWidget);
    expect(find.byType(SearchInput), findsNothing);

    await tester.tap(find.byKey(button));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue, reason: 'ready to type at once');
    final before = repository.requests;

    await tester.enterText(find.byType(TextField), 'recom');
    await tester.pumpAndSettle();
    expect(find.text('Recommender System'), findsOneWidget);
    expect(find.text('Prescriptive Analytics'), findsNothing);

    await tester.enterText(find.byType(TextField), 'cs502');
    await tester.pumpAndSettle();
    expect(find.text('Prescriptive Analytics'), findsOneWidget);
    expect(find.text('Recommender System'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No subject at this level matches your search.'), findsOneWidget);
    expect(repository.requests, before, reason: 'typing must not ask the server again');

    // Phone back closes the search and stays on the level.
    expect(screen.currentState!.maybeStepBack(), isTrue);
    await tester.pumpAndSettle();
    expect(find.byType(SearchInput), findsNothing);
    expect(find.text('Recommender System'), findsOneWidget);

    // A found subject opens, and the search is closed on the way back.
    await tester.tap(find.byKey(button));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'recom');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Recommender System'));
    await tester.tap(find.text('Recommender System'));
    await tester.pumpAndSettle();
    expect(find.text('Semester 1 Exam · M1 · CS501'), findsOneWidget);
    screen.currentState!.maybeStepBack();
    await tester.pumpAndSettle();
    expect(find.byType(SearchInput), findsNothing);
    expect(find.text('Prescriptive Analytics'), findsOneWidget);
  });

  testWidgets('no search button on a level with no subjects', (tester) async {
    await tester.pumpWidget(l10nTestApp(PapersScreen(repository: _CountingRepository(const []))));
    await tester.pumpAndSettle();
    await _openM1(tester);
    expect(find.text('No subjects here yet'), findsOneWidget);
    expect(find.byKey(button), findsNothing);
  });
}
