import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../ads/rewarded_ad_controller.dart';
import '../../data/api_client.dart';
import '../../data/auth_session.dart';
import '../../data/offline_papers_store.dart';
import '../../data/offline_slots_policy.dart';
import '../../data/repositories/papers_repository.dart';
import '../../data/repositories/payments_repository.dart';
import '../../data/repositories/profile_repository.dart';
import '../../data/repository_locator.dart';
import '../../l10n/app_localizations.dart';
import '../../models/exam_taxonomy.dart';
import '../../models/mobile_money.dart';
import '../../models/paper_entry.dart';
import '../../sheets/auth_sheet.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/report_covers.dart';
import '../../widgets/paper_summary_card.dart';
import '../../widgets/payments_test_mode_notice.dart';
import '../../widgets/mobile_money_pay.dart';
import '../../widgets/phone_number_field.dart';
import '../../widgets/spekooh_badge.dart';
import '../../widgets/spekooh_button.dart';
import '../../widgets/spekooh_banner.dart';
import '../../widgets/spekooh_loader.dart';
import 'chat_screen.dart';
import 'papers_screen.dart';
import 'marking_guide_screen.dart';
import 'report_viewer_screen.dart';
import '../../theme/accent.dart';

/// Reports have no Subject taxonomy (subjectTitle is null/absent), so
/// without this guard the title duplicated the exam type: "Internship
/// Report, Internship Report 2022".
String _paperTitle({required String? subjectTitle, required String examTypeLabel, required int year}) {
  if (subjectTitle == null || subjectTitle == examTypeLabel) return '$examTypeLabel $year';
  return '$subjectTitle, $examTypeLabel $year';
}

/// Ported from ui_kits/spekooh-app/PaperDetailScreen.jsx. Pushed as a
/// full-screen overlay when a paper is tapped in PapersScreen's paper list.
class PaperDetailScreen extends StatefulWidget {
  PaperDetailScreen({
    super.key,
    this.paper,
    this.paperEntry,
    this.onOpenPaywall,
    PapersRepository? repository,
    ProfileRepository? profileRepository,
    PaymentsRepository? paymentsRepository,
    RewardedAdController? adController,
    this.ussdLauncher = launchUssdDialer,
  })  : repository = repository ?? RepositoryLocator.instance.papers,
        profileRepository = profileRepository ?? RepositoryLocator.instance.profile,
        paymentsRepository = paymentsRepository ?? RepositoryLocator.instance.payments,
        adController = adController ?? RewardedAdController.instance;

  /// Set when opened from Papers' full taxonomy drill-down — carries the
  /// resolved category/examType/subject alongside the real entry.
  final PaperSelection? paper;

  /// Set when opened from a simpler entry point (e.g. Home's featured-paper
  /// card) that only has the raw submission, not the full taxonomy chain.
  final PaperEntry? paperEntry;

  /// Opens the real PaywallSheet (RootShell._openPaywall) — threaded down
  /// so ChatScreen can offer it once a student's free daily AI chat quota
  /// runs out (see PaperChatView's own 429/upgrade_required). Null in
  /// tests that don't exercise that path.
  final VoidCallback? onOpenPaywall;

  final PapersRepository repository;

  /// Used only to check isPlusSubscriber for the offline-download slots
  /// cap (see confirmOfflineSlotAvailable) — kept as its own injectable
  /// param, separate from [repository], rather than reaching into
  /// RepositoryLocator.instance directly at save-time.
  final ProfileRepository profileRepository;

  /// Mobile money paid by USSD: which operators are on, and polling a
  /// pending payment until staff confirm it (see widgets/mobile_money_pay).
  final PaymentsRepository paymentsRepository;

  /// Opens the phone's dialer pre-filled with a USSD code. Injectable so
  /// tests never touch the real url_launcher.
  final UssdLauncher ussdLauncher;

  /// Drives the "Watch ad for +1 view" button shown once the daily free
  /// view limit blocks this paper (see [_viewError]). Injectable so widget
  /// tests can fake a reward without touching the real AdMob SDK.
  final RewardedAdController adController;

  @override
  State<PaperDetailScreen> createState() => _PaperDetailScreenState();
}

class _PaperDetailScreenState extends State<PaperDetailScreen> {
  late Future<PaperEntry?> _detail;
  bool _unlocking = false;
  int? _unlockedAmount;
  bool _viewBlocked = false;
  bool _watchingAd = false;
  final _redeemController = TextEditingController();
  bool _showRedeemField = false;
  bool _savingOffline = false;
  bool _unlockingDownload = false;

