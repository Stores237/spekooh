import '../../../models/mobile_money.dart';
import '../../../models/payment_record.dart';
import '../../api_client.dart';
import '../payments_repository.dart';

class HttpPaymentsRepository implements PaymentsRepository {
  HttpPaymentsRepository(this._client);
  final ApiClient _client;

  @override
  Future<DateTime> subscribe({required String phoneNumber}) async {
    try {
      final row = await _client.post('/payments/subscribe/', body: {'phone_number': phoneNumber});
      return DateTime.parse(row['renews_at'] as String);
    } on ApiException catch (e) {
      throw SubscriptionError(e.statusCode == 402 ? 'Payment failed. Check the number and try again.' : 'Subscription failed: ${e.body}');
    }
  }

  @override
  Future<DateTime> redeemSlotBonus() async {
    try {
      final row = await _client.post('/xp/redeem-slot-bonus/');
      return DateTime.parse(row['bonus_offline_slot_until'] as String);
    } on ApiException catch (e) {
      if (e.statusCode == 402) throw InsufficientXPError(apiErrorDetail(e) ?? e.body);
      rethrow;
    }
  }

  @override
  Future<MobileMoneyConfig> getMobileMoneyConfig() async {
    try {
      final row = await _client.get('/payments/mobile-money/');
      return MobileMoneyConfig.fromJson(row as Map<String, dynamic>);
    } on ApiException {
      // An older server without the endpoint: keep the existing flow.
      return MobileMoneyConfig.off;
    }
  }

  @override
  Future<MobileMoneyPayment> getMobileMoneyPayment(int id) async {
    final row = await _client.get('/payments/transactions/$id/');
    return MobileMoneyPayment.fromJson(row as Map<String, dynamic>);
  }

  @override
  Future<MobileMoneyPayment?> findPendingPayment({required int paperId, required String purpose}) =>
      _firstPending('paper_submission=$paperId&purpose=$purpose');

  @override
  Future<MobileMoneyPayment?> findPendingBookletPayment({required int pamphletId}) =>
      _firstPending('pamphlet=$pamphletId&purpose=PAMPHLET_ORDER');

  @override
  Future<List<PaymentRecord>> getPaymentHistory() async {
    final rows = await _client.get('/payments/transactions/');
    final list = rows is List ? rows : (rows as Map<String, dynamic>)['results'] as List? ?? const [];
    return [for (final row in list) PaymentRecord.fromJson(row as Map<String, dynamic>)];
  }

  @override
  Future<void> reportPaymentProblem(int paymentId, {required PaymentProblemReason reason, String message = ''}) =>
      _client.post('/payments/transactions/$paymentId/report/', body: {'reason': reason.apiValue, 'message': message});

  Future<MobileMoneyPayment?> _firstPending(String filter) async {
    final rows = await _client.get('/payments/transactions/?status=PENDING&$filter');
    final list = rows is List ? rows : (rows as Map<String, dynamic>)['results'] as List? ?? const [];
    if (list.isEmpty) return null;
    return MobileMoneyPayment.fromJson(list.first as Map<String, dynamic>);
  }
}
