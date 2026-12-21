import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:spekooh/data/api_client.dart';
import 'package:spekooh/data/repositories/payments_repository.dart';
import 'package:spekooh/data/repositories/shop_repository.dart';
import 'package:spekooh/models/mobile_money.dart';
import 'package:spekooh/models/pamphlet.dart';
import 'package:spekooh/sheets/pamphlet_sheet.dart';

import 'support/l10n_test_app.dart';

class _RecordingShopRepository implements ShopRepository {
  int? capturedQuantity;
  bool? capturedIsDelivery;
  String? capturedDeliveryAddress;
  MobileMoneyOperator? capturedOperator;
  PamphletOrderResult result = const PamphletOrderResult(qrToken: 'test-token', status: 'QR_ISSUED');
  Object? error;

  @override
  Future<List<Pamphlet>> getPamphlets() => throw UnimplementedError();

  @override
  Future<Pamphlet> getFeaturedPamphlet() => throw UnimplementedError();

  @override
  Future<List<PamphletOrder>> getMyOrders() => throw UnimplementedError();

  @override
  Future<PamphletOrderResult> placeOrder({
    required int pamphletId,
    required bool isDelivery,
    required String phoneNumber,
    int quantity = 1,
    String deliveryAddress = '',
    MobileMoneyOperator? operator,
  }) async {
    capturedQuantity = quantity;
    capturedIsDelivery = isDelivery;
    capturedDeliveryAddress = deliveryAddress;
    capturedOperator = operator;
    if (error != null) throw error!;
    return result;
  }
}

const _pamphletNoDelivery = Pamphlet(title: 'GCE Chemistry Pack', partner: 'Presbook', priceFcfa: '2,500', priceFcfaValue: 2500);

const _pamphletWithDelivery = Pamphlet(
  title: 'GCE Chemistry Pack',
  partner: 'Presbook',
  priceFcfa: '2,500',
  priceFcfaValue: 2500,
  deliveryAvailable: true,
  deliveryFeeFcfa: 500,
  partnerLocation: 'Molyko, Buea',
);