  // Real, owner-reported fix (2026-09-11): these two unlock actions were
  // silently sending a fake '000000000' phone_number to the real MoMo/
  // Orange Money charge attempt — no field ever asked the contributor for
  // their real number. Separate controllers/errors since the two actions
  // (marking-guide unlock, exam-paper download unlock) are independent
  // purchases that can both be visible on the same exam paper at once.
  final _guidePhoneController = TextEditingController();
  final _downloadPhoneController = TextEditingController();
  String? _guidePhoneError;
  String? _downloadPhoneError;

  // Mobile money by USSD. Off until the server says it's on; then each of
  // the two purchases on this screen picks an operator and, once started,
  // shows its pending payment instead of the pay form.
  MobileMoneyConfig _mobileMoney = MobileMoneyConfig.off;
  MobileMoneyOperator? _guideOperator;
  MobileMoneyOperator? _downloadOperator;
  MobileMoneyPayment? _guidePending;
  MobileMoneyPayment? _downloadPending;
  static const _guidePurpose = 'PAPER_UNLOCK';
  static const _downloadPurpose = 'PAPER_DOWNLOAD';

  int? get _entryId => widget.paper?.entry.id ?? widget.paperEntry?.id;

  @override
  void initState() {
    super.initState();
    final id = _entryId;
    if (id == null) {
      _detail = Future.value(null);
    } else {
      _detail = widget.repository.getPaperDetail(id).then((full) {
        _recordView(id);
        return full;
      });
      _loadMobileMoney(id);
    }
  }

  Future<void> _loadMobileMoney(int paperId) async {
    try {
      final config = await widget.paymentsRepository.getMobileMoneyConfig();
      if (!mounted || !config.enabled) return;
      final guidePending = await widget.paymentsRepository.findPendingPayment(paperId: paperId, purpose: _guidePurpose);
      final downloadPending = await widget.paymentsRepository.findPendingPayment(paperId: paperId, purpose: _downloadPurpose);
      if (!mounted) return;
      setState(() {
        _mobileMoney = config;
        _guidePending = guidePending;
        _downloadPending = downloadPending;
        if (config.options.length == 1) {
          _guideOperator = config.options.single.operator;
          _downloadOperator = config.options.single.operator;
        }
      });
    } catch (_) {
      // Can't reach the config: the screen keeps the existing pay form.
    }
  }

  /// The operator to pay with, or null when mobile money is off. Falls back
  /// to a guess from the phone number when the student didn't tap a chip.
  MobileMoneyOperator? _operatorFor(MobileMoneyOperator? picked, String phone) {
    if (!_mobileMoney.enabled) return null;
    final available = _mobileMoney.options.map((o) => o.operator).toSet();
    if (picked != null && available.contains(picked)) return picked;
    final guess = MobileMoneyOperator.guessFromPhone(phone);
    if (guess != null && available.contains(guess)) return guess;
    return available.length == 1 ? available.single : null;
  }

  /// A payment was just started: open the dialer right away (Android), the
  /// panel that replaces the form keeps the manual steps as a fallback.
  Future<void> _startDialer(MobileMoneyPayment payment) async {
    if (!canOpenUssdDialer || payment.ussdCode.isEmpty) return;
    await widget.ussdLauncher(payment.ussdCode);
  }

