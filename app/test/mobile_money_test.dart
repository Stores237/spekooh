import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spekooh/ads/rewarded_ad_controller.dart';
import 'package:spekooh/data/offline_file_store.dart';
import 'package:spekooh/data/offline_papers_store.dart';
import 'package:spekooh/data/repositories/papers_repository.dart';
import 'package:spekooh/data/repositories/payments_repository.dart';
import 'package:spekooh/models/mobile_money.dart';
import 'package:spekooh/models/paper_entry.dart';
import 'package:spekooh/screens/papers/paper_detail_screen.dart';

import 'support/l10n_test_app.dart';

class _NoAds implements RewardedAdController {
  @override
  Future<bool> showAd() async => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

const _pending = MobileMoneyPayment(
  id: 41,
  status: MobileMoneyStatus.pending,
  amountFcfa: 500,
  operator: MobileMoneyOperator.mtn,
  payToNumber: '670000001',
  ussdCode: '*126*1*1*670000001*500#',
);

/// The report stays gated until staff confirm the payment (the test flips
/// [confirmed]), mirroring the backend only creating the unlock then.
class _PendingUnlockRepository implements PapersRepository {
  _PendingUnlockRepository({required this.gated, required this.unlocked});
  final PaperEntry gated;
  final PaperEntry unlocked;
  bool confirmed = false;
  MobileMoneyOperator? lastOperator;

  @override
  Future<PaperEntry> getPaperDetail(int paperId) async => confirmed ? unlocked : gated;

  @override
  Future<void> recordView(int paperId) async {}

  @override
  Future<UnlockResult> unlockPaper(int paperId, {required String phoneNumber, String? redeemCode, MobileMoneyOperator? operator}) async {
    lastOperator = operator;
    return const UnlockResult.pending(_pending);
  }

