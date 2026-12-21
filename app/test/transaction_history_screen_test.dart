import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spekooh/data/api_client.dart';
import 'package:spekooh/data/locale_controller.dart';
import 'package:spekooh/data/repositories/payments_repository.dart';
import 'package:spekooh/data/token_storage.dart';
import 'package:spekooh/models/payment_record.dart';
import 'package:spekooh/screens/profile/transaction_history_screen.dart';

import 'support/l10n_test_app.dart';

PaymentRecord _record(int id, String status, {String purpose = 'PAMPHLET_ORDER', String title = 'Bio Pack', String reason = '', String problem = ''}) =>
    PaymentRecord.fromJson({
      'id': id,
      'status': status,
      'purpose': purpose,
      'amount_fcfa': 1500,
      'operator': 'MTN',
      'pay_to_number': '670000001',
      'ussd_code': '*126*1*1*670000001*1500#',
      'failure_reason': reason,
      'item_title': title,
      'phone_number': '670123456',
      'problem_status': problem,
      'created_at': '2026-12-21T10:00:00Z',
    });

class _FailingPayments extends MockPaymentsRepository {
  bool offline = true;
  Object? reportError;

  @override
  Future<List<PaymentRecord>> getPaymentHistory() async => offline ? throw Exception('offline') : history;

  @override
  Future<void> reportPaymentProblem(int paymentId, {required PaymentProblemReason reason, String message = ''}) async => throw reportError!;
}

void main() {
  Future<void> open(WidgetTester tester, PaymentsRepository repository) async {
    tester.view.physicalSize = const Size(780, 1800);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(l10nTestApp(TransactionHistoryScreen(repository: repository)));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('lists every payment with its status', (tester) async {
    await open(
      tester,
      MockPaymentsRepository()
        ..history = [
          _record(3, 'PENDING'),
          _record(2, 'SUCCESS', title: 'GCE A Level 2024, Physics', purpose: 'PAPER_UNLOCK'),
          _record(1, 'FAILED', title: '', purpose: 'SUBSCRIPTION', problem: 'OPEN'),
        ],
    );
    expect(find.text('PENDING'), findsOneWidget);
    expect(find.text('CONFIRMED'), findsOneWidget);
    expect(find.text('REJECTED'), findsOneWidget);
    expect(find.text('Spekooh Pro'), findsOneWidget); // named by the app, no title from the server
    expect(find.text('Problem reported'), findsOneWidget);
    expect(find.text('Dec 21, 2026'), findsNWidgets(3)); // with the year: a history can span several
  });

  testWidgets('a pending payment can still be paid, and settles from here', (tester) async {
    final payments = MockPaymentsRepository()..history = [_record(3, 'PENDING')];
    await open(tester, payments);
    await tap(tester, find.byKey(const ValueKey('payment-3')));
    expect(find.text('*126*1*1*670000001*1500#'), findsOneWidget);

    final confirmed = _record(3, 'SUCCESS');
    payments.payments[3] = confirmed.payment;
    payments.history = [confirmed];
    await tap(tester, find.byKey(const ValueKey('mm-check')));
    expect(find.text('Payment confirmed.'), findsOneWidget);
    expect(find.text('CONFIRMED'), findsOneWidget);
  });

  testWidgets('a rejected payment shows why, and a problem can be reported', (tester) async {
    final payments = MockPaymentsRepository()..history = [_record(1, 'FAILED', reason: 'Wrong amount received')];
    await open(tester, payments);
    await tap(tester, find.byKey(const ValueKey('payment-1')));
    expect(find.text('Wrong amount received'), findsOneWidget);
    expect(find.byKey(const ValueKey('mobile-money-pending')), findsNothing);

    await tap(tester, find.byKey(const ValueKey('payment-report')));
    await tap(tester, find.byKey(const ValueKey('payment-report-send')));
    expect(find.text('Choose what went wrong.'), findsOneWidget);

    await tap(tester, find.text('Something else'));
    await tap(tester, find.byKey(const ValueKey('payment-report-send')));
    expect(find.text('Tell us what went wrong.'), findsOneWidget);
    expect(payments.reports, isEmpty);

    await tap(tester, find.text("I sent the money but it isn't confirmed"));
    await tester.enterText(find.byType(TextField), 'SMS ID 12345');
    await tap(tester, find.byKey(const ValueKey('payment-report-send')));
    expect(payments.reports.single, (paymentId: 1, reason: PaymentProblemReason.notConfirmed, message: 'SMS ID 12345'));
    expect(find.textContaining('Our team will look into it'), findsOneWidget);
  });

  testWidgets('an open report cannot be sent twice; a handled one can be reopened', (tester) async {
    final payments = MockPaymentsRepository()..history = [_record(1, 'FAILED', problem: 'OPEN'), _record(2, 'FAILED', problem: 'RESOLVED')];
    await open(tester, payments);
    await tap(tester, find.byKey(const ValueKey('payment-1')));
    expect(find.text('You reported a problem. Our team is looking into it.'), findsOneWidget);
    expect(find.byKey(const ValueKey('payment-report')), findsNothing);
    Navigator.of(tester.element(find.text('You reported a problem. Our team is looking into it.'))).pop();
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const ValueKey('payment-2')));
    expect(find.byKey(const ValueKey('payment-report')), findsOneWidget);
  });

  testWidgets('empty, offline and server-refusal states are honest', (tester) async {
    final payments = _FailingPayments();
    await open(tester, payments);
    expect(find.textContaining("couldn't load your payments"), findsOneWidget);
    payments.offline = false;
    await tap(tester, find.text('Try again'));
    expect(find.text("You haven't made any payments yet."), findsOneWidget);

    payments.history = [_record(1, 'FAILED')];
    payments.reportError = ApiException(409, '{"detail": "You\'ve already reported this payment."}');
    await tester.pumpWidget(const SizedBox());
    await open(tester, payments);
    await tap(tester, find.byKey(const ValueKey('payment-1')));
    await tap(tester, find.byKey(const ValueKey('payment-report')));
    await tap(tester, find.text('The amount is wrong'));
    await tap(tester, find.byKey(const ValueKey('payment-report-send')));
    expect(find.text("You've already reported this payment."), findsOneWidget);
  });

  testWidgets('is in French too, and fits a narrow phone', (tester) async {
    LocaleController.debugSetInstance(LocaleController(storage: InMemoryTokenStorage()));
    await LocaleController.instance.setLocale('fr');
    addTearDown(() => LocaleController.debugSetInstance(LocaleController(storage: InMemoryTokenStorage())));
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(l10nTestApp(TransactionHistoryScreen(
      repository: MockPaymentsRepository()..history = [_record(3, 'PENDING', title: 'GCE A Level Physics: Full Course Pack x2')],
    )));
    await tester.pumpAndSettle();
    expect(find.text('Historique des transactions'), findsOneWidget);
    expect(find.text('EN ATTENTE'), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('payment-3')));
    await tap(tester, find.byKey(const ValueKey('payment-report')));
    expect(find.text('Quel est le problème avec ce paiement ?'), findsOneWidget);
  });
}