  void _onMobileMoneySettled(int paperId, MobileMoneyPayment payment, {required bool isGuide}) {
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      if (isGuide) {
        _guidePending = null;
        if (payment.status == MobileMoneyStatus.success) _unlockedAmount = payment.amountFcfa;
      } else {
        _downloadPending = null;
      }
      _detail = widget.repository.getPaperDetail(paperId);
    });
    final message = payment.status == MobileMoneyStatus.success
        ? l10n.mobileMoneyConfirmed
        : l10n.mobileMoneyRejected(payment.failureReason);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _redeemController.dispose();
    _guidePhoneController.dispose();
    _downloadPhoneController.dispose();
    super.dispose();
  }

  Future<void> _recordView(int paperId) async {
    try {
      await widget.repository.recordView(paperId);
      if (mounted) setState(() => _viewBlocked = false);
    } on PaywallException catch (_) {
      if (mounted) setState(() => _viewBlocked = true);
    } catch (_) {
      // View-tracking failing shouldn't block reading the detail page.
    }
  }

  Future<void> _watchAdForView(int paperId) async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _watchingAd = true);
    try {
      final earned = await widget.adController.showAd();
      if (!earned) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.adNotCompletedError)));
        return;
      }
      await widget.repository.recordAdWatch();
      await _recordView(paperId);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.adLoadError(apiErrorDetail(e) ?? l10n.authErrorUnknown))));
    } finally {
      if (mounted) setState(() => _watchingAd = false);
    }
  }

  Future<void> _unlock(int paperId) async {
    final l10n = AppLocalizations.of(context)!;
    final phone = _guidePhoneController.text.trim();
    if (phone.isEmpty) {
      setState(() => _guidePhoneError = l10n.paywallEnterPhoneError);
      return;
    }
    final operator = _operatorFor(_guideOperator, phone);
    if (_mobileMoney.enabled && operator == null) {
      setState(() => _guidePhoneError = l10n.mobileMoneyChooseOperator);
      return;
    }
    setState(() {
      _unlocking = true;
      _guidePhoneError = null;
    });
    try {
      final result = await widget.repository.unlockPaper(
        paperId,
        phoneNumber: phone,
        redeemCode: _redeemController.text.trim().isEmpty ? null : _redeemController.text.trim(),
        operator: operator,
      );
      final pending = result.pendingPayment;
      if (pending != null) {
        if (mounted) setState(() => _guidePending = pending);
        await _startDialer(pending);
        return;
      }
      if (mounted) {
        setState(() {
          _unlockedAmount = result.amountPaid;
          // Refetch so requiresUnlock/isUnlocked reflect the payment that
          // just succeeded — without this, a just-paid gated report kept
          // showing "locked" (or a free-tier report kept hiding Save
          // offline behind the unlock hint) until the screen was reopened.
          _detail = widget.repository.getPaperDetail(paperId);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.unlockFailedError(apiErrorDetail(e) ?? l10n.authErrorUnknown))));
      }
    } finally {
      if (mounted) setState(() => _unlocking = false);
    }
  }

  /// Exam papers only — a separate, smaller purchase from [_unlock] above:
  /// unlocks downloading/saving the file (viewing in-app stays free either
  /// way). See PaperEntry.paperDownloadUnlocked's docstring.
  Future<void> _unlockDownload(int paperId) async {
    final l10n = AppLocalizations.of(context)!;
    final phone = _downloadPhoneController.text.trim();
    if (phone.isEmpty) {
      setState(() => _downloadPhoneError = l10n.paywallEnterPhoneError);
      return;
    }
    final operator = _operatorFor(_downloadOperator, phone);
    if (_mobileMoney.enabled && operator == null) {
      setState(() => _downloadPhoneError = l10n.mobileMoneyChooseOperator);
      return;
    }
    setState(() {
      _unlockingDownload = true;
      _downloadPhoneError = null;
    });
    try {
      final result = await widget.repository.unlockPaperDownload(paperId, phoneNumber: phone, operator: operator);
      final pending = result.pendingPayment;
      if (pending != null) {
        if (mounted) setState(() => _downloadPending = pending);
        await _startDialer(pending);
        return;
      }
      if (mounted) {
        // Refetch so paperDownloadUnlocked reflects the payment that just
        // succeeded — same reasoning as _unlock's refetch above.
        setState(() => _detail = widget.repository.getPaperDetail(paperId));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.unlockFailedError(apiErrorDetail(e) ?? l10n.authErrorUnknown))));
      }
    } finally {
      if (mounted) setState(() => _unlockingDownload = false);
    }
  }

  /// Both reports and exam papers render in-app here (ReportViewerScreen —
  /// genuinely generic despite the name) instead of handing off to the OS's
  /// own PDF/photo app: that handoff is exactly what would let someone
  /// "view for free" and just use the OS's own Save option, defeating
  /// "free to view, paid to download" (owner decision, extended to exam
  /// papers 2026-08-28 — see PaperEntry.paperDownloadUnlocked). An already
  /// paid-and-saved-offline copy is still reachable later — just not from
  /// this in-app viewer — via Home's "Ready offline" section, which opens
  /// the real local file through the OS (legitimate once actually bought).
  void _openReportViewer(String title, String fileUrl) {
    Navigator.of(context).push(MaterialPageRoute(builder: (context) => ReportViewerScreen(title: title, fileUrl: fileUrl)));
  }

  Future<void> _toggleOffline({required int paperId, required String title, required String subtitle, required String? fileUrl}) async {
    final l10n = AppLocalizations.of(context)!;
    final store = OfflinePapersStore.instance;
    if (store.isSaved(paperId)) {
      await store.remove(paperId);
      return;
    }
    // Owner decision (2026-09-06): saving a paper/report offline now
    // requires a real account too — OfflinePapersStore itself has no auth
    // concept at all (it's pure local disk), so this is the one place that
    // has to enforce it. Same inline-AuthSheet pattern as _openChat.
    if (!AuthSession.instance.isLoggedIn) {
      final loggedIn = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => const AuthSheet(),
      );
      if (loggedIn != true || !mounted) return;
    }
    final canSave = await confirmOfflineSlotAvailable(
      context,
      currentCount: store.papers.length,
      profileRepository: widget.profileRepository,
      errorMessage: (l10n) => l10n.offlineSlotsFullPapersError(kMaxOfflineSlots),
    );
    if (!canSave || !mounted) return;
    setState(() => _savingOffline = true);
    try {
      await store.save(paperId: paperId, title: title, subtitle: subtitle, fileUrl: fileUrl);
    } on NoOfflineFileAvailableError {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.noScannedFileYet)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.offlineSaveError(apiErrorDetail(e) ?? l10n.authErrorUnknown))));
    } finally {
      if (mounted) setState(() => _savingOffline = false);
    }
  }

  /// Chat requires a real (non-guest) login — apps.ai.views.PaperChatView
  /// is IsAuthenticated-only, see that class's own doc comment for why.
  /// Shows the real AuthSheet inline rather than threading yet another
  /// onLogin callback through from RootShell: AuthSession is a shared
  /// singleton ChangeNotifier, so a real login here is immediately visible
  /// to the rest of the app (Home, etc.) without this screen needing to
  /// coordinate that itself.
  Future<void> _openChat(int paperId, String title) async {
    if (!AuthSession.instance.isLoggedIn) {
      final loggedIn = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => const AuthSheet(),
      );
      if (loggedIn != true || !mounted) return;
    }
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ChatScreen(paperId: paperId, paperTitle: title, repository: widget.repository, onOpenPaywall: widget.onOpenPaywall)),
    );
  }

  Future<void> _openReportDialog(int paperId) async {
    final l10n = AppLocalizations.of(context)!;
    final result = await showDialog<({String reason, String details})>(
      context: context,
      builder: (context) => _ReportPaperDialog(paperId: paperId),
    );
    if (result == null || !mounted) return;
    try {
      await widget.repository.reportPaper(paperId, reason: result.reason, details: result.details);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.reportThanksMessage)),
        );
      }
    } on AlreadyReportedException catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.alreadyReportedMessage)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.reportSendError(apiErrorDetail(e) ?? l10n.authErrorUnknown))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final selection = widget.paper;
    final entry = selection?.entry ?? widget.paperEntry;
    if (entry == null) {
      return Scaffold(
        backgroundColor: AppColors.surfaceBg,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.screenPad),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(LucideIcons.fileText, size: 40, color: AppColors.textTertiary),
                  const SizedBox(height: AppSpacing.space3),
                  Text(l10n.noPaperSelectedTitle, style: TextStyle(fontFamily: plusJakartaSansFamily, fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.textPrimary)),
                  const SizedBox(height: 4),
                  Text(l10n.noPaperSelectedBody,
                      textAlign: TextAlign.center, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 12, color: AppColors.textSecondary)),
                  const SizedBox(height: AppSpacing.space4),
                  SpekoohButton(size: SpekoohButtonSize.sm, onPressed: () => Navigator.of(context).pop(), child: Text(l10n.backButton)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // Academic reports (theses, internship reports, mémoires) have no MCQ
    // questions at all, unlike exam papers' marking guides — the MCQ
    // disclaimer banner below only makes sense for the latter.
    final isReport = entry.isReport || selection?.category.key == ExamCategoryKey.reports;
    final title = selection != null
        ? _paperTitle(
            subjectTitle: selection.subject?.title,
            examTypeLabel: '${selection.examType.name}${selection.track != null ? ' ${selection.track}' : ''}',
            year: entry.year,
          )
        : _paperTitle(subjectTitle: entry.subjectTitle, examTypeLabel: entry.examTypeName ?? 'Paper', year: entry.year);
    final meta = selection != null
        ? [
            selection.category.title,
            if (selection.system != null) (selection.system == ExamSystem.francophone ? 'Francophone' : 'Anglophone'),
          ].join(' · ')
        : (entry.track.isNotEmpty ? entry.track : '');

    return Scaffold(
      backgroundColor: AppColors.surfaceBg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenPad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppSpacing.space2),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(onTap: () => Navigator.of(context).pop(), child: const Padding(padding: EdgeInsets.only(top: 2), child: Icon(LucideIcons.chevronLeft))),
                  const SizedBox(width: AppSpacing.space2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: TextStyle(fontFamily: plusJakartaSansFamily, fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.textPrimary)),
                        Text(meta, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 11, color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                  SpekoohBadge(text: entry.isPublished ? l10n.publishedStatus : l10n.paperUnderReview, tone: SpekoohBadgeTone.neutral),
                  IconButton(
                    tooltip: l10n.reportTooltip,
                    icon: const Icon(LucideIcons.flag, size: 20, color: AppColors.textSecondary),
                    onPressed: () => _openReportDialog(entry.id),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.space4),
              FutureBuilder<PaperEntry?>(
                future: _detail,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(padding: EdgeInsets.symmetric(vertical: 48), child: SpekoohLoader());
                  }
                  final detail = snapshot.data;
                  final fileUrl = detail?.fileUrl;
                  // Owner decision: PhD/Master's-tier reports require payment
                  // even to view; every other report is free to view but
                  // still requires a real unlock to download — see the
                  // Download-access card below, which drives both gates
                  // through the same PaperUnlock the marking-guide flow uses.
                  final isReport = detail?.categoryKey == 'reports' || selection?.category.key == ExamCategoryKey.reports;
                  final locked = isReport && (detail?.requiresUnlock ?? false);
                  // Real bug found live (2026-09-12, alongside the report
                  // daily-limit fix): _viewBlocked already drove the
                  // warning banner + "Watch ad" button further down this
                  // screen, but the "Open scanned paper" button below was
                  // rendered completely independent of it — a student past
                  // their daily limit could still open the full file
                  // anyway. Reports are never subject to this limit at all
                  // (backend: apps.papers.services.record_paper_view), so
                  // this only ever applies to real exam papers.
                  final viewLimitLocked = _viewBlocked && !isReport;
                  final downloadUnlocked = detail?.isUnlocked ?? false;
                  // Exam papers only (owner decision, 2026-08-28): a
                  // separate, smaller purchase from the marking guide —
                  // free to view in-app, paid to download. Reports keep
                  // using downloadUnlocked above; this is irrelevant to them.
                  final paperDownloadUnlocked = detail?.paperDownloadUnlocked ?? true;
                  final paperDownloadPrice = detail?.paperDownloadPriceFcfa ?? 0;
                  // Branded default cover art (owner-supplied) — a submitted
                  // report's file has no cover page of its own, so this is
                  // shown in its place, in both the locked and unlocked
                  // states, above the existing message/button content.
                  final reportTypeName = selection?.examType.name ?? detail?.examTypeName ?? entry.examTypeName;
                  final reportCoverAsset = isReport && reportTypeName != null ? reportCoverAssetFor(reportTypeName) : null;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(minHeight: 140),
                        decoration: BoxDecoration(color: AppColors.surfaceCard, borderRadius: BorderRadius.circular(18), boxShadow: AppShadows.card),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Fixed height, not the source's full ~0.707
                            // document aspect ratio — a full-bleed page
                            // reproduction at card width would balloon this
                            // card past a screen's height (same class of bug
                            // fixed elsewhere this session for the grids).
                            if (reportCoverAsset != null) SizedBox(height: 160, width: double.infinity, child: Image.asset(reportCoverAsset, fit: BoxFit.cover)),
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Center(
                                child: locked
                                    ? Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(LucideIcons.lock, size: 28, color: AppColors.textSecondary),
                                  const SizedBox(height: AppSpacing.space2),
                                  Text(l10n.reportLockedTitle, textAlign: TextAlign.center, style: TextStyle(fontFamily: plusJakartaSansFamily, fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.textPrimary)),
                                  const SizedBox(height: 4),
                                  Text(l10n.reportLockedMessage, textAlign: TextAlign.center, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 12, color: AppColors.textSecondary)),
                                ],
                              )
                            : fileUrl == null
                            ? Text(l10n.noScannedFileYet, textAlign: TextAlign.center, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 13, color: AppColors.textTertiary))
                            : viewLimitLocked
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(LucideIcons.lock, size: 28, color: AppColors.textSecondary),
                                  const SizedBox(height: AppSpacing.space2),
                                  Text(l10n.paperViewLimitLockedTitle, textAlign: TextAlign.center, style: TextStyle(fontFamily: plusJakartaSansFamily, fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.textPrimary)),
                                  const SizedBox(height: 4),
                                  // The full explanation + the real "Watch
                                  // ad"/upgrade action live in the banner
                                  // further down this screen — this is
                                  // deliberately just the locked state,
                                  // not a second copy of that CTA.
                                  Text(l10n.paywallBlockedMessage, textAlign: TextAlign.center, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 12, color: AppColors.textSecondary)),
                                ],
                              )
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(LucideIcons.fileText, size: 28, color: AppColors.textSecondary),
                                  const SizedBox(height: AppSpacing.space2),
                                  SpekoohButton(
                                    size: SpekoohButtonSize.sm,
                                    // Exam papers now render in-app too
                                    // (ReportViewerScreen — genuinely
                                    // generic despite the name), not a
                                    // handoff to the OS's own PDF/photo app:
                                    // that handoff is exactly what let
                                    // someone "view for free" and use the
                                    // OS's own Save option, before a real
                                    // download purchase existed for exam
                                    // papers to gate against.
                                    onPressed: () => _openReportViewer(title, fileUrl),
                                    child: Text(isReport ? l10n.viewButton : l10n.openScannedPaper),
                                  ),
                                  // path_provider has no meaningful web implementation, and
                                  // web isn't the ship target (spec §6) — mobile-only.
                                  if (!kIsWeb) ...[
                                    const SizedBox(height: AppSpacing.space2),
                                    if (isReport && !downloadUnlocked)
                                      Text(l10n.unlockToDownloadHint, textAlign: TextAlign.center, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 11, color: AppColors.textTertiary))
                                    else if (!isReport && !paperDownloadUnlocked)
                                      // Exam papers have no separate
                                      // "download" card below (that one's
                                      // the marking guide) — the unlock
                                      // action lives right here instead.
                                      _downloadPending != null
                                      ? MobileMoneyPendingPanel(
                                          payment: _downloadPending!,
                                          repository: widget.paymentsRepository,
                                          launcher: widget.ussdLauncher,
                                          onSettled: (p) => _onMobileMoneySettled(entry.id, p, isGuide: false),
                                        )
                                      : Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const PaymentsTestModeNotice(),
                                          if (_mobileMoney.enabled) ...[
                                            MobileMoneyOperatorPicker(
                                              options: _mobileMoney.options,
                                              selected: _downloadOperator,
                                              onSelected: (op) => setState(() => _downloadOperator = op),
                                            ),
                                            const SizedBox(height: AppSpacing.space2),
                                          ],
                                          PhoneNumberField(controller: _downloadPhoneController, error: _downloadPhoneError),
                                          const SizedBox(height: AppSpacing.space2),
                                          SpekoohButton(
                                            size: SpekoohButtonSize.sm,
                                            onPressed: _unlockingDownload ? null : () => _unlockDownload(entry.id),
                                            child: _unlockingDownload
                                                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                                : Text(l10n.unlockDownloadButton(paperDownloadPrice)),
                                          ),
                                        ],
                                      )
                                    else
                                      ListenableBuilder(
                                        listenable: OfflinePapersStore.instance,
                                        builder: (context, _) {
                                          final saved = OfflinePapersStore.instance.isSaved(entry.id);
                                          return GestureDetector(
                                            onTap: _savingOffline
                                                ? null
                                                : () => _toggleOffline(paperId: entry.id, title: title, subtitle: meta, fileUrl: fileUrl),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (_savingOffline)
                                                  const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                                else
                                                  Icon(saved ? LucideIcons.checkCircle : LucideIcons.download, size: 14, color: saved ? AppColors.green600 : Accent.deep),
                                                const SizedBox(width: 6),
                                                Text(
                                                  saved ? l10n.offlineSaved : l10n.saveOffline,
                                                  style: TextStyle(
                                                    fontFamily: plusJakartaSansFamily,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                    color: saved ? AppColors.green600 : Accent.deep,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                      ),
                                  ],
                                ],
                              ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.space3),
                      // Never asked for a paywalled report — `locked` here
                      // is exactly the same user_can_view_file gate
                      // apps.ai.views.PaperSummaryView applies server-side
                      // (see PaperEntry.requiresUnlock's own doc comment),
                      // so there's no 402 state for this widget to handle.
                      // Its own top margin is conditional on it actually
                      // having something to show — see the widget itself.
                      if (detail != null && !locked) PaperSummaryCard(paperId: entry.id, repository: widget.repository),
                      // Chat shares the exact same view gate as the summary
                      // card above (and PaperChatView server-side) — never
                      // offered for a paper the caller can't view yet.
                      if (detail != null && !locked) ...[
                        const SizedBox(height: AppSpacing.space3),
                        SpekoohButton(
                          size: SpekoohButtonSize.sm,
                          variant: SpekoohButtonVariant.secondary,
                          onPressed: () => _openChat(entry.id, title),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(LucideIcons.messageCircle, size: 14),
                              const SizedBox(width: 6),
                              Text(l10n.chatEntryButtonLabel),
                            ],
                          ),
                        ),
                      ],
                      if (detail != null && detail.examBoard.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.space3),
                          child: Text(l10n.examBoardLabel(detail.examBoard), style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 12, color: AppColors.textSecondary)),
                        ),
                      if (_viewBlocked) ...[
                        SpekoohBanner(tone: SpekoohBannerTone.blue, icon: const Icon(LucideIcons.lock), message: l10n.paywallBlockedMessage),
                        const SizedBox(height: AppSpacing.space2),
                        // google_mobile_ads has no web implementation — this
                        // affordance only appears on mobile builds, not the
                        // flutter build web target this app is dev-tested on.
                        if (!kIsWeb)
                          SpekoohButton(
                            size: SpekoohButtonSize.sm,
                            onPressed: _watchingAd ? null : () => _watchAdForView(entry.id),
                            child: _watchingAd
                                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                : Text(l10n.watchAdForView),
                          ),
                        const SizedBox(height: AppSpacing.space3),
                      ],
                      // A published exam paper can genuinely have no guide
                      // yet (publishing no longer waits on the instructor
                      // pipeline — see PaperEntry.hasMarkingGuide). Never
                      // offer to sell one that doesn't exist: no lock icon,
                      // no unlock button, no redeem code field, just an
                      // honest "not available yet" state.
                      if (!isReport && !(detail?.hasMarkingGuide ?? false))
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(color: AppColors.surfaceCard, borderRadius: BorderRadius.circular(18), boxShadow: AppShadows.card),
                          child: Row(
                            children: [
                              const Icon(LucideIcons.clock, size: 18, color: AppColors.textSecondary),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(l10n.markingGuideTitle, style: TextStyle(fontFamily: plusJakartaSansFamily, fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.textPrimary)),
                                    Text(l10n.markingGuideNotYetAvailable, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 12, color: AppColors.textSecondary)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(color: AppColors.surfaceCard, borderRadius: BorderRadius.circular(18), boxShadow: AppShadows.card),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(isReport ? l10n.reportDownloadTitle : l10n.markingGuideTitle, style: TextStyle(fontFamily: plusJakartaSansFamily, fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.textPrimary)),
                                        Text(isReport ? l10n.reportDownloadSubtitle : l10n.markingGuideSubtitle, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 12, color: AppColors.textSecondary)),
                                      ],
                                    ),
                                  ),
                                  Icon(_unlockedAmount != null || downloadUnlocked ? LucideIcons.unlock : LucideIcons.lock, size: 18),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (_unlockedAmount != null || downloadUnlocked) ...[
                                Text(
                                  _unlockedAmount != null ? l10n.unlockedForAmount(_unlockedAmount!) : l10n.alreadyUnlocked,
                                  style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 13, color: AppColors.green600, fontWeight: FontWeight.w600),
                                ),
                                // Reports have no marking-guide concept at
                                // all (see PaperEntry.hasMarkingGuide's own
                                // comment) — "unlocked" there just means
                                // the report's own file (handled elsewhere
                                // on this screen) is now downloadable.
                                if (!isReport) ...[
                                  const SizedBox(height: 10),
                                  SpekoohButton(
                                    size: SpekoohButtonSize.sm,
                                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                                      builder: (context) => MarkingGuideScreen(
                                        paperId: entry.id,
                                        paperTitle: title,
                                        repository: widget.repository,
                                        profileRepository: widget.profileRepository,
                                      ),
                                    )),
                                    child: Text(l10n.markingGuideViewButton),
                                  ),
                                ],
                              ] else if (_guidePending != null) ...[
                                MobileMoneyPendingPanel(
                                  payment: _guidePending!,
                                  repository: widget.paymentsRepository,
                                  launcher: widget.ussdLauncher,
                                  onSettled: (p) => _onMobileMoneySettled(entry.id, p, isGuide: true),
                                ),
                              ] else ...[
                                const PaymentsTestModeNotice(),
                                if (_mobileMoney.enabled) ...[
                                  MobileMoneyOperatorPicker(
                                    options: _mobileMoney.options,
                                    selected: _guideOperator,
                                    onSelected: (op) => setState(() => _guideOperator = op),
                                  ),
                                  const SizedBox(height: 10),
                                ],
                                PhoneNumberField(controller: _guidePhoneController, error: _guidePhoneError),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    SpekoohButton(
                                      size: SpekoohButtonSize.sm,
                                      onPressed: _unlocking ? null : () => _unlock(entry.id),
                                      child: _unlocking ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : Text(l10n.unlockButton),
                                    ),
                                    const SizedBox(width: 12),
                                    GestureDetector(
                                      onTap: () => setState(() => _showRedeemField = !_showRedeemField),
                                      child: Text(l10n.haveRedeemCode, style: TextStyle(fontFamily: plusJakartaSansFamily, color: Accent.deep, fontWeight: FontWeight.w700, fontSize: 12)),
                                    ),
                                  ],
                                ),
                                if (_showRedeemField) ...[
                                  const SizedBox(height: 10),
                                  TextField(
                                    controller: _redeemController,
                                    decoration: InputDecoration(hintText: l10n.redeemCodeHint, isDense: true, border: const OutlineInputBorder()),
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
              if (!isReport) ...[
                const SizedBox(height: AppSpacing.space4),
                SpekoohBanner(
                  tone: SpekoohBannerTone.blue,
                  icon: const Icon(LucideIcons.info),
                  message: l10n.mcqDisclaimer,
                ),
              ],
              const SizedBox(height: AppSpacing.space6),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mirrors backend PaperFlagReason (see paperFlagReasonKeys) with real
/// localized labels — the map itself can't be a compile-time const since
/// AppLocalizations needs a BuildContext, so this is a function instead.
Map<String, String> _reasonLabels(AppLocalizations l10n) => {
      'WRONG_ANSWERS': l10n.reasonWrongAnswers,
      'POOR_QUALITY': l10n.reasonPoorQuality,
      'WRONG_SUBJECT': l10n.reasonWrongSubject,
      'DUPLICATE': l10n.reasonDuplicate,
      'COPYRIGHT': l10n.reasonCopyright,
      'OTHER': l10n.reasonOther,
    };

/// Pick a reason (mirrors backend PaperFlagReason) + optional free-text
/// details. Pops null on cancel, or the selected (reason, details) record
/// on submit.
class _ReportPaperDialog extends StatefulWidget {
  const _ReportPaperDialog({required this.paperId});
  final int paperId;

  @override
  State<_ReportPaperDialog> createState() => _ReportPaperDialogState();
}

class _ReportPaperDialogState extends State<_ReportPaperDialog> {
  String _reason = paperFlagReasonKeys.first;
  final _detailsController = TextEditingController();

  @override
  void dispose() {
    _detailsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final reasonLabels = _reasonLabels(l10n);
    return AlertDialog(
      title: Text(l10n.reportDialogTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _reason,
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.reportWhatsWrong, isDense: true),
            items: reasonLabels.entries
                .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                .toList(),
            onChanged: (value) {
              if (value != null) setState(() => _reason = value);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _detailsController,
            decoration: InputDecoration(labelText: l10n.reportDetailsOptional, isDense: true, border: const OutlineInputBorder()),
            maxLines: 3,
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.cancelButton)),
        TextButton(
          onPressed: () => Navigator.of(context).pop((reason: _reason, details: _detailsController.text.trim())),
          child: Text(l10n.submitButton),
        ),
      ],
    );
  }
}