void main() {
  testWidgets('quantity stepper increases the total charged', (tester) async {
    final repo = _RecordingShopRepository();
    await tester.pumpWidget(l10nTestApp(Scaffold(body: PamphletSheet(pamphlet: _pamphletNoDelivery, repository: repo, paymentsRepository: MockPaymentsRepository()))));

    expect(find.textContaining('2,500'), findsWidgets);
    await tester.tap(find.byIcon(LucideIcons.plus).hitTestable());
    await tester.pump();
    expect(find.textContaining('5,000'), findsWidgets);

    await tester.tap(find.text('Pay & reserve: 5,000 FCFA'));
    await tester.pump();
    expect(repo.capturedQuantity, 2);
  });

  testWidgets('no delivery toggle is shown when the pamphlet has no delivery option', (tester) async {
    final repo = _RecordingShopRepository();
    await tester.pumpWidget(l10nTestApp(Scaffold(body: PamphletSheet(pamphlet: _pamphletNoDelivery, repository: repo, paymentsRepository: MockPaymentsRepository()))));

    expect(find.text('Delivery'), findsNothing);
  });

  testWidgets('choosing delivery requires an address before paying', (tester) async {
    final repo = _RecordingShopRepository();
    await tester.pumpWidget(l10nTestApp(Scaffold(body: PamphletSheet(pamphlet: _pamphletWithDelivery, repository: repo, paymentsRepository: MockPaymentsRepository()))));

    await tester.tap(find.text('Delivery'));
    await tester.pump();
    await tester.tap(find.text('Pay & reserve: 3,000 FCFA'));
    await tester.pump();

    expect(find.text('A delivery address is required.'), findsOneWidget);
    expect(repo.capturedIsDelivery, isNull);
  });

  testWidgets('a filled delivery address is passed through to the real order', (tester) async {
    final repo = _RecordingShopRepository();
    await tester.pumpWidget(l10nTestApp(Scaffold(body: PamphletSheet(pamphlet: _pamphletWithDelivery, repository: repo, paymentsRepository: MockPaymentsRepository()))));

    await tester.tap(find.text('Delivery'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'Molyko, Buea');
    await tester.tap(find.text('Pay & reserve: 3,000 FCFA'));
    await tester.pump();

    expect(repo.capturedIsDelivery, isTrue);
    expect(repo.capturedDeliveryAddress, 'Molyko, Buea');
  });

  testWidgets('pickup shows a real "view on map" link using the real partner location', (tester) async {
    final repo = _RecordingShopRepository();
    await tester.pumpWidget(l10nTestApp(Scaffold(body: PamphletSheet(pamphlet: _pamphletWithDelivery, repository: repo, paymentsRepository: MockPaymentsRepository()))));

    expect(find.text('Molyko, Buea'), findsOneWidget);
    expect(find.text('View on map'), findsOneWidget);
  });

  group('mobile money', () {
    const waiting = MobileMoneyPayment(
      id: 9,
      status: MobileMoneyStatus.pending,
      amountFcfa: 2500,
      operator: MobileMoneyOperator.orange,
      payToNumber: '690000001',
      ussdCode: '#150*1*1*690000001*2500#',
    );
    MobileMoneyPayment settled(MobileMoneyStatus status, [String reason = '']) => MobileMoneyPayment(
        id: 9, status: status, amountFcfa: 2500, operator: MobileMoneyOperator.orange, payToNumber: '', ussdCode: '', failureReason: reason);

    late _RecordingShopRepository shop;
    late MockPaymentsRepository payments;
    late List<String> dialed;
    setUp(() {
      shop = _RecordingShopRepository()..result = const PamphletOrderResult.pending(waiting);
      dialed = [];
      payments = MockPaymentsRepository()
        ..mobileMoneyConfig = const MobileMoneyConfig(enabled: true, options: [
          MobileMoneyOption(operator: MobileMoneyOperator.mtn, label: 'MTN Mobile Money', number: '670000001'),
          MobileMoneyOption(operator: MobileMoneyOperator.orange, label: 'Orange Money', number: '690000001'),
        ]);
    });

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(l10nTestApp(Scaffold(
        body: PamphletSheet(
          pamphlet: _pamphletNoDelivery,
          repository: shop,
          paymentsRepository: payments,
          ussdLauncher: (code) async {
            dialed.add(code);
            return true;
          },
        ),
      )));
      await tester.pumpAndSettle();
    }

    Future<void> pay(WidgetTester tester, String phone) async {
      if (phone.isNotEmpty) await tester.enterText(find.byType(TextField).first, phone);
      await tester.tap(find.text('Pay & reserve: 2,500 FCFA'));
      await tester.pumpAndSettle();
    }

    testWidgets('paying opens the dialer, then the ticket shows once staff confirm', (tester) async {
      await open(tester);
      await pay(tester, '699123456');

      expect(shop.capturedOperator, MobileMoneyOperator.orange); // guessed from the number
      expect(dialed, ['#150*1*1*690000001*2500#']);
      expect(find.byKey(const ValueKey('mobile-money-pending')), findsOneWidget);
      expect(find.text('Your pickup ticket is ready'), findsNothing);

      payments.payments[9] = waiting;
      await tester.tap(find.byKey(const ValueKey('mm-check')));
      await tester.pumpAndSettle();
      expect(find.text("Not confirmed yet. We'll keep checking."), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing); // it would be hidden behind the sheet

      payments.payments[9] = settled(MobileMoneyStatus.success);
      await tester.tap(find.byKey(const ValueKey('mm-check')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('mobile-money-pending')), findsNothing);
      expect(find.byIcon(LucideIcons.qrCode), findsOneWidget);
    });

    testWidgets('a rejected payment brings the form back with the reason', (tester) async {
      await open(tester);
      await pay(tester, '699123456');
      payments.payments[9] = settled(MobileMoneyStatus.failed, 'Wrong amount.');
      await tester.tap(find.byKey(const ValueKey('mm-check')));
      await tester.pumpAndSettle();
      expect(find.text('Payment not received: Wrong amount.'), findsOneWidget);
      expect(find.text('Pay & reserve: 2,500 FCFA'), findsOneWidget);
    });

    testWidgets('reopening the sheet resumes a waiting payment, and the order can be changed', (tester) async {
      payments.pendingByPamphlet[_pamphletNoDelivery.id] = waiting;
      await open(tester);
      expect(find.byKey(const ValueKey('mobile-money-pending')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('booklet-change-order')));
      await tester.pumpAndSettle();
      expect(find.text('Pay & reserve: 2,500 FCFA'), findsOneWidget);
    });

    testWidgets('asks for a number, then for an operator it cannot guess', (tester) async {
      await open(tester);
      await pay(tester, '');
      expect(find.text('Enter your MTN MoMo or Orange Money number.'), findsOneWidget);
      await pay(tester, '620000000');
      expect(find.text('Choose MTN MoMo or Orange Money.'), findsOneWidget);
      expect(shop.capturedQuantity, isNull);
    });

    testWidgets("shows the server's own reason instead of blaming the connection", (tester) async {
      shop.error = ApiException(402, '{"detail": "This mobile money operator is unavailable."}');
      await open(tester);
      await pay(tester, '699123456');
      expect(find.text('This mobile money operator is unavailable.'), findsOneWidget);
      expect(find.textContaining('Check your connection'), findsNothing);
    });
  });
}
