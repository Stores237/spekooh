import 'package:flutter/material.dart';

import '../data/api_client.dart';
import '../data/repositories/payments_repository.dart';
import '../l10n/app_localizations.dart';
import '../models/mobile_money.dart';
import '../models/payment_record.dart';
import '../screens/profile/transaction_history_screen.dart';
import '../theme/accent.dart';
import '../theme/app_colors.dart';
import '../theme/app_shadows.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_form_field.dart';
import '../widgets/icon_chip.dart';
import '../widgets/mobile_money_pay.dart';
import '../widgets/spekooh_button.dart';

/// One payment from Transaction history: its details, the dialing steps while it
/// still waits for confirmation, and reporting a problem to staff. Pops with
/// a short message for the screen underneath to show, or null.
class PaymentDetailSheet extends StatefulWidget {
  const PaymentDetailSheet({super.key, required this.record, required this.repository});

  final PaymentRecord record;
  final PaymentsRepository repository;

  @override
  State<PaymentDetailSheet> createState() => _PaymentDetailSheetState();
}

class _PaymentDetailSheetState extends State<PaymentDetailSheet> {
  bool _reporting = false;
  bool _sending = false;
  PaymentProblemReason? _reason;
  String? _error;
  String? _panelMessage;
  final _messageController = TextEditingController();

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final l10n = AppLocalizations.of(context)!;
    final reason = _reason;
    final message = _messageController.text.trim();
    if (reason == null || (reason == PaymentProblemReason.other && message.isEmpty)) {
      setState(() => _error = reason == null ? l10n.paymentProblemChooseReason : l10n.paymentProblemMessageRequired);
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.repository.reportPaymentProblem(widget.record.payment.id, reason: reason, message: message);
      if (mounted) Navigator.of(context).pop(l10n.paymentProblemSent);
    } catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = apiErrorDetail(e) ?? l10n.paymentProblemSendError;
        });
      }
    }
  }

  void _onSettled(MobileMoneyPayment payment) {
    final l10n = AppLocalizations.of(context)!;
    Navigator.of(context).pop(payment.status == MobileMoneyStatus.success ? l10n.paymentNowConfirmed : l10n.mobileMoneyRejected(payment.failureReason));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final record = widget.record;
    return Container(
      padding: EdgeInsets.fromLTRB(22, 10, 22, 26 + MediaQuery.of(context).viewInsets.bottom),
      decoration: const BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        boxShadow: AppShadows.sheet,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.borderSubtle, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: AppSpacing.space4),
            Row(
              children: [
                IconChip(icon: paymentIcon(record.purpose), tint: IconChipTint.gold),
                const SizedBox(width: 12),
                Expanded(child: Text(paymentTitle(l10n, record), style: _text(16, FontWeight.w800, AppColors.textPrimary))),
                const SizedBox(width: 8),
                PaymentStatusBadge(status: record.payment.status),
              ],
            ),
            const SizedBox(height: AppSpacing.space4),
            ..._reporting ? _form(l10n) : _details(l10n),
          ],
        ),
      ),
    );
  }

  TextStyle _text(double size, FontWeight weight, Color color) => TextStyle(fontFamily: plusJakartaSansFamily, fontSize: size, fontWeight: weight, color: color);

  List<Widget> _details(AppLocalizations l10n) {
    final record = widget.record;
    final payment = record.payment;
    final material = MaterialLocalizations.of(context);
    final when = '${material.formatShortDate(record.createdAt)}, ${material.formatTimeOfDay(TimeOfDay.fromDateTime(record.createdAt))}';
    final operator = switch (payment.operator) {
      MobileMoneyOperator.mtn => 'MTN MoMo',
      MobileMoneyOperator.orange => 'Orange Money',
      null => '',
    };
    return [
      _line(l10n.paymentDetailAmount, '${payment.amountFcfa} FCFA'),
      _line(l10n.paymentDetailFor, paymentKind(l10n, record.purpose)),
      _line(l10n.paymentDetailDate, when),
      if (operator.isNotEmpty) _line(l10n.paymentDetailOperator, operator),
      if (record.phoneNumber.isNotEmpty) _line(l10n.paymentDetailPhone, record.phoneNumber),
      _line(l10n.paymentDetailReference, '#${payment.id}'),
      if (payment.status == MobileMoneyStatus.failed && payment.failureReason.isNotEmpty) _line(l10n.paymentDetailReason, payment.failureReason),
      if (payment.status == MobileMoneyStatus.pending && payment.payToNumber.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.space3),
        MobileMoneyPendingPanel(
          payment: payment,
          repository: widget.repository,
          onSettled: _onSettled,
          waitingNote: record.purpose == 'PAMPHLET_ORDER' ? l10n.mobileMoneyBookletWaitingNote : null,
          onMessage: (message) => setState(() => _panelMessage = message),
        ),
        if (_panelMessage != null) ...[
          const SizedBox(height: 8),
          Text(_panelMessage!, style: _text(12, FontWeight.w400, AppColors.textSecondary)),
        ],
      ],
      const SizedBox(height: AppSpacing.space4),
      if (record.problem == PaymentProblemStatus.open)
        Text(l10n.paymentProblemOpen, style: _text(12, FontWeight.w600, AppColors.textSecondary))
      else ...[
        if (record.problem == PaymentProblemStatus.resolved) ...[
          Text(l10n.paymentProblemResolved, style: _text(12, FontWeight.w600, AppColors.textSecondary)),
          const SizedBox(height: AppSpacing.space3),
        ],
        SizedBox(
          width: double.infinity,
          child: SpekoohButton(
            key: const ValueKey('payment-report'),
            variant: SpekoohButtonVariant.secondary,
            onPressed: () => setState(() => _reporting = true),
            child: Text(l10n.paymentProblemButton),
          ),
        ),
      ],
    ];
  }

  Widget _line(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _text(12, FontWeight.w400, AppColors.textSecondary)),
          const SizedBox(width: 16),
          Expanded(child: Text(value, textAlign: TextAlign.end, style: _text(13, FontWeight.w700, AppColors.textPrimary))),
        ],
      ),
    );
  }

  List<Widget> _form(AppLocalizations l10n) {
    final labels = {
      PaymentProblemReason.notConfirmed: l10n.paymentProblemNotConfirmed,
      PaymentProblemReason.notDelivered: l10n.paymentProblemNotDelivered,
      PaymentProblemReason.wrongAmount: l10n.paymentProblemWrongAmount,
      PaymentProblemReason.other: l10n.paymentProblemOther,
    };
    return [
      Text(l10n.paymentProblemQuestion, style: _text(14, FontWeight.w700, AppColors.textPrimary)),
      const SizedBox(height: AppSpacing.space3),
      for (final entry in labels.entries) _choice(entry.key, entry.value),
      const SizedBox(height: AppSpacing.space2),
      AuthTextField(controller: _messageController, hint: l10n.paymentProblemMessageHint, maxLength: 500),
      if (_error != null) ...[
        const SizedBox(height: 6),
        Text(_error!, style: _text(12, FontWeight.w400, AppColors.red500)),
      ],
      const SizedBox(height: AppSpacing.space4),
      SizedBox(
        width: double.infinity,
        child: SpekoohButton(
          key: const ValueKey('payment-report-send'),
          onPressed: _sending ? null : _send,
          child: Text(_sending ? l10n.processingLabel : l10n.paymentProblemSend),
        ),
      ),
      const SizedBox(height: AppSpacing.space2),
      Center(
        child: SpekoohButton(
          variant: SpekoohButtonVariant.ghost,
          onPressed: _sending ? null : () => setState(() => _reporting = false),
          child: Text(l10n.cancelButton),
        ),
      ),
    ];
  }

  Widget _choice(PaymentProblemReason reason, String label) {
    final selected = reason == _reason;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          onTap: () => setState(() => _reason = reason),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: selected ? Accent.tint : AppColors.surfaceSunken,
              border: Border.all(color: selected ? Accent.light : AppColors.borderSubtle),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(label, style: _text(13, FontWeight.w600, selected ? Accent.deep : AppColors.textPrimary)),
          ),
        ),
      ),
    );
  }
}