  @override
  Never noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

PaperEntry _report({required bool unlocked}) => PaperEntry(
      id: 6,
      year: 2024,
      system: null,
      track: '',
      status: 'PUBLISHED',
      fileUrl: unlocked ? 'https://cdn.example.com/r.pdf' : null,
      createdAt: DateTime(2024, 1, 1),
      examTypeName: 'PhD Thesis (Thèse)',
      categoryKey: 'reports',
      requiresUnlock: !unlocked,
      isUnlocked: unlocked,
    );

void main() {
  group('MobileMoneyOperator.guessFromPhone', () {
    test('recognises MTN and Orange prefixes, with or without +237', () {
      expect(MobileMoneyOperator.guessFromPhone('670 12 34 56'), MobileMoneyOperator.mtn);
      expect(MobileMoneyOperator.guessFromPhone('652123456'), MobileMoneyOperator.mtn);
      expect(MobileMoneyOperator.guessFromPhone('+237 681 23 45 67'), MobileMoneyOperator.mtn);
      expect(MobileMoneyOperator.guessFromPhone('699123456'), MobileMoneyOperator.orange);
      expect(MobileMoneyOperator.guessFromPhone('656123456'), MobileMoneyOperator.orange);
      expect(MobileMoneyOperator.guessFromPhone('686123456'), MobileMoneyOperator.orange);
    });

    test('returns null when the number does not say', () {
      expect(MobileMoneyOperator.guessFromPhone(''), isNull);
      expect(MobileMoneyOperator.guessFromPhone('222123456'), isNull);
      expect(MobileMoneyOperator.guessFromPhone('620123456'), isNull);
    });
  });

  group('MobileMoneyConfig.fromJson', () {
    test('drops unknown operators and is off without any', () {
      final config = MobileMoneyConfig.fromJson({
        'enabled': true,
        'operators': [
          {'operator': 'MTN', 'label': 'MTN Mobile Money', 'number': '670000001'},
          {'operator': 'NEXTTEL', 'label': 'Nexttel', 'number': '660000000'},
        ],
      });
      expect(config.enabled, isTrue);
      expect(config.options.map((o) => o.operator), [MobileMoneyOperator.mtn]);
      expect(MobileMoneyConfig.fromJson({'enabled': true, 'operators': []}).enabled, isFalse);
    });
  });

  testWidgets('mobile money: pay opens the pre-filled dialer, waits, then unlocks once staff confirm', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final papers = _PendingUnlockRepository(gated: _report(unlocked: false), unlocked: _report(unlocked: true));
    final payments = MockPaymentsRepository()
      ..mobileMoneyConfig = const MobileMoneyConfig(enabled: true, options: [
        MobileMoneyOption(operator: MobileMoneyOperator.mtn, label: 'MTN Mobile Money', number: '670000001'),
        MobileMoneyOption(operator: MobileMoneyOperator.orange, label: 'Orange Money', number: '690000001'),
      ])
      ..payments[41] = _pending;
    final dialed = <String>[];
    OfflinePapersStore.debugSetInstance(OfflinePapersStore(fileStore: InMemoryOfflineFileStore(), download: (url) async => [1]));

    await tester.pumpWidget(l10nTestApp(PaperDetailScreen(
      paperEntry: papers.gated,
      repository: papers,
      paymentsRepository: payments,
      adController: _NoAds(),
      ussdLauncher: (code) async {
        dialed.add(code);
        return true;
      },
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Both operators are offered; the number's prefix picks MTN by itself.
    expect(find.text('MTN Mobile Money'), findsOneWidget);
    expect(find.text('Orange Money'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '670123456');
    await tester.ensureVisible(find.text('Unlock: 500 FCFA'));
    await tester.tap(find.text('Unlock: 500 FCFA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(papers.lastOperator, MobileMoneyOperator.mtn);
    expect(dialed, ['*126*1*1*670000001*500#']);
    expect(find.byKey(const ValueKey('mobile-money-pending')), findsOneWidget);
    expect(find.text('670000001'), findsOneWidget); // manual fallback stays visible
    expect(find.text('View'), findsNothing);

    // Not confirmed yet: still waiting, still locked.
    await tester.ensureVisible(find.byKey(const ValueKey('mm-check')));
    await tester.tap(find.byKey(const ValueKey('mm-check')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text("Not confirmed yet. We'll keep checking."), findsOneWidget);
    expect(find.byKey(const ValueKey('mobile-money-pending')), findsOneWidget);

    // Staff confirm in the admin.
    papers.confirmed = true;
    payments.payments[41] = const MobileMoneyPayment(
      id: 41,
      status: MobileMoneyStatus.success,
      amountFcfa: 500,
      operator: MobileMoneyOperator.mtn,
      payToNumber: '670000001',
      ussdCode: '',
    );
    await tester.tap(find.byKey(const ValueKey('mm-check')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const ValueKey('mobile-money-pending')), findsNothing);
    expect(find.text('View'), findsOneWidget);
    await tester.pumpWidget(const SizedBox()); // stop the poll timer
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('mobile money off: no operator choice, the existing pay form is unchanged', (tester) async {
    final papers = _PendingUnlockRepository(gated: _report(unlocked: false), unlocked: _report(unlocked: true));
    OfflinePapersStore.debugSetInstance(OfflinePapersStore(fileStore: InMemoryOfflineFileStore(), download: (url) async => [1]));

    await tester.pumpWidget(l10nTestApp(PaperDetailScreen(
      paperEntry: papers.gated,
      repository: papers,
      paymentsRepository: MockPaymentsRepository(),
      adController: _NoAds(),
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('MTN Mobile Money'), findsNothing);
    expect(find.text('Unlock: 500 FCFA'), findsOneWidget);
  });

  testWidgets('a payment still pending from earlier is picked back up when the paper reopens', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final papers = _PendingUnlockRepository(gated: _report(unlocked: false), unlocked: _report(unlocked: true));
    final payments = MockPaymentsRepository()
      ..mobileMoneyConfig = const MobileMoneyConfig(enabled: true, options: [
        MobileMoneyOption(operator: MobileMoneyOperator.mtn, label: 'MTN Mobile Money', number: '670000001'),
      ])
      ..pendingByPaper['6/PAPER_UNLOCK'] = _pending;
    OfflinePapersStore.debugSetInstance(OfflinePapersStore(fileStore: InMemoryOfflineFileStore(), download: (url) async => [1]));

    await tester.pumpWidget(l10nTestApp(PaperDetailScreen(
      paperEntry: papers.gated,
      repository: papers,
      paymentsRepository: payments,
      adController: _NoAds(),
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const ValueKey('mobile-money-pending')), findsOneWidget);
    expect(find.text('Unlock: 500 FCFA'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
