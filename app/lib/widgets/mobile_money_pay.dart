import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/repositories/payments_repository.dart';
import '../l10n/app_localizations.dart';
import '../models/mobile_money.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'spekooh_button.dart';
import '../theme/accent.dart';

/// Opens the phone's dialer with [ussdCode] already typed. Uses a tel: link,
/// which opens the dialer (ACTION_DIAL) and never places the call by itself:
/// the student presses call, then types their PIN on the operator's own
/// screen. Spekooh never sees the PIN. Returns false when nothing opened.
typedef UssdLauncher = Future<bool> Function(String ussdCode);

Future<bool> launchUssdDialer(String ussdCode) async {
  try {
    return await launchUrl(Uri.parse('tel:${Uri.encodeComponent(ussdCode)}'));
  } catch (_) {
    return false;
  }
}

/// Only Android dialers run a USSD code from a link. iOS refuses * and # in
/// tel: links, and the web has no dialer, so those get the manual steps only.
bool get canOpenUssdDialer => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// MTN / Orange choice, shown above the pay button while mobile money is on.
class MobileMoneyOperatorPicker extends StatelessWidget {
  const MobileMoneyOperatorPicker({super.key, required this.options, required this.selected, required this.onSelected});

  final List<MobileMoneyOption> options;
  final MobileMoneyOperator? selected;
  final ValueChanged<MobileMoneyOperator> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.mobileMoneyPayWith, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 12, color: AppColors.textSecondary)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in options)
              ChoiceChip(
                key: ValueKey('mm-operator-${option.operator.apiValue}'),
                label: Text(option.label),
                selected: option.operator == selected,
                onSelected: (_) => onSelected(option.operator),
                selectedColor: Accent.tint,
                side: BorderSide(color: option.operator == selected ? Accent.primary : AppColors.borderSubtle),
                labelStyle: TextStyle(
                  fontFamily: plusJakartaSansFamily,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: option.operator == selected ? Accent.deep : AppColors.textSecondary,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Shown in place of the pay form while a mobile money payment waits for
/// staff confirmation. Opens the dialer, always shows the manual steps as a
/// fallback (the link fails on some phones), and checks the payment's status
/// every [pollInterval] until it's confirmed or rejected.
class MobileMoneyPendingPanel extends StatefulWidget {
  const MobileMoneyPendingPanel({
    super.key,
    required this.payment,
    required this.repository,
    required this.onSettled,
    this.launcher = launchUssdDialer,
    this.showDialButton,
    this.pollInterval = const Duration(seconds: 15),
    this.waitingNote,
    this.onMessage,
  });

  final MobileMoneyPayment payment;
  final PaymentsRepository repository;

  /// Called once with the confirmed or rejected payment.
  final ValueChanged<MobileMoneyPayment> onSettled;
  final UssdLauncher launcher;

  /// Defaults to [canOpenUssdDialer]; injectable for tests.
  final bool? showDialButton;
  final Duration pollInterval;

  /// What happens once staff confirm. Defaults to the paper wording.
  final String? waitingNote;

  /// Where short messages go. Defaults to a SnackBar, which a bottom sheet
  /// would hide behind itself, so sheets show them inline instead.
  final ValueChanged<String>? onMessage;

  @override
  State<MobileMoneyPendingPanel> createState() => _MobileMoneyPendingPanelState();
}

class _MobileMoneyPendingPanelState extends State<MobileMoneyPendingPanel> {
  Timer? _timer;
  bool _checking = false;
  bool _settled = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(widget.pollInterval, (_) => _check(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check({bool silent = false}) async {
    if (_checking || _settled) return;
    setState(() => _checking = true);
    try {
      final latest = await widget.repository.getMobileMoneyPayment(widget.payment.id);
      if (!mounted) return;
      if (latest.status != MobileMoneyStatus.pending) {
        _settled = true;
        _timer?.cancel();
        widget.onSettled(latest);
      } else if (!silent) {
        _say(AppLocalizations.of(context)!.mobileMoneyStillWaiting);
      }
    } catch (_) {
      // A dropped connection just means we check again on the next tick.
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _say(String message) {
    final onMessage = widget.onMessage;
    if (onMessage != null) {
      onMessage(message);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _dial() async {
    final opened = await widget.launcher(widget.payment.ussdCode);
    if (!opened && mounted) {
      _say(AppLocalizations.of(context)!.mobileMoneyDialerFailed);
    }
  }

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    _say(AppLocalizations.of(context)!.copiedToClipboard);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final payment = widget.payment;
    final showDial = (widget.showDialButton ?? canOpenUssdDialer) && payment.ussdCode.isNotEmpty;
    final operatorName = payment.operator == MobileMoneyOperator.orange ? 'Orange Money' : 'MTN MoMo';
    final small = TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 12, color: AppColors.textSecondary);

    return Container(
      key: const ValueKey('mobile-money-pending'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Accent.tint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Accent.soft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.smartphone, size: 16, color: Accent.deep),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l10n.mobileMoneyPayTitle(payment.amountFcfa, operatorName),
                  style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (showDial) ...[
            Text(l10n.mobileMoneyDialHint, style: small),
            const SizedBox(height: 8),
            SpekoohButton(
              key: const ValueKey('mm-dial'),
              size: SpekoohButtonSize.sm,
              onPressed: _dial,
              child: Text(l10n.mobileMoneyOpenDialer),
            ),
            const SizedBox(height: 10),
            Text(l10n.mobileMoneyManualFallbackTitle, style: small.copyWith(fontWeight: FontWeight.w700)),
          ] else
            Text(l10n.mobileMoneyManualTitle, style: small.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          if (payment.ussdCode.isNotEmpty)
            _CopyRow(label: l10n.mobileMoneyManualDial, value: payment.ussdCode, onCopy: _copy),
          _CopyRow(label: l10n.mobileMoneyManualSendTo, value: payment.payToNumber, onCopy: _copy),
          _CopyRow(label: l10n.mobileMoneyManualAmount, value: '${payment.amountFcfa} FCFA', onCopy: null),
          const SizedBox(height: 8),
          Text(widget.waitingNote ?? l10n.mobileMoneyWaitingNote, style: small),
          const SizedBox(height: 8),
          SpekoohButton(
            key: const ValueKey('mm-check'),
            size: SpekoohButtonSize.sm,
            variant: SpekoohButtonVariant.outline,
            onPressed: _checking ? null : () => _check(),
            child: _checking
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(l10n.mobileMoneyCheckButton),
          ),
        ],
      ),
    );
  }
}

class _CopyRow extends StatelessWidget {
  const _CopyRow({required this.label, required this.value, required this.onCopy});

  final String label;
  final String value;
  final ValueChanged<String>? onCopy;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text('$label ', style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 12, color: AppColors.textSecondary)),
          Flexible(
            child: SelectableText(value, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
          ),
          if (onCopy != null)
            IconButton(
              visualDensity: VisualDensity.compact,
              iconSize: 14,
              tooltip: MaterialLocalizations.of(context).copyButtonLabel,
              onPressed: () => onCopy!(value),
              icon: Icon(LucideIcons.copy, color: Accent.deep),
            ),
        ],
      ),
    );
  }
}
