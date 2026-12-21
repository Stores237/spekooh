import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/repositories/payments_repository.dart';
import '../../data/repository_locator.dart';
import '../../l10n/app_localizations.dart';
import '../../models/mobile_money.dart';
import '../../models/payment_record.dart';
import '../../sheets/payment_detail_sheet.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/icon_chip.dart';
import '../../widgets/spekooh_badge.dart';
import '../../widgets/spekooh_button.dart';
import '../common/circular_back_button.dart';

/// Every payment the student has made and where it stands (owner request,
/// 2026-12-21). Tapping one opens its details, the dialing steps while it's
/// still waiting, and "Report a problem".
class TransactionHistoryScreen extends StatefulWidget {
  TransactionHistoryScreen({super.key, PaymentsRepository? repository}) : repository = repository ?? RepositoryLocator.instance.payments;

  final PaymentsRepository repository;

  @override
  State<TransactionHistoryScreen> createState() => _TransactionHistoryScreenState();
}

class _TransactionHistoryScreenState extends State<TransactionHistoryScreen> {
  List<PaymentRecord>? _payments;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final payments = await widget.repository.getPaymentHistory();
      if (mounted) {
        setState(() {
          _payments = payments;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _open(PaymentRecord record) async {
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PaymentDetailSheet(record: record, repository: widget.repository),
    );
    if (!mounted) return;
    if (message != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.surfaceBg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenPad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppSpacing.space2),
              Row(
                children: [
                  CircularBackButton(onTap: () => Navigator.of(context).pop()),
                  const SizedBox(width: AppSpacing.space3),
                  Expanded(
                    child: Text(l10n.transactionHistoryTitle, style: TextStyle(fontFamily: plusJakartaSansFamily, fontWeight: FontWeight.w800, fontSize: 19, color: AppColors.textPrimary)),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.space4),
              Expanded(child: _body(l10n)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(AppLocalizations l10n) {
    final payments = _payments;
    if (payments == null) {
      if (!_failed) return const Center(child: CircularProgressIndicator());
      return _message(
        icon: LucideIcons.wifiOff,
        text: l10n.transactionHistoryLoadError,
        action: SpekoohButton(
          size: SpekoohButtonSize.sm,
          onPressed: () {
            setState(() => _failed = false);
            _load();
          },
          child: Text(l10n.transactionHistoryRetry),
        ),
      );
    }
    if (payments.isEmpty) return _message(icon: LucideIcons.receipt, text: l10n.transactionHistoryEmpty);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: AppSpacing.space6),
        children: [
          Container(
            decoration: BoxDecoration(color: AppColors.surfaceCard, borderRadius: BorderRadius.circular(18), boxShadow: AppShadows.card),
            child: Column(
              children: [
                for (final (i, record) in payments.indexed) ...[
                  if (i > 0) const Divider(height: 1, thickness: 1, color: AppColors.borderSubtle, indent: 14, endIndent: 14),
                  _row(l10n, record),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(AppLocalizations l10n, PaymentRecord record) {
    final small = TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 12, color: AppColors.textSecondary);
    return InkWell(
      key: ValueKey('payment-${record.payment.id}'),
      onTap: () => _open(record),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconChip(icon: paymentIcon(record.purpose), tint: IconChipTint.gold, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(paymentTitle(l10n, record),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: plusJakartaSansFamily, fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.textPrimary)),
                  const SizedBox(height: 2),
                  Text(MaterialLocalizations.of(context).formatShortDate(record.createdAt), style: small),
                  if (record.problem == PaymentProblemStatus.open) ...[
                    const SizedBox(height: 2),
                    Text(l10n.paymentProblemOpenShort, style: small.copyWith(fontWeight: FontWeight.w700)),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('${record.payment.amountFcfa} FCFA', style: TextStyle(fontFamily: plusJakartaSansFamily, fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.textPrimary)),
                const SizedBox(height: 6),
                PaymentStatusBadge(status: record.payment.status),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _message({required IconData icon, required String text, Widget? action}) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconChip(icon: icon, tint: IconChipTint.gold),
          const SizedBox(height: AppSpacing.space3),
          Text(text, textAlign: TextAlign.center, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 13, color: AppColors.textSecondary)),
          if (action != null) ...[const SizedBox(height: AppSpacing.space4), action],
        ],
      ),
    );
  }
}

IconData paymentIcon(String purpose) => switch (purpose) {
      'PAMPHLET_ORDER' => LucideIcons.shoppingBag,
      'SUBSCRIPTION' => LucideIcons.crown,
      'PAPER_DOWNLOAD' => LucideIcons.download,
      _ => LucideIcons.fileText,
    };

/// What was bought, or what kind of purchase it was when that's all we know.
String paymentTitle(AppLocalizations l10n, PaymentRecord record) => record.itemTitle.isNotEmpty ? record.itemTitle : paymentKind(l10n, record.purpose);

String paymentKind(AppLocalizations l10n, String purpose) => switch (purpose) {
      'PAMPHLET_ORDER' => l10n.paymentKindBooklet,
      'SUBSCRIPTION' => l10n.paymentKindPro,
      'PAPER_DOWNLOAD' => l10n.paymentKindDownload,
      _ => l10n.paymentKindUnlock,
    };

class PaymentStatusBadge extends StatelessWidget {
  const PaymentStatusBadge({super.key, required this.status});
  final MobileMoneyStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return switch (status) {
      MobileMoneyStatus.pending => SpekoohBadge(text: l10n.paymentStatusPending, tone: SpekoohBadgeTone.amber),
      MobileMoneyStatus.success => SpekoohBadge(text: l10n.paymentStatusConfirmed, tone: SpekoohBadgeTone.green),
      MobileMoneyStatus.failed => SpekoohBadge(text: l10n.paymentStatusRejected, tone: SpekoohBadgeTone.red),
    };
  }
}
