import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spekooh/ads/rewarded_ad_controller.dart';
import 'package:spekooh/data/auth_session.dart';
import 'package:spekooh/data/locale_controller.dart';
import 'package:spekooh/data/offline_file_store.dart';
import 'package:spekooh/data/offline_papers_store.dart';
import 'package:spekooh/data/repositories/papers_repository.dart';
import 'package:spekooh/data/repositories/profile_repository.dart';
import 'package:spekooh/data/token_storage.dart';
import 'package:spekooh/models/mobile_money.dart';
import 'package:spekooh/models/paper_entry.dart';
import 'package:spekooh/screens/papers/chat_screen.dart';
import 'package:spekooh/screens/papers/paper_detail_screen.dart';
import 'package:spekooh/screens/papers/report_viewer_screen.dart';
import 'package:spekooh/sheets/auth_sheet.dart';

import 'support/l10n_test_app.dart';

final _entry = PaperEntry(
  id: 1,
  year: 2025,
  system: null,
  track: '',
  status: 'PUBLISHED',
  fileUrl: null,
  createdAt: DateTime(2025, 1, 1),
  subjectTitle: 'Mathematics',
  examTypeName: 'GCE O Level',
);

/// Always reports the daily free-view limit as already hit, so the paywall
/// banner (and "Watch ad" button) render on first build without needing to
/// burn through the real 3-views/day flow.
class _PaywalledPapersRepository implements PapersRepository {
  int adWatchCalls = 0;
  bool grantView = false;

  @override
  Future<PaperEntry> getPaperDetail(int paperId) async => _entry;

  @override
  Future<void> recordView(int paperId) async {
    if (!grantView) {
      throw const PaywallException();
    }
  }

  @override
  Future<void> recordAdWatch() async {
    adWatchCalls++;
    grantView = true; // mirrors the backend: next recordView succeeds.
  }

  List<({int paperId, String reason, String details})> reportCalls = [];
  bool throwAlreadyReported = false;

  @override
  Future<void> reportPaper(int paperId, {required String reason, String details = ''}) async {
    if (throwAlreadyReported) throw const AlreadyReportedException();
    reportCalls.add((paperId: paperId, reason: reason, details: details));
  }

  @override
  Never noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName} not used by PaperDetailScreen tests');
}

/// Same paywalled-view shape as [_PaywalledPapersRepository] above, but
/// with a real fileUrl on the resolved detail — needed to reach the "Open
/// scanned paper" button's own gating at all ([_entry] above has none, so
/// exercises a "no file yet" state instead).
class _PaywalledWithFileRepository implements PapersRepository {
  _PaywalledWithFileRepository({this.categoryKey});
  final String? categoryKey;

  @override
  Future<PaperEntry> getPaperDetail(int paperId) async => PaperEntry(
        id: paperId,
        year: 2025,
        system: null,
        track: '',
        status: 'PUBLISHED',
        fileUrl: 'https://cdn.example.com/blocked-paper.pdf',
        createdAt: DateTime(2025, 1, 1),
        subjectTitle: 'Mathematics',
        examTypeName: 'GCE O Level',
        categoryKey: categoryKey,
      );

  @override
  Future<void> recordView(int paperId) async => throw const PaywallException();

  @override
  Never noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName} not used by view-limit-lock tests');
}

/// Returns whichever [PaperEntry] it's given from getPaperDetail — the
/// save-offline UI reads `fileUrl` off the resolved detail, not the
/// synchronous paperEntry the screen opens with, so tests exercising it
/// need a real (non-null) fileUrl to come back from the async call.
class _FileBackedPapersRepository implements PapersRepository {
  _FileBackedPapersRepository(this.entry);
  final PaperEntry entry;

  @override
  Future<PaperEntry> getPaperDetail(int paperId) async => entry;

  @override
  Future<void> recordView(int paperId) async {}

  @override
  Never noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName} not used by save-offline tests');
}

/// getPaperDetail returns [gated] until [unlockPaper] is actually called,
/// then [unlocked] — mirrors the backend really flipping requires_unlock/
/// is_unlocked once a real PaperUnlock exists, to catch a screen that
/// never re-fetches after a successful payment.
class _UnlockableReportRepository implements PapersRepository {
  _UnlockableReportRepository({required this.gated, required this.unlocked});
  final PaperEntry gated;
  final PaperEntry unlocked;
  bool paid = false;
  int unlockCalls = 0;

