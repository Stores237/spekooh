import 'dart:math';

import '../../models/mobile_money.dart';
import '../../models/pamphlet.dart';
import '../mock/mock_pamphlets.dart';

class PamphletOrderResult {
  const PamphletOrderResult({required String this.qrToken, required this.status}) : pendingPayment = null;

  /// Mobile money: the student still has to pay by USSD, and the ticket is
  /// only created once staff confirm the money arrived.
  const PamphletOrderResult.pending(MobileMoneyPayment this.pendingPayment)
      : qrToken = null,
        status = 'PENDING';

  final String? qrToken;
  final String status;
  final MobileMoneyPayment? pendingPayment;
}

abstract class ShopRepository {
  Future<List<Pamphlet>> getPamphlets();
  Future<Pamphlet> getFeaturedPamphlet();
  Future<PamphletOrderResult> placeOrder({
    required int pamphletId,
    required bool isDelivery,
    required String phoneNumber,
    int quantity = 1,
    String deliveryAddress = '',
    MobileMoneyOperator? operator,
  });

  /// The requesting student's own past orders, most recent first — backs
  /// the "Recent shop items" Home card.
  Future<List<PamphletOrder>> getMyOrders();
}

class MockShopRepository implements ShopRepository {
  @override
  Future<List<Pamphlet>> getPamphlets() => Future.value(mockPamphlets);

  @override
  Future<Pamphlet> getFeaturedPamphlet() => Future.value(mockFeaturedPamphlet);

  @override
  Future<PamphletOrderResult> placeOrder({
    required int pamphletId,
    required bool isDelivery,
    required String phoneNumber,
    int quantity = 1,
    String deliveryAddress = '',
    MobileMoneyOperator? operator,
  }) async {
    final token = 'mock-qr-${Random().nextInt(999999)}';
    return PamphletOrderResult(qrToken: token, status: 'QR_ISSUED');
  }

  @override
  Future<List<PamphletOrder>> getMyOrders() => Future.value(mockPamphletOrders);
}
