/// Paying by mobile money with a pre-filled USSD code: the app opens the
/// phone's dialer with the operator's transfer code already typed, the
/// student presses call and types only their PIN on the operator's own
/// screen. The money lands on Spekooh's MTN/Orange number and staff confirm
/// it in the admin, which is what finally unlocks the paper.
///
/// The codes and receiving numbers come from the server (admin-editable),
/// never compiled into the app, so a reordered operator menu is fixed
/// without shipping a release.
library;

enum MobileMoneyOperator {
  mtn('MTN'),
  orange('ORANGE');

  const MobileMoneyOperator(this.apiValue);
  final String apiValue;

  static MobileMoneyOperator? fromApi(String? value) {
    for (final op in values) {
      if (op.apiValue == value) return op;
    }
    return null;
  }

  /// Best guess from a Cameroonian number, so the right operator is
  /// preselected. MTN: 67x, 650 to 654, 680 to 684. Orange: 69x, 655 to
  /// 659, 685 to 689. Null when the number doesn't say (the student picks).
  static MobileMoneyOperator? guessFromPhone(String phone) {
    var digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('237') && digits.length > 9) digits = digits.substring(3);
    if (digits.length < 3 || digits[0] != '6') return null;
    final two = digits.substring(0, 2);
    if (two == '67') return MobileMoneyOperator.mtn;
    if (two == '69') return MobileMoneyOperator.orange;
    final three = int.tryParse(digits.substring(0, 3)) ?? 0;
    if ((three >= 650 && three <= 654) || (three >= 680 && three <= 684)) return MobileMoneyOperator.mtn;
    if ((three >= 655 && three <= 659) || (three >= 685 && three <= 689)) return MobileMoneyOperator.orange;
    return null;
  }
}

class MobileMoneyOption {
  const MobileMoneyOption({required this.operator, required this.label, required this.number});
  final MobileMoneyOperator operator;
  final String label;
  final String number;
}

class MobileMoneyConfig {
  const MobileMoneyConfig({required this.enabled, this.options = const []});

  /// Mobile money off: the existing instant (test-mode) payment stays.
  static const off = MobileMoneyConfig(enabled: false);

  final bool enabled;
  final List<MobileMoneyOption> options;

  factory MobileMoneyConfig.fromJson(Map<String, dynamic> json) {
    final options = <MobileMoneyOption>[];
    for (final row in (json['operators'] as List? ?? const [])) {
      final map = row as Map<String, dynamic>;
      final op = MobileMoneyOperator.fromApi(map['operator'] as String?);
      if (op == null) continue;
      options.add(MobileMoneyOption(operator: op, label: map['label'] as String? ?? op.apiValue, number: map['number'] as String? ?? ''));
    }
    return MobileMoneyConfig(enabled: (json['enabled'] as bool? ?? false) && options.isNotEmpty, options: options);
  }
}

enum MobileMoneyStatus { pending, success, failed }

/// A payment the student started by USSD, waiting for staff to confirm it.
class MobileMoneyPayment {
  const MobileMoneyPayment({
    required this.id,
    required this.status,
    required this.amountFcfa,
    required this.operator,
    required this.payToNumber,
    required this.ussdCode,
    this.failureReason = '',
  });

  final int id;
  final MobileMoneyStatus status;
  final int amountFcfa;
  final MobileMoneyOperator? operator;
  final String payToNumber;
  final String ussdCode;
  final String failureReason;

  factory MobileMoneyPayment.fromJson(Map<String, dynamic> json) {
    final status = switch (json['status'] as String?) {
      'SUCCESS' => MobileMoneyStatus.success,
      'FAILED' => MobileMoneyStatus.failed,
      _ => MobileMoneyStatus.pending,
    };
    return MobileMoneyPayment(
      id: json['id'] as int,
      status: status,
      amountFcfa: json['amount_fcfa'] as int? ?? 0,
      operator: MobileMoneyOperator.fromApi(json['operator'] as String?),
      payToNumber: json['pay_to_number'] as String? ?? '',
      ussdCode: json['ussd_code'] as String? ?? '',
      failureReason: json['failure_reason'] as String? ?? '',
    );
  }
}

/// What an unlock request came back with: either it's settled (free unlock,
/// redeem code, or the instant test-mode payment), or the student now has
/// to pay by USSD and wait for confirmation.
class UnlockResult {
  const UnlockResult.unlocked(int this.amountPaid) : pendingPayment = null;
  const UnlockResult.pending(MobileMoneyPayment this.pendingPayment) : amountPaid = null;

  final int? amountPaid;
  final MobileMoneyPayment? pendingPayment;

  bool get isPending => pendingPayment != null;
}
