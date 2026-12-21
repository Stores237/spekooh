import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:spekooh/data/achievement_definitions.dart';
import 'package:spekooh/data/auth_session.dart';
import 'package:spekooh/data/repositories/profile_repository.dart';
import 'package:spekooh/data/locale_controller.dart';
import 'package:spekooh/data/token_storage.dart';
import 'package:spekooh/models/achievement.dart';
import 'package:spekooh/models/spekooh_user.dart';
import 'package:spekooh/models/submission.dart';
import 'package:spekooh/screens/profile/profile_screen.dart';
import 'package:spekooh/sheets/achievements_sheet.dart';
import 'package:spekooh/theme/app_colors.dart';
import 'package:spekooh/shell/route_observers.dart';
import 'package:spekooh/widgets/pro_badge.dart';
import 'package:spekooh/widgets/spekooh_badge.dart';

import 'support/l10n_test_app.dart';

/// Real "Edit profile" (owner decision, 2026-08-28, adapting a reference
/// username/email/phone edit sheet) + real, honest badges computed from
/// counts already in [SpekoohUser] — replacing what was previously an
/// always-empty grid. See data/achievement_definitions.dart.
class _EditableProfileRepository implements ProfileRepository {
  _EditableProfileRepository(this._user);
  SpekoohUser _user;
  int updateCalls = 0;

  @override
  Future<SpekoohUser> getUser() async => _user;

  @override
  Future<List<Achievement>> getAchievements(SpekoohUser user) async => computeAchievements(user);

  @override
  Future<List<Submission>> getSubmissions() async => const [];

  @override
  Future<void> updateProfile({required String name, required String email, required String phoneNumber}) async {
    updateCalls++;
    _user = SpekoohUser(
      name: name,
      joinDate: _user.joinDate,
      submissionsCount: _user.submissionsCount,
      quizzesCount: _user.quizzesCount,
      redeemCode: _user.redeemCode,
      redeemCodeSubtitle: _user.redeemCodeSubtitle,
      referralCode: _user.referralCode,
      email: email,
      phoneNumber: phoneNumber,
    );
  }

  @override
  Never noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName} not used by profile-edit tests');
}

/// A real, published contribution's count previously stayed 0 on an
/// already-open Profile screen after popping back from a screen pushed on
/// top of it (e.g. Settings) — found from a live report, 2026-08-28.
/// [submissionsCount] is mutable to simulate "the admin published a paper
/// while the user was elsewhere in the app".
class _RefreshingProfileRepository implements ProfileRepository {
  int submissionsCount = 0;

  @override
  Future<SpekoohUser> getUser() async => SpekoohUser(
        name: 'Test User',
        joinDate: 'Joined Jul 2026',
        submissionsCount: submissionsCount,
        quizzesCount: 0,
        redeemCode: '',
        redeemCodeSubtitle: '',
      );

  @override
  Future<List<Achievement>> getAchievements(SpekoohUser user) async => computeAchievements(user);

  @override
  Future<List<Submission>> getSubmissions() async => const [];

  @override
  Never noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName} not used by the refresh test');
}

/// A real Review Team rejection verdict (owner decision, 2026-09-01) — a
/// rejected-but-not-yet-dismissed submission gets a real popup with the
/// actual reason on load, and dismissing it calls the real dismiss action.
class _RejectionProfileRepository implements ProfileRepository {
  List<Submission> submissions = const [];
  int dismissCallCount = 0;
  int? lastDismissedId;

  @override
  Future<SpekoohUser> getUser() async => const SpekoohUser(
        name: 'Test User',
        joinDate: 'Joined Jul 2026',
        submissionsCount: 1,
        quizzesCount: 0,
        redeemCode: '',
        redeemCodeSubtitle: '',
      );

  @override
  Future<List<Achievement>> getAchievements(SpekoohUser user) async => computeAchievements(user);

  @override
  Future<List<Submission>> getSubmissions() async => submissions;

  @override
  Future<void> dismissSubmission(int id) async {
    dismissCallCount++;
    lastDismissedId = id;
    submissions = [
      for (final s in submissions)
        if (s.id == id)
          Submission(
            id: s.id,
            title: s.title,
            status: s.status,
            rawStatus: s.rawStatus,
            tone: s.tone,
            date: s.date,
            rejectionReason: s.rejectionReason,
            dismissedByContributor: true,
          )
        else
          s,
    ];
  }