  @override
  Future<PaperEntry> getPaperDetail(int paperId) async => paid ? unlocked : gated;

  @override
  Future<void> recordView(int paperId) async {}

  @override
  Future<UnlockResult> unlockPaper(int paperId, {required String phoneNumber, String? redeemCode, MobileMoneyOperator? operator}) async {
    unlockCalls++;
    paid = true;
    return const UnlockResult.unlocked(500);
  }

  @override
  Never noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName} not used by unlock-refresh tests');
}

class _RecordingNavigatorObserver extends NavigatorObserver {
  Route<dynamic>? lastPushed;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    lastPushed = route;
  }
}

class _FakeRewardedAdController implements RewardedAdController {
  _FakeRewardedAdController({required this.grantsReward});
  final bool grantsReward;
  int showAdCalls = 0;

  @override
  Future<bool> showAd() async {
    showAdCalls++;
    return grantsReward;
  }
}

Future<void> _pump(WidgetTester tester, PapersRepository repository, RewardedAdController adController) async {
  await tester.pumpWidget(l10nTestApp(
    PaperDetailScreen(paperEntry: _entry, repository: repository, adController: adController),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  tearDown(() {
    LocaleController.debugSetInstance(LocaleController(storage: InMemoryTokenStorage()));
    OfflinePapersStore.debugSetInstance(OfflinePapersStore());
    AuthSession.debugSetInstance(AuthSession(storage: InMemoryTokenStorage()));
  });

  testWidgets('paywalled paper shows the banner and a real "Watch ad" button', (tester) async {
    final repository = _PaywalledPapersRepository();
    await _pump(tester, repository, _FakeRewardedAdController(grantsReward: true));

    expect(find.textContaining('Daily free view limit reached'), findsOneWidget);
    expect(find.text('Watch ad for +1 view'), findsOneWidget);
  });

  testWidgets('watching the ad to completion records the watch and clears the paywall', (tester) async {
    final repository = _PaywalledPapersRepository();
    final adController = _FakeRewardedAdController(grantsReward: true);
    await _pump(tester, repository, adController);

    await tester.tap(find.text('Watch ad for +1 view'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(adController.showAdCalls, 1);
    expect(repository.adWatchCalls, 1);
    expect(find.textContaining('Daily free view limit reached'), findsNothing);
    expect(find.text('Watch ad for +1 view'), findsNothing);
  });

  testWidgets('closing the ad early grants nothing and leaves the paywall in place', (tester) async {
    final repository = _PaywalledPapersRepository();
    final adController = _FakeRewardedAdController(grantsReward: false);
    await _pump(tester, repository, adController);

    await tester.tap(find.text('Watch ad for +1 view'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(adController.showAdCalls, 1);
    expect(repository.adWatchCalls, 0);
    expect(find.textContaining('Daily free view limit reached'), findsOneWidget);
    expect(find.text('Ad not completed. No view granted.'), findsOneWidget);
  });

  group('the daily view limit actually blocks opening the file, not just a banner', () {
    // Owner-reported (2026-09-12): the restrict-viewing function had to be
    // "clearly applied" once the limit is reached — found live that the
    // "Open scanned paper" button rendered completely independent of
    // _viewBlocked, so a student past their daily limit could still open
    // the full file anyway; only a banner further down the screen (not
    // gating anything) told them they'd hit it.
    testWidgets('a blocked exam paper shows the locked state instead of a working Open button', (tester) async {
      final repository = _PaywalledWithFileRepository();
      await tester.pumpWidget(l10nTestApp(
        PaperDetailScreen(paperEntry: _entry, repository: repository, adController: _FakeRewardedAdController(grantsReward: true)),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Open scanned paper'), findsNothing);
      expect(find.text('Daily view limit reached'), findsOneWidget);
      // The real unblock action still lives in the banner further down —
      // this locked card isn't a dead end.
      expect(find.text('Watch ad for +1 view'), findsOneWidget);
    });

    testWidgets('a blocked report is never shown the exam-paper locked state — reports aren\'t subject to this limit at all', (tester) async {
      final repository = _PaywalledWithFileRepository(categoryKey: 'reports');
      await tester.pumpWidget(l10nTestApp(
        PaperDetailScreen(paperEntry: _entry, repository: repository, adController: _FakeRewardedAdController(grantsReward: true)),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // The real button still renders — a report's own view isn't gated
      // by _viewBlocked, per apps.papers.services.record_paper_view.
      expect(find.text('View'), findsOneWidget);
      expect(find.text('Daily view limit reached'), findsNothing);
    });
  });

  testWidgets('reporting a paper picks a reason and submits it for real', (tester) async {
    final repository = _PaywalledPapersRepository();
    await _pump(tester, repository, _FakeRewardedAdController(grantsReward: true));

    await tester.tap(find.byTooltip('Report an issue with this paper'));
    await tester.pumpAndSettle();

    expect(find.text('Report an issue'), findsOneWidget);
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();

    expect(repository.reportCalls, hasLength(1));
    expect(repository.reportCalls.single.paperId, 1);
    expect(repository.reportCalls.single.reason, 'WRONG_ANSWERS');
    expect(find.text('Thanks! The Review Team has been notified.'), findsOneWidget);
  });

  testWidgets('cancelling the report dialog sends nothing', (tester) async {
    final repository = _PaywalledPapersRepository();
    await _pump(tester, repository, _FakeRewardedAdController(grantsReward: true));

    await tester.tap(find.byTooltip('Report an issue with this paper'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(repository.reportCalls, isEmpty);
  });

  testWidgets('reporting the same paper twice surfaces the already-reported message', (tester) async {
    final repository = _PaywalledPapersRepository()..throwAlreadyReported = true;
    await _pump(tester, repository, _FakeRewardedAdController(grantsReward: true));

    await tester.tap(find.byTooltip('Report an issue with this paper'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();

    expect(find.text("You've already reported this paper."), findsOneWidget);
  });

  testWidgets('PaperDetailScreen renders in French once that locale is active', (tester) async {
    LocaleController.debugSetInstance(LocaleController(storage: InMemoryTokenStorage()));
    await LocaleController.instance.setLocale('fr');
    final repository = _PaywalledPapersRepository();
    await _pump(tester, repository, _FakeRewardedAdController(grantsReward: true));

    expect(find.text('Corrigé'), findsOneWidget);
    expect(find.text('Marking guide'), findsNothing);
    await tester.tap(find.byTooltip('Signaler un problème avec cette épreuve'));
    await tester.pumpAndSettle();
    expect(find.text('Signaler un problème'), findsOneWidget);
  });

  group('chat entry point', () {
    testWidgets('a logged-in user tapping "Ask AI" goes straight to ChatScreen', (tester) async {
      AuthSession.debugSetInstance(AuthSession(storage: InMemoryTokenStorage())..accessToken = 'fake-access-token');
      final repository = _PaywalledPapersRepository();
      await _pump(tester, repository, _FakeRewardedAdController(grantsReward: true));

      await tester.tap(find.text('Ask AI about this paper'));
      await tester.pumpAndSettle();

      expect(find.byType(ChatScreen), findsOneWidget);
      expect(find.byType(AuthSheet), findsNothing);
    });

    testWidgets('a guest tapping "Ask AI" sees the real login sheet first, not ChatScreen', (tester) async {
      AuthSession.debugSetInstance(AuthSession(storage: InMemoryTokenStorage()));
      final repository = _PaywalledPapersRepository();
      await _pump(tester, repository, _FakeRewardedAdController(grantsReward: true));

      await tester.tap(find.text('Ask AI about this paper'));
      await tester.pumpAndSettle();

      expect(find.byType(AuthSheet), findsOneWidget);
      expect(find.byType(ChatScreen), findsNothing);
    });

    testWidgets('a gated PhD/Masters report never offers chat at all', (tester) async {
      final gatedEntry = PaperEntry(
        id: 3,
        year: 2025,
        system: null,
        track: '',
        status: 'PUBLISHED',
        fileUrl: 'https://files.example.com/thesis.pdf',
        createdAt: DateTime(2025, 1, 1),
        categoryKey: 'reports',
        requiresUnlock: true,
      );
      final repository = _FileBackedPapersRepository(gatedEntry);
      await tester.pumpWidget(l10nTestApp(PaperDetailScreen(paperEntry: gatedEntry, repository: repository)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Ask AI about this paper'), findsNothing);
    });
  });

  group('save offline', () {
    final entryWithFile = PaperEntry(
      id: 2,
      year: 2024,
      system: null,
      track: '',
      status: 'PUBLISHED',
      fileUrl: 'https://cdn.example.com/paper2.pdf',
      createdAt: DateTime(2024, 1, 1),
      subjectTitle: 'Biology',
      examTypeName: 'GCE O Level',
    );

    Future<void> pumpWithFile(WidgetTester tester) async {
      // Saving offline now requires a real account (owner decision,
      // 2026-09-06) — logged in here so these tests exercise the actual
      // save, not the login gate; that gate has its own dedicated test.
      AuthSession.debugSetInstance(AuthSession(storage: InMemoryTokenStorage())..accessToken = 'fake-access-token');
      await tester.pumpWidget(l10nTestApp(
        PaperDetailScreen(
          paperEntry: entryWithFile,
          repository: _FileBackedPapersRepository(entryWithFile),
          adController: _FakeRewardedAdController(grantsReward: true),
          profileRepository: MockProfileRepository(),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('shows "Save offline" once a scanned file exists, saves for real on tap', (tester) async {
      OfflinePapersStore.debugSetInstance(OfflinePapersStore(fileStore: InMemoryOfflineFileStore(), download: (url) async => [1, 2, 3]));
      await pumpWithFile(tester);

      expect(find.text('Save offline'), findsOneWidget);
      expect(find.text('Saved offline'), findsNothing);
      // The report cover art is reports-only — an exam paper's file preview
      // never gets one, branded or otherwise.
      expect(find.byType(Image), findsNothing);

      await tester.tap(find.text('Save offline'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Saved offline'), findsOneWidget);
      expect(find.text('Save offline'), findsNothing);
      expect(OfflinePapersStore.instance.isSaved(2), isTrue);
    });

    testWidgets('tapping again removes it from offline storage', (tester) async {
      OfflinePapersStore.debugSetInstance(OfflinePapersStore(fileStore: InMemoryOfflineFileStore(), download: (url) async => [1, 2, 3]));
      await pumpWithFile(tester);

      await tester.tap(find.text('Save offline'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Saved offline'), findsOneWidget);

      await tester.tap(find.text('Saved offline'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Save offline'), findsOneWidget);
      expect(OfflinePapersStore.instance.isSaved(2), isFalse);
    });

    testWidgets('a failed download surfaces a real error, not a silent "saved" state', (tester) async {
      OfflinePapersStore.debugSetInstance(OfflinePapersStore(fileStore: InMemoryOfflineFileStore(), download: (url) async => throw Exception('offline')));
      await pumpWithFile(tester);

      await tester.tap(find.text('Save offline'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Save offline'), findsOneWidget);
      expect(find.textContaining('Could not save for offline'), findsOneWidget);
      expect(OfflinePapersStore.instance.isSaved(2), isFalse);
    });

    testWidgets('a guest tapping "Save offline" sees the real login sheet first, saves nothing', (tester) async {
      AuthSession.debugSetInstance(AuthSession(storage: InMemoryTokenStorage()));
      OfflinePapersStore.debugSetInstance(OfflinePapersStore(fileStore: InMemoryOfflineFileStore(), download: (url) async => [1, 2, 3]));
      await tester.pumpWidget(l10nTestApp(
        PaperDetailScreen(
          paperEntry: entryWithFile,
          repository: _FileBackedPapersRepository(entryWithFile),
          adController: _FakeRewardedAdController(grantsReward: true),
          profileRepository: MockProfileRepository(),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.text('Save offline'));
      await tester.pumpAndSettle();

      expect(find.byType(AuthSheet), findsOneWidget);
      expect(OfflinePapersStore.instance.isSaved(2), isFalse);
    });
  });

  group('academic report access control', () {
    Future<void> pumpReport(WidgetTester tester, PaperEntry entry) async {
      // Save offline (used by one test in this group) now requires a real
      // account — logged in here so it isn't accidentally blocked by the
      // login gate; unaffected by every other assertion in this group.
      AuthSession.debugSetInstance(AuthSession(storage: InMemoryTokenStorage())..accessToken = 'fake-access-token');
      OfflinePapersStore.debugSetInstance(OfflinePapersStore(fileStore: InMemoryOfflineFileStore(), download: (url) async => [1, 2, 3]));
      await tester.pumpWidget(l10nTestApp(
        PaperDetailScreen(
          paperEntry: entry,
          repository: _FileBackedPapersRepository(entry),
          adController: _FakeRewardedAdController(grantsReward: true),
          profileRepository: MockProfileRepository(),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('a gated PhD/Master\'s report shows the locked message, not the file', (tester) async {
      final gated = PaperEntry(
        id: 3,
        year: 2024,
        system: null,
        track: '',
        status: 'PUBLISHED',
        fileUrl: null, // withheld server-side
        createdAt: DateTime(2024, 1, 1),
        examTypeName: 'PhD Thesis (Thèse)',
        categoryKey: 'reports',
        requiresUnlock: true,
      );
      await pumpReport(tester, gated);

      expect(find.text('This report requires unlocking'), findsOneWidget);
      expect(find.textContaining('PhD and Master\'s theses require payment'), findsOneWidget);
      expect(find.text('View'), findsNothing);
      expect(find.text('Save offline'), findsNothing);

      // The branded cover shows even while locked — it's the report's
      // visual identity, not part of the gated file content.
      final cover = tester.widget<Image>(find.byType(Image));
      expect((cover.image as AssetImage).assetName, 'assets/report_covers/phd_thesis.jpg');
    });

    testWidgets('a free-tier report shows View and pushes the real in-app viewer', (tester) async {
      final free = PaperEntry(
        id: 4,
        year: 2024,
        system: null,
        track: '',
        status: 'PUBLISHED',
        fileUrl: 'https://cdn.example.com/report4.pdf',
        createdAt: DateTime(2024, 1, 1),
        examTypeName: 'Internship Report',
        categoryKey: 'reports',
        requiresUnlock: false,
        isUnlocked: false, // free to view, not yet paid to download
      );
      // A recording NavigatorObserver, not tester.pump()ing all the way —
      // ReportViewerScreen's PdfControllerPinch needs a real platform's pdf
      // plugin to actually render, which a plain widget test doesn't have.
      // What's under test here is the navigation itself: tapping "View"
      // pushes the real viewer with the real fileUrl, not whether pdfx can
      // render in this environment (that's a manual/device concern).
      final observer = _RecordingNavigatorObserver();
      OfflinePapersStore.debugSetInstance(OfflinePapersStore(fileStore: InMemoryOfflineFileStore(), download: (url) async => [1, 2, 3]));
      await tester.pumpWidget(l10nTestApp(
        PaperDetailScreen(paperEntry: free, repository: _FileBackedPapersRepository(free), adController: _FakeRewardedAdController(grantsReward: true)),
        navigatorObservers: [observer],
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('View'), findsOneWidget);
      expect(find.text('Open scanned paper'), findsNothing);
      // Not download-unlocked yet — the actionable Save-offline row is
      // replaced by a hint, not silently allowed.
      expect(find.text('Save offline'), findsNothing);
      expect(find.textContaining('Unlock below to save a copy'), findsOneWidget);

      final cover = tester.widget<Image>(find.byType(Image));
      expect((cover.image as AssetImage).assetName, 'assets/report_covers/internship_report.jpg');

      await tester.tap(find.text('View'));
      final pushed = observer.lastPushed;
      expect(pushed, isA<MaterialPageRoute>());
      final builtWidget = (pushed as MaterialPageRoute).builder(tester.element(find.byType(PaperDetailScreen)));
      expect(builtWidget, isA<ReportViewerScreen>());
      expect((builtWidget as ReportViewerScreen).fileUrl, 'https://cdn.example.com/report4.pdf');
    });

    testWidgets('once download-unlocked, Save offline works normally for a report', (tester) async {
      final unlocked = PaperEntry(
        id: 5,
        year: 2024,
        system: null,
        track: '',
        status: 'PUBLISHED',
        fileUrl: 'https://cdn.example.com/report5.pdf',
        createdAt: DateTime(2024, 1, 1),
        examTypeName: 'Internship Report',
        categoryKey: 'reports',
        requiresUnlock: false,
        isUnlocked: true,
      );
      await pumpReport(tester, unlocked);

      expect(find.text('Save offline'), findsOneWidget);
      expect(find.textContaining('Unlock below to save a copy'), findsNothing);

      await tester.tap(find.text('Save offline'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Saved offline'), findsOneWidget);
      expect(OfflinePapersStore.instance.isSaved(5), isTrue);
    });

    testWidgets('paying to unlock a gated report grants access immediately, without reopening the screen', (tester) async {
      // Regression: _unlock() used to only set _unlockedAmount and never
      // refetch _detail, so requiresUnlock/isUnlocked stayed at their
      // pre-payment values — a just-paid gated report kept showing the
      // locked message until the user left and came back.
      final gated = PaperEntry(
        id: 6,
        year: 2024,
        system: null,
        track: '',
        status: 'PUBLISHED',
        fileUrl: null,
        createdAt: DateTime(2024, 1, 1),
        examTypeName: 'PhD Thesis (Thèse)',
        categoryKey: 'reports',
        requiresUnlock: true,
      );
      final unlockedAfterPayment = PaperEntry(
        id: 6,
        year: 2024,
        system: null,
        track: '',
        status: 'PUBLISHED',
        fileUrl: 'https://cdn.example.com/report6.pdf',
        createdAt: DateTime(2024, 1, 1),
        examTypeName: 'PhD Thesis (Thèse)',
        categoryKey: 'reports',
        requiresUnlock: false,
        isUnlocked: true,
      );
      final repository = _UnlockableReportRepository(gated: gated, unlocked: unlockedAfterPayment);
      OfflinePapersStore.debugSetInstance(OfflinePapersStore(fileStore: InMemoryOfflineFileStore(), download: (url) async => [1, 2, 3]));
      await tester.pumpWidget(l10nTestApp(
        PaperDetailScreen(paperEntry: gated, repository: repository, adController: _FakeRewardedAdController(grantsReward: true)),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('This report requires unlocking'), findsOneWidget);
      expect(find.text('View'), findsNothing);

      // A real MTN MoMo/Orange Money number is required before Unlock will
      // actually charge anything (owner-reported, 2026-09-11 — this used
      // to send a fake '000000000' with no field asking for a real one).
      await tester.enterText(find.byType(TextField).first, '670123456');
      await tester.ensureVisible(find.text('Unlock: 500 FCFA')); // the payments notice above pushes it below the fold
      await tester.tap(find.text('Unlock: 500 FCFA'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(repository.unlockCalls, 1);
      expect(find.text('This report requires unlocking'), findsNothing);
      expect(find.text('View'), findsOneWidget);
    });

    testWidgets('tapping Unlock with no phone number entered shows a real error instead of charging a fake one', (tester) async {
      final gated = PaperEntry(
        id: 6,
        year: 2024,
        system: null,
        track: '',
        status: 'PUBLISHED',
        fileUrl: null,
        createdAt: DateTime(2024, 1, 1),
        examTypeName: 'PhD Thesis (Thèse)',
        categoryKey: 'reports',
        requiresUnlock: true,
      );
      final repository = _UnlockableReportRepository(gated: gated, unlocked: gated);
      OfflinePapersStore.debugSetInstance(OfflinePapersStore(fileStore: InMemoryOfflineFileStore(), download: (url) async => [1, 2, 3]));
      await tester.pumpWidget(l10nTestApp(
        PaperDetailScreen(paperEntry: gated, repository: repository, adController: _FakeRewardedAdController(grantsReward: true)),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.ensureVisible(find.text('Unlock: 500 FCFA')); // the payments notice above pushes it below the fold
      await tester.tap(find.text('Unlock: 500 FCFA'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(repository.unlockCalls, 0);
      expect(find.text('Enter your MTN MoMo or Orange Money number.'), findsOneWidget);
    });
  });

  testWidgets('a report with no subject shows its exam type once, not duplicated', (tester) async {
    // Regression: reports have no Subject taxonomy, so subjectTitle is null
    // — the title builder used to fall back to examTypeName for BOTH halves,
    // rendering "Internship Report — Internship Report 2022".
    final report = PaperEntry(
      id: 7,
      year: 2022,
      system: null,
      track: '',
      status: 'PUBLISHED',
      fileUrl: null,
      createdAt: DateTime(2022, 1, 1),
      examTypeName: 'Internship Report',
      categoryKey: 'reports',
    );
    await tester.pumpWidget(l10nTestApp(
      PaperDetailScreen(paperEntry: report, repository: _FileBackedPapersRepository(report), adController: _FakeRewardedAdController(grantsReward: false)),
    ));
    await tester.pump();

    expect(find.text('Internship Report 2022'), findsOneWidget);
    expect(find.textContaining('Internship Report —'), findsNothing);
    // Regression: reports have no MCQ questions at all — the marking-guide
    // disclaimer banner only makes sense for exam papers.
    expect(find.textContaining('MCQ'), findsNothing);
  });

  testWidgets('an exam paper shows the MCQ marking disclaimer', (tester) async {
    await tester.pumpWidget(l10nTestApp(
      PaperDetailScreen(paperEntry: _entry, repository: _FileBackedPapersRepository(_entry), adController: _FakeRewardedAdController(grantsReward: false)),
    ));
    await tester.pump();

    expect(find.textContaining('marked in-house'), findsOneWidget);
  });

  group('marking guide availability — a published exam paper no longer waits on the instructor pipeline', () {
    testWidgets('with no real guide yet, shows an honest message instead of an unlock button', (tester) async {
      // _entry defaults hasMarkingGuide to false, same as a real paper
      // published before its instructor guide exists.
      await tester.pumpWidget(l10nTestApp(
        PaperDetailScreen(paperEntry: _entry, repository: _FileBackedPapersRepository(_entry), adController: _FakeRewardedAdController(grantsReward: false)),
      ));
      await tester.pump();

      expect(find.text('Marking guide not yet available'), findsNothing); // that's the list-row copy, not this screen's
      expect(find.textContaining("isn't ready yet"), findsOneWidget);
      expect(find.text('Unlock: 500 FCFA'), findsNothing); // never sell a guide that doesn't exist
      expect(find.text('Have a redeem code?'), findsNothing);
    });

    testWidgets('once a real guide exists, offers the real unlock flow', (tester) async {
      final withGuide = PaperEntry(
        id: _entry.id,
        year: _entry.year,
        system: _entry.system,
        track: _entry.track,
        status: _entry.status,
        fileUrl: _entry.fileUrl,
        createdAt: _entry.createdAt,
        subjectTitle: _entry.subjectTitle,
        examTypeName: _entry.examTypeName,
        hasMarkingGuide: true,
      );
      await tester.pumpWidget(l10nTestApp(
        PaperDetailScreen(paperEntry: withGuide, repository: _FileBackedPapersRepository(withGuide), adController: _FakeRewardedAdController(grantsReward: false)),
      ));
      await tester.pump();

      expect(find.textContaining("isn't ready yet"), findsNothing);
      expect(find.text('Unlock: 500 FCFA'), findsOneWidget);
      expect(find.textContaining("payments aren't live yet"), findsOneWidget); // simulated payments say so
    });
  });

  group('exam paper download unlock (owner decision, 2026-08-28) — free to view, paid to download', () {
    final notYetUnlocked = PaperEntry(
      id: 5,
      year: 2026,
      system: null,
      track: '',
      status: 'PUBLISHED',
      fileUrl: 'https://cdn.example.com/paper5.pdf',
      createdAt: DateTime(2026, 1, 1),
      examTypeName: 'GCE O Level',
      paperDownloadUnlocked: false,
      paperDownloadPriceFcfa: 75,
    );

    testWidgets('viewing an exam paper opens the real in-app viewer, not an external handoff', (tester) async {
      final observer = _RecordingNavigatorObserver();
      await tester.pumpWidget(l10nTestApp(
        PaperDetailScreen(paperEntry: notYetUnlocked, repository: _FileBackedPapersRepository(notYetUnlocked), adController: _FakeRewardedAdController(grantsReward: false)),
        navigatorObservers: [observer],
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.text('Open scanned paper'));
      final pushed = observer.lastPushed;
      expect(pushed, isA<MaterialPageRoute>());
      final builtWidget = (pushed as MaterialPageRoute).builder(tester.element(find.byType(PaperDetailScreen)));
      expect(builtWidget, isA<ReportViewerScreen>());
      expect((builtWidget as ReportViewerScreen).fileUrl, 'https://cdn.example.com/paper5.pdf');
    });

    testWidgets('with no real download unlock yet, shows a real unlock button instead of Save offline', (tester) async {
      await tester.pumpWidget(l10nTestApp(
        PaperDetailScreen(paperEntry: notYetUnlocked, repository: _FileBackedPapersRepository(notYetUnlocked), adController: _FakeRewardedAdController(grantsReward: false)),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Save offline'), findsNothing);
      expect(find.text('Unlock download: 75 FCFA'), findsOneWidget);
      expect(find.textContaining("payments aren't live yet"), findsOneWidget); // simulated payments say so
    });

    testWidgets('paying unlocks Save offline immediately, without reopening the screen', (tester) async {
      final unlocked = PaperEntry(
        id: notYetUnlocked.id,
        year: notYetUnlocked.year,
        system: notYetUnlocked.system,
        track: notYetUnlocked.track,
        status: notYetUnlocked.status,
        fileUrl: notYetUnlocked.fileUrl,
        createdAt: notYetUnlocked.createdAt,
        examTypeName: notYetUnlocked.examTypeName,
        paperDownloadUnlocked: true,
      );
      final repository = _UnlockableDownloadRepository(gated: notYetUnlocked, unlocked: unlocked);
      OfflinePapersStore.debugSetInstance(OfflinePapersStore(fileStore: InMemoryOfflineFileStore(), download: (url) async => [1, 2, 3]));

      await tester.pumpWidget(l10nTestApp(
        PaperDetailScreen(paperEntry: notYetUnlocked, repository: repository, adController: _FakeRewardedAdController(grantsReward: false)),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Unlock download: 75 FCFA'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '670123456');
      await tester.tap(find.text('Unlock download: 75 FCFA'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(repository.unlockCalls, 1);
      expect(find.text('Unlock download: 75 FCFA'), findsNothing);
      expect(find.text('Save offline'), findsOneWidget);
    });

    testWidgets('tapping Unlock download with no phone number entered shows a real error instead of charging a fake one', (tester) async {
      final repository = _UnlockableDownloadRepository(gated: notYetUnlocked, unlocked: notYetUnlocked);
      OfflinePapersStore.debugSetInstance(OfflinePapersStore(fileStore: InMemoryOfflineFileStore(), download: (url) async => [1, 2, 3]));
      await tester.pumpWidget(l10nTestApp(
        PaperDetailScreen(paperEntry: notYetUnlocked, repository: repository, adController: _FakeRewardedAdController(grantsReward: false)),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.text('Unlock download: 75 FCFA'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(repository.unlockCalls, 0);
      expect(find.text('Enter your MTN MoMo or Orange Money number.'), findsOneWidget);
    });
  });
}

/// getPaperDetail returns [gated] until [unlockPaperDownload] is actually
/// called, then [unlocked] — same "does the screen actually re-fetch after
/// paying" mirror as _UnlockableReportRepository, for the new exam-paper
/// download-unlock flow instead of the report/marking-guide ones.
class _UnlockableDownloadRepository implements PapersRepository {
  _UnlockableDownloadRepository({required this.gated, required this.unlocked});
  final PaperEntry gated;
  final PaperEntry unlocked;
  bool paid = false;
  int unlockCalls = 0;

  @override
  Future<PaperEntry> getPaperDetail(int paperId) async => paid ? unlocked : gated;

  @override
  Future<void> recordView(int paperId) async {}

  @override
  Future<UnlockResult> unlockPaperDownload(int paperId, {required String phoneNumber, MobileMoneyOperator? operator}) async {
    unlockCalls++;
    paid = true;
    return const UnlockResult.unlocked(75);
  }

  @override
  Never noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName} not used by download-unlock tests');
}
