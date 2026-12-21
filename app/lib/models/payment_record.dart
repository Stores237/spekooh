import 'mobile_money.dart';

/// One row of the student's payment history (Transaction history). Mirrors
/// apps.payments.serializers.PaymentTransactionSerializer.
class PaymentRecord {
  const PaymentRecord({
    required this.payment,
    required this.purpose,
    required this.createdAt,
    this.itemTitle = '',
    this.phoneNumber = '',
    this.problem = PaymentProblemStatus.none,
  });

  /// Amount, status, operator and, while pending, the code to dial.
  final MobileMoneyPayment payment;

  /// 'PAPER_UNLOCK', 'PAPER_DOWNLOAD', 'PAMPHLET_ORDER' or 'SUBSCRIPTION'.
  final String purpose;
  final DateTime createdAt;

  /// What was bought. Blank for a subscription, or a paper since deleted.
  final String itemTitle;
  final String phoneNumber;
  final PaymentProblemStatus problem;

  factory PaymentRecord.fromJson(Map<String, dynamic> json) => PaymentRecord(
        payment: MobileMoneyPayment.fromJson(json),
        purpose: json['purpose'] as String? ?? '',
        createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
        itemTitle: json['item_title'] as String? ?? '',
        phoneNumber: json['phone_number'] as String? ?? '',
        problem: switch (json['problem_status'] as String?) {
          'OPEN' => PaymentProblemStatus.open,
          'RESOLVED' => PaymentProblemStatus.resolved,
          _ => PaymentProblemStatus.none,
        },
      );
}

/// Where the student's complaint about a payment stands.
enum PaymentProblemStatus { none, open, resolved }

enum PaymentProblemReason {
  notConfirmed('NOT_CONFIRMED'),
  notDelivered('NOT_DELIVERED'),
  wrongAmount('WRONG_AMOUNT'),
  other('OTHER');

  const PaymentProblemReason(this.apiValue);
  final String apiValue;
}