  @override
  Never noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName} not used by the rejection test');
}

void _fakeLoggedIn() {
  final session = AuthSession(storage: InMemoryTokenStorage());
  session.accessToken = 'fake-access-token';
  AuthSession.debugSetInstance(session);
}

const _user = SpekoohUser(
  name: 'Original Name',
  joinDate: 'Joined Jul 2026',
  submissionsCount: 24,
  quizzesCount: 4,
  redeemCode: '',
  redeemCodeSubtitle: '',
  email: 'original@example.com',
  phoneNumber: '670000001',
);

void main() {
  tearDown(() {
    AuthSession.debugSetInstance(AuthSession(storage: InMemoryTokenStorage()));
    // A test that switches to French must not leak that into the next one.
    LocaleController.debugSetInstance(LocaleController(storage: InMemoryTokenStorage()));
  });

  group('Badges — real, honest state (owner decision, 2026-08-28)', () {
    testWidgets('earned/locked reflects real submission and quiz counts, not fabricated data', (tester) async {
      _fakeLoggedIn();
      // 24 submissions clears Spark/Ember/Inferno (>=1/5/15); 4 quizzes
      // does not clear Scholar I (>=10).
      await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: _EditableProfileRepository(_user))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.text('All 4'));
      await tester.pumpAndSettle();

      // ProfileScreen (and its own small badges grid) stays in the tree
      // behind the modal sheet — scope every lookup to the sheet itself so
      // duplicate "Spark" etc. text underneath doesn't ambiguate finders.
      final sheet = find.byType(AchievementsSheet);
      expect(find.descendant(of: sheet, matching: find.text('Spark')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('Ember')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('Inferno')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('Scholar I')), findsOneWidget);
      // SpekoohBadge uppercases its label — assert the real rendered text.
      expect(find.descendant(of: sheet, matching: find.text('EARNED')), findsNWidgets(3)); // Spark, Ember, Inferno
      expect(find.descendant(of: sheet, matching: find.text('LOCKED')), findsNWidgets(1)); // Scholar I
    });
  });

  group('Badge icon colors (owner request, 2026-09-21)', () {
    // An earned flame used to be the same flat gold as a locked one -- only
    // its opacity differed. Now it's fire-colored by tier; locked stays grey.
    List<Color?> flameColors(WidgetTester tester) => tester
        .widgetList<Icon>(find.byIcon(LucideIcons.flame))
        .map((icon) => icon.color)
        .toList();

    testWidgets('earned flames are colored by tier on the profile card', (tester) async {
      _fakeLoggedIn();
      await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: _EditableProfileRepository(_user)))); // 24 submissions: all three earned
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(flameColors(tester), [AppColors.flameSpark, AppColors.flameEmber, AppColors.flameInferno]);
    });

    testWidgets('a flame that is not earned yet stays grey, not fire-colored', (tester) async {
      _fakeLoggedIn();
      final fewSubmissions = SpekoohUser(
        name: _user.name,
        joinDate: _user.joinDate,
        submissionsCount: 1, // clears Spark only
        quizzesCount: 0,
        redeemCode: '',
        redeemCodeSubtitle: '',
      );
      await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: _EditableProfileRepository(fewSubmissions))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(flameColors(tester), [AppColors.flameSpark, Achievement.lockedColor, Achievement.lockedColor]);
    });

    testWidgets('the All badges sheet colors earned flames too', (tester) async {
      _fakeLoggedIn();
      await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: _EditableProfileRepository(_user))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('All 4'));
      await tester.pumpAndSettle();

      final sheetFlames = tester.widgetList<Icon>(find.descendant(of: find.byType(AchievementsSheet), matching: find.byIcon(LucideIcons.flame)));
      expect(sheetFlames.map((i) => i.color), [AppColors.flameSpark, AppColors.flameEmber, AppColors.flameInferno]);
    });
  });

  group('Edit profile (owner decision, 2026-08-28) — adapting a reference username/email/phone sheet', () {
    testWidgets('pencil icon opens a real sheet pre-filled with the current name/email/phone', (tester) async {
      _fakeLoggedIn();
      await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: _EditableProfileRepository(_user))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.byIcon(LucideIcons.pencil));
      await tester.pumpAndSettle();

      expect(find.text('Edit profile'), findsOneWidget);
      // The profile card behind the sheet already shows "Original Name" —
      // 2 matches (card + pre-filled field) is the real, correct state.
      expect(find.text('Original Name'), findsNWidgets(2));
      expect(find.text('original@example.com'), findsOneWidget);
      expect(find.text('670000001'), findsOneWidget);
    });

    testWidgets('saving real changes updates the profile card immediately, without reopening the screen', (tester) async {
      _fakeLoggedIn();
      final repository = _EditableProfileRepository(_user);
      await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: repository)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.byIcon(LucideIcons.pencil));
      await tester.pumpAndSettle();

      final nameField = find.byType(TextField).at(0);
      await tester.enterText(nameField, 'New Name');
      await tester.tap(find.text('Save changes'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300)); // let the sheet's closing transition finish

      expect(repository.updateCalls, 1);
      expect(find.text('New Name'), findsOneWidget); // the card itself, refreshed
      expect(find.text('Original Name'), findsNothing);
    });

    testWidgets('changing the email shows a real re-verification notice, since it resets on the backend', (tester) async {
      _fakeLoggedIn();
      final repository = _EditableProfileRepository(_user);
      await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: repository)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.byIcon(LucideIcons.pencil));
      await tester.pumpAndSettle();

      final emailField = find.byType(TextField).at(1);
      await tester.enterText(emailField, 'brandnew@example.com');
      await tester.tap(find.text('Save changes'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300)); // let the sheet's closing transition finish

      expect(find.text('We sent a new verification code to your updated email.'), findsOneWidget);
    });

    testWidgets('saving without changing the email shows no re-verification notice', (tester) async {
      _fakeLoggedIn();
      final repository = _EditableProfileRepository(_user);
      await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: repository)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.byIcon(LucideIcons.pencil));
      await tester.pumpAndSettle();

      final phoneField = find.byType(TextField).at(2);
      await tester.enterText(phoneField, '670000009');
      await tester.tap(find.text('Save changes'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300)); // let the sheet's closing transition finish

      expect(repository.updateCalls, 1);
      expect(find.text('We sent a new verification code to your updated email.'), findsNothing);
    });

    testWidgets('cancel discards changes without saving', (tester) async {
      _fakeLoggedIn();
      final repository = _EditableProfileRepository(_user);
      await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: repository)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.byIcon(LucideIcons.pencil));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'Should Not Save');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(repository.updateCalls, 0);
      expect(find.text('Original Name'), findsOneWidget);
    });
  });

  testWidgets('Transaction history has its own row on Profile', (tester) async {
    _fakeLoggedIn();
    var opened = 0;
    await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: _EditableProfileRepository(_user), onOpenPayments: () => opened++)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Transaction history'));
    await tester.tap(find.text('Transaction history'));
    expect(opened, 1);
  });

  group('Real counts refresh on return (owner-reported bug, 2026-08-28)', () {
    testWidgets(
        'a real contribution published while the user was on Settings shows up as soon as they return, not stuck at 0',
        (tester) async {
      _fakeLoggedIn();
      final repository = _RefreshingProfileRepository();
      await tester.pumpWidget(l10nTestApp(
        Builder(
          builder: (context) => ProfileScreen(
            repository: repository,
            onOpenSettings: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Settings placeholder'))),
            ),
          ),
        ),
        navigatorObservers: [profileRouteObserver],
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('0 SUBMISSIONS'), findsOneWidget);

      // The admin publishes a real paper while the user has navigated away
      // to Settings — this is the exact real scenario reported: the
      // backend/data is correct, but the already-open Profile screen never
      // knew to refetch.
      repository.submissionsCount = 3;

      await tester.tap(find.byIcon(LucideIcons.settings));
      await tester.pumpAndSettle();
      expect(find.text('Settings placeholder'), findsOneWidget);

      Navigator.of(tester.element(find.text('Settings placeholder'))).pop();
      await tester.pumpAndSettle();

      expect(find.text('3 SUBMISSIONS'), findsOneWidget);
      expect(find.text('0 SUBMISSIONS'), findsNothing);
    });
  });

  group('Spekooh Pro promo (owner decision, 2026-08-28) — adapting a reference promo card', () {
    testWidgets('is a real, tappable entry to the paywall, not decorative', (tester) async {
      _fakeLoggedIn();
      var opened = false;
      await tester.pumpWidget(l10nTestApp(ProfileScreen(
        repository: _EditableProfileRepository(_user),
        onOpenPaywall: () => opened = true,
      )));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // The promo card sits below the fold on the test viewport — scroll it
      // into view first, same as a real device would let a user do.
      await tester.ensureVisible(find.text('Spekooh Pro'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spekooh Pro'));
      expect(opened, isTrue);
    });
  });

  group('Real Review Team rejection verdict (owner decision, 2026-09-01)', () {
    Submission rejectedSubmission({bool dismissed = false}) => Submission(
          id: 42,
          title: 'Physics, GCE A Level 2025',
          status: 'Not accepted',
          rawStatus: 'REJECTED',
          tone: SpekoohBadgeTone.dark,
          date: '2026-09-01',
          rejectionReason: 'Scan is unreadable in Section B — please resubmit a clearer photo.',
          dismissedByContributor: dismissed,
        );

    testWidgets('shows a real popup with the actual reason for a rejected, not-yet-seen submission', (tester) async {
      _fakeLoggedIn();
      final repository = _RejectionProfileRepository()..submissions = [rejectedSubmission()];

      await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: repository)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Submission not accepted'), findsOneWidget);
      expect(find.textContaining('Scan is unreadable in Section B'), findsOneWidget);
    });

    testWidgets('dismissing calls the real dismiss action and closes the popup', (tester) async {
      _fakeLoggedIn();
      final repository = _RejectionProfileRepository()..submissions = [rejectedSubmission()];

      await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: repository)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.text('Got it, dismiss'));
      await tester.pumpAndSettle();

      expect(repository.dismissCallCount, 1);
      expect(repository.lastDismissedId, 42);
      expect(find.text('Submission not accepted'), findsNothing);
    });

    testWidgets('an already-dismissed rejection never shows a popup', (tester) async {
      _fakeLoggedIn();
      final repository = _RejectionProfileRepository()..submissions = [rejectedSubmission(dismissed: true)];

      await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: repository)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Submission not accepted'), findsNothing);
    });

    // Owner request (2026-09-21): the submission status list only ever grew.
    Submission published(int id, String title) => Submission(
          id: id,
          title: title,
          status: 'Published',
          rawStatus: 'PUBLISHED',
          tone: SpekoohBadgeTone.green,
          date: '2026-08-01',
        );
    const inReview = Submission(
      id: 5,
      title: 'Biology, GCE O Level 2025',
      status: 'Under review',
      rawStatus: 'PENDING_REVIEW',
      tone: SpekoohBadgeTone.amber,
      date: '2026-09-10',
    );

    Future<_RejectionProfileRepository> pumpList(WidgetTester tester, List<Submission> items) async {
      _fakeLoggedIn();
      final repository = _RejectionProfileRepository()..submissions = items;
      await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: repository)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      return repository;
    }

    testWidgets('a published submission can be deleted; one still in review cannot', (tester) async {
      await pumpList(tester, [published(1, 'Chemistry, GCE O Level 2025'), inReview]);
      await tester.ensureVisible(find.text('Chemistry, GCE O Level 2025'));

      expect(find.byKey(const Key('deleteSubmission-1')), findsOneWidget);
      expect(find.byKey(const Key('deleteSubmission-5')), findsNothing);
    });

    testWidgets('deleting asks first, and cancelling keeps the row', (tester) async {
      final repository = await pumpList(tester, [published(1, 'Chemistry, GCE O Level 2025')]);
      await tester.ensureVisible(find.byKey(const Key('deleteSubmission-1')));
      await tester.tap(find.byKey(const Key('deleteSubmission-1')));
      await tester.pumpAndSettle();

      expect(find.text('Delete this submission?'), findsOneWidget);
      // The dialog says what "delete" really does, so nobody thinks they're
      // unpublishing a paper other students use.
      expect(find.textContaining('stays available to other students'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(repository.dismissCallCount, 0);
      expect(find.text('Chemistry, GCE O Level 2025'), findsOneWidget);
    });

    testWidgets('confirming deletes it from the list', (tester) async {
      final repository = await pumpList(tester, [published(1, 'Chemistry, GCE O Level 2025'), published(2, 'Physics, GCE A Level 2025')]);
      await tester.ensureVisible(find.byKey(const Key('deleteSubmission-1')));
      await tester.tap(find.byKey(const Key('deleteSubmission-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(repository.lastDismissedId, 1);
      expect(find.text('Chemistry, GCE O Level 2025'), findsNothing);
      expect(find.text('Physics, GCE A Level 2025'), findsOneWidget);
    });

    testWidgets('a real published submission never triggers a rejection popup', (tester) async {
      _fakeLoggedIn();
      final repository = _RejectionProfileRepository()
        ..submissions = [
          const Submission(
            id: 1,
            title: 'Chemistry, GCE O Level 2025',
            status: 'Published',
            rawStatus: 'PUBLISHED',
            tone: SpekoohBadgeTone.green,
            date: '2026-08-01',
          ),
        ];

      await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: repository)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Submission not accepted'), findsNothing);
    });
  });

  group('Avatar circle always shows something honest (owner-reported, 2026-09-02)', () {
    // Real bug: a real network avatar_url that's slow to load (staging's
    // free-tier cold start, see RENDER_STAGING.md — up to ~60s) rendered
    // neither the real photo nor the initial-letter placeholder while
    // still loading — Image.network draws nothing at all until a frame
    // decodes, and only errorBuilder covered the *failure* case, leaving a
    // real gap mid-load where nothing meaningful showed. Fixed via
    // loadingBuilder falling back to the same letter errorBuilder already
    // used. Not independently reproducible here: this test's fake network
    // call fails near-instantly with no real HTTP stack behind it, so both
    // the old (errorBuilder-only) and new (loadingBuilder+errorBuilder)
    // code converge on the same visible result — this asserts that
    // convergence point stays correct, not the loading-gap fix in
    // isolation, which needs a real slow network to observe.
    testWidgets('a set avatar that fails to load still shows the initial letter, never a blank circle', (tester) async {
      _fakeLoggedIn();
      final repository = _EditableProfileRepository(
        const SpekoohUser(
          name: 'Lucien',
          joinDate: 'Joined Aug 2026',
          submissionsCount: 0,
          quizzesCount: 0,
          redeemCode: '',
          redeemCodeSubtitle: '',
          avatarUrl: 'https://example.com/avatar.jpg',
        ),
      );

      await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: repository)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // No real HTTP client in a widget test — the fetch never succeeds,
      // so this is exactly the "still loading" / "ultimately failed" state
      // real users hit against a slow or broken avatar URL. Either way,
      // the real fix is the same: show the letter, not nothing.
      expect(find.text('L'), findsOneWidget);
    });
  });

  group('Spekooh Pro badge (beta feedback)', () {
    const proUser = SpekoohUser(
      name: 'Lucien',
      joinDate: 'Joined Aug 2026',
      submissionsCount: 3,
      quizzesCount: 2,
      xpBalance: 480,
      redeemCode: '',
      redeemCodeSubtitle: '',
      isPlusSubscriber: true,
    );
    final freeUser = SpekoohUser(
      name: 'Lucien',
      joinDate: 'Joined Aug 2026',
      submissionsCount: 3,
      quizzesCount: 2,
      xpBalance: 480,
      redeemCode: '',
      redeemCodeSubtitle: '',
    );

    Future<void> pumpProfile(WidgetTester tester, SpekoohUser user) async {
      _fakeLoggedIn();
      await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: _EditableProfileRepository(user), onOpenPaywall: () {})));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('a Pro member gets the PRO badge next to their name', (tester) async {
      await pumpProfile(tester, proUser);

      expect(find.byType(ProBadge), findsOneWidget);
      expect(find.text('PRO'), findsOneWidget);
      expect(find.bySemanticsLabel('Spekooh Pro member'), findsOneWidget);
    });

    testWidgets('a non-Pro user gets no badge', (tester) async {
      await pumpProfile(tester, freeUser);

      expect(find.byType(ProBadge), findsNothing);
    });

    testWidgets('the "Get Pro" upsell row is hidden for a Pro member', (tester) async {
      await pumpProfile(tester, proUser);

      expect(find.text('Unlimited paper views · no ads', skipOffstage: false), findsNothing);
    });

    testWidgets('the "Get Pro" upsell row is still shown to everyone else', (tester) async {
      await pumpProfile(tester, freeUser);

      expect(find.text('Unlimited paper views · no ads', skipOffstage: false), findsOneWidget);
    });
  });

  group('One Points balance (credits and XP merged, 2026-09-28)', () {
    const user = SpekoohUser(
      name: 'Lucien',
      joinDate: 'Joined Aug 2026',
      submissionsCount: 3,
      quizzesCount: 2,
      xpBalance: 480,
      redeemCode: '',
      redeemCodeSubtitle: '',
    );

    Future<void> pumpProfile(WidgetTester tester) async {
      _fakeLoggedIn();
      await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: _EditableProfileRepository(user))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('Profile shows the one balance as points, with how to earn and spend it', (tester) async {
      await pumpProfile(tester);

      expect(find.text('YOUR POINTS'), findsOneWidget);
      expect(find.textContaining('480 pts', findRichText: true), findsOneWidget); // drawn as a rich-text span
      expect(find.text('Earn points from quizzes, verified papers and referrals. 500 points = +1 offline slot for 3 days.'), findsOneWidget);
    });

    testWidgets('nothing on Profile still talks about credits or XP as a separate balance', (tester) async {
      await pumpProfile(tester);

      expect(find.textContaining('CREDIT'), findsNothing);
      expect(find.textContaining('credit balance'), findsNothing);
      expect(find.textContaining(' XP', skipOffstage: false), findsNothing);
    });

    testWidgets('the points label and hint are translated', (tester) async {
      LocaleController.debugSetInstance(LocaleController(storage: InMemoryTokenStorage()));
      await LocaleController.instance.setLocale('fr');
      await pumpProfile(tester);

      expect(find.text('VOS POINTS'), findsOneWidget);
      expect(find.textContaining('500 points = +1 place hors ligne'), findsOneWidget);
    });
  });

  group('Automatic discount code on Profile (2026-09-28)', () {
    SpekoohUser userWithCode({DateTime? expiresAt, String code = 'ABC123XYZ0'}) => SpekoohUser(
          name: 'Lucien',
          joinDate: 'Joined Aug 2026',
          submissionsCount: 3,
          quizzesCount: 2,
          redeemCode: code,
          redeemCodeSubtitle: '10% off your next marking guide unlock',
          redeemCodeExpiresAt: expiresAt,
        );

    Future<void> pumpProfile(WidgetTester tester, SpekoohUser user) async {
      _fakeLoggedIn();
      await tester.pumpWidget(l10nTestApp(ProfileScreen(repository: _EditableProfileRepository(user))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('shows the one code with its discount and how long it lasts', (tester) async {
      await pumpProfile(tester, userWithCode(expiresAt: DateTime.now().add(const Duration(days: 12, hours: 2))));

      expect(find.text('Redeem code ready'), findsOneWidget);
      expect(find.text('ABC123XYZ0'), findsOneWidget);
      expect(find.text('10% off your next marking guide unlock'), findsOneWidget);
      expect(find.text('Expires in 12 days'), findsOneWidget);
    });

    testWidgets('says so plainly when the code runs out today or tomorrow', (tester) async {
      await pumpProfile(tester, userWithCode(expiresAt: DateTime.now().add(const Duration(hours: 5))));
      expect(find.text('Expires today'), findsOneWidget);
    });

    testWidgets('a code with no known expiry shows no expiry line rather than a made-up one', (tester) async {
      await pumpProfile(tester, userWithCode());

      expect(find.text('ABC123XYZ0'), findsOneWidget);
      expect(find.textContaining('Expires'), findsNothing);
    });

    testWidgets('without a code, it explains the code arrives automatically, not on request', (tester) async {
      await pumpProfile(tester, _user);

      expect(find.text('No active redeem code'), findsOneWidget);
      expect(find.text("You'll get one automatically once a paper of yours is verified and published."), findsOneWidget);
    });

    testWidgets('the expiry line and hint are translated', (tester) async {
      LocaleController.debugSetInstance(LocaleController(storage: InMemoryTokenStorage()));
      await LocaleController.instance.setLocale('fr');
      await pumpProfile(tester, userWithCode(expiresAt: DateTime.now().add(const Duration(days: 12, hours: 2))));

      expect(find.text('Expire dans 12 jours'), findsOneWidget);
    });
  });
}
