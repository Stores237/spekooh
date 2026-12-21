import '../../models/mobile_money.dart';
import '../../models/payment_record.dart';

class SubscriptionError implements Exception {
  SubscriptionError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// [PaymentsRepository.redeemSlotBonus] — the account doesn't have enough
/// XP yet. Carries the real backend detail message (e.g. "You need 250 XP
/// to redeem this. You have 40.") so the UI can show it as-is.
class InsufficientXPError implements Exception {
  InsufficientXPError(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class PaymentsRepository {
  /// Subscribes to Spekooh Pro via the real MockPaymentProvider-backed
  /// endpoint. Returns the real renewal date on success; throws
  /// [SubscriptionError] if the charge fails.
  Future<DateTime> subscribe({required String phoneNumber});

  /// Real XP economy (owner request, 2026-09-11) — spends 250 XP for a
  /// real +1 offline download slot, active for 3 days from now (see
  /// backend apps.xp.services.redeem_slot_bonus, the actual source of
  /// truth for the cost/duration). Returns the new bonus expiry. Throws
  /// [InsufficientXPError] if the account doesn't have enough XP yet.
  Future<DateTime> redeemSlotBonus();

  /// Which operators students can pay with by USSD right now.
  /// [MobileMoneyConfig.off] when mobile money is switched off.
  Future<MobileMoneyConfig> getMobileMoneyConfig();

  /// The current state of a mobile money payment (polled until staff
  /// confirm or reject it).
  Future<MobileMoneyPayment> getMobileMoneyPayment(int id);

  /// A payment for [paperId] still waiting for confirmation, so reopening
  /// the paper picks it back up instead of asking to pay twice.
  /// [purpose] is 'PAPER_UNLOCK' or 'PAPER_DOWNLOAD'.
  Future<MobileMoneyPayment?> findPendingPayment({required int paperId, required String purpose});

  /// Every payment this student has made, newest first.
  Future<List<PaymentRecord>> getPaymentHistory();

  /// Sends a complaint about a payment to staff. One open report per
  /// payment: the server refuses a second until the first is resolved.
  Future<void> reportPaymentProblem(int paymentId, {required PaymentProblemReason reason, String message = ''});

  /// Same, for a booklet order.
  Future<MobileMoneyPayment?> findPendingBookletPayment({required int pamphletId});
}

class MockPaymentsRepository implements PaymentsRepository {
  @override
  Future<DateTime> subscribe({required String phoneNumber}) async =>
      DateTime.now().add(const Duration(days: 30));

  /// Null by default — real usage starts able to redeem (mirrors a fresh
  /// account genuinely having earned enough XP already in a test). Set to
  /// an [InsufficientXPError] to exercise the real "not enough yet" path.
  Object? mockRedeemError;

  @override
  Future<DateTime> redeemSlotBonus() async {
    final error = mockRedeemError;
    if (error != null) throw error;
    return DateTime.now().add(const Duration(days: 3));
  }

  /// Off by default, so existing flows keep the instant test-mode unlock.
  MobileMoneyConfig mobileMoneyConfig = MobileMoneyConfig.off;

  /// What [getMobileMoneyPayment] returns next, keyed by payment id.
  final Map<int, MobileMoneyPayment> payments = {};

  /// What [findPendingPayment] returns, keyed by `'paperId/purpose'`.
  final Map<String, MobileMoneyPayment> pendingByPaper = {};

  @override
  Future<MobileMoneyConfig> getMobileMoneyConfig() async => mobileMoneyConfig;

  @override
  Future<MobileMoneyPayment> getMobileMoneyPayment(int id) async => payments[id]!;

  @override
  Future<MobileMoneyPayment?> findPendingPayment({required int paperId, required String purpose}) async =>
      pendingByPaper['$paperId/$purpose'];

  /// What [getPaymentHistory] returns.
  List<PaymentRecord> history = [];

  /// Every [reportPaymentProblem] call, in order.
  final List<({int paymentId, PaymentProblemReason reason, String message})> reports = [];

  @override
  Future<List<PaymentRecord>> getPaymentHistory() async => history;

  @override
  Future<void> reportPaymentProblem(int paymentId, {required PaymentProblemReason reason, String message = ''}) async =>
      reports.add((paymentId: paymentId, reason: reason, message: message));

  /// What [findPendingBookletPayment] returns, keyed by pamphlet id.
  final Map<int, MobileMoneyPayment> pendingByPamphlet = {};

  @override
  Future<MobileMoneyPayment?> findPendingBookletPayment({required int pamphletId}) async => pendingByPamphlet[pamphletId];
}
