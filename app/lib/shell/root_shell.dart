import 'package:flutter/material.dart';
import '../data/auth_session.dart';
import '../data/repository_locator.dart';
import '../l10n/app_localizations.dart';
import '../models/pamphlet.dart';
import '../sheets/auth_sheet.dart';
import '../sheets/pamphlet_sheet.dart';
import '../sheets/paywall_sheet.dart';
import '../sheets/terms_update_dialog.dart';
import '../theme/app_colors.dart';
import '../widgets/account_required_view.dart';
import '../widgets/ai_assistant_fab.dart';
import '../widgets/bottom_nav.dart';
import '../screens/notes/notes_screen.dart';
import '../screens/forum/forum_screen.dart';
import '../screens/home/home_screen.dart';
import '../screens/home/logged_in_home_screen.dart';
import '../screens/notifications/notifications_screen.dart';
import '../screens/papers/paper_detail_screen.dart';
import '../screens/papers/papers_screen.dart';
import '../screens/profile/transaction_history_screen.dart';
import '../screens/profile/profile_screen.dart';
import '../screens/quizzes/quizzes_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../screens/shop/qr_vault_screen.dart';
import '../screens/shop/shop_screen.dart';
import '../screens/submit/submit_screen.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Single source of truth for cross-screen state: which bottom tab is
/// active, and whether the user is "logged in" (a local boolean flipped by
/// the Settings screen's Log in button — no real auth yet). Overlay screens
/// (Settings, Profile, Notifications, Notes, Shop, PaperDetail) are reached
/// via plain `Navigator.push` from wherever their entry-point CTA lives, not
/// routed through this shell — see the navigation-graph stage for those.
class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => RootShellState();
}

class RootShellState extends State<RootShell> {
  int _activeTab = 0;
  bool _isLoggedIn = false;

  // So the hardware/system back button can be offered to the Papers tab's
  // own taxonomy drill-down first -- see PapersScreenState.maybeStepBack.
  final _papersKey = GlobalKey<PapersScreenState>();

  // Terms re-acceptance (see _checkTermsAcceptance): true once this signed-in
  // account is known to have accepted the current version, so the check runs
  // once per sign-in rather than on every auth notification.
  bool _termsSatisfied = false;
  bool _termsCheckRunning = false;

  bool get isLoggedIn => _isLoggedIn;

  /// Widget tests pump SpekoohApp/RootShell to assert on Home/nav content
  /// immediately — the nudge dialog would steal their subsequent taps (e.g.
  /// tapping the Settings icon). Same debug-seam pattern as
  /// AuthSession/LocaleController's debugSetInstance.
  @visibleForTesting
  static bool debugShowContributeNudge = true;

  @override
  void initState() {
    super.initState();
    AuthSession.instance.addListener(_onAuthChanged);
    AuthSession.instance.bootstrap();
    if (debugShowContributeNudge) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showContributeNudge());
    }
  }

  /// Owner ask: nudge contributors to submit accurate papers as soon as they
  /// can, since someone else may need exactly that paper right now. Shown
  /// once per app session (not persisted) — a "don't show again" flag can
  /// follow later if this turns out to feel naggy across repeat sessions.
  void _showContributeNudge() {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.contributeNudgeTitle),
        content: Text(l10n.contributeNudgeBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.contributeNudgeDismiss),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              goToTab(2);
            },
            child: Text(l10n.contributeNudgeCta),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    AuthSession.instance.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() {
    if (!mounted) return;
    final wasSignedOutElsewhere = AuthSession.instance.consumeSignedOutElsewhere();
    setState(() => _isLoggedIn = AuthSession.instance.isLoggedIn);
    if (AuthSession.instance.isLoggedIn) {
      _checkTermsAcceptance();
    } else {
      _termsSatisfied = false; // the next account to sign in gets its own check
    }
    if (wasSignedOutElsewhere) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showSignedOutElsewhereDialog());
    }
  }

  /// Asks the server whether this account has accepted the current Terms of
  /// Service, and if not, blocks with [TermsUpdateDialog] until it accepts or
  /// logs out. The server decides (a bumped TERMS_OF_SERVICE_VERSION makes
  /// every account outstanding again); a failed check never blocks the app,
  /// the next sign-in or launch simply asks again.
  Future<void> _checkTermsAcceptance() async {
    if (_termsSatisfied || _termsCheckRunning) return;
    _termsCheckRunning = true;
    try {
      final repository = RepositoryLocator.instance.profile;
      final status = await repository.getTermsStatus();
      if (!mounted || !AuthSession.instance.isLoggedIn) return;
      if (!status.needsAcceptance) {
        _termsSatisfied = true;
        return;
      }
      await _waitUntilShellIsVisible();
      if (!mounted || !AuthSession.instance.isLoggedIn) return;
      final accepted = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => TermsUpdateDialog(
          version: status.version,
          repository: repository,
          onLogout: () => AuthSession.instance.logout(),
        ),
      );
      if (accepted == true) _termsSatisfied = true;
    } catch (_) {
      // Leave _termsSatisfied false so the next auth change tries again.
    } finally {
      _termsCheckRunning = false;
    }
  }

  /// Signing in notifies listeners while the login sheet is still open, and
  /// the sheet (and any Settings/Profile screen it was opened from) then pops
  /// itself with Navigator.pop, which pops whatever route is on top. A dialog
  /// pushed in between would be the one dismissed, so hold it back until the
  /// shell is the visible route again. Bounded (about 3 s) so an unusual
  /// navigation state can never stop the prompt from appearing.
  Future<void> _waitUntilShellIsVisible() async {
    for (var attempt = 0; attempt < 30; attempt++) {
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent ?? true) return;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  /// Single-active-session enforcement (owner-reported security gap,
  /// 2026-09-18): a later login elsewhere revokes this device's session
  /// immediately (see AuthSession._performRefresh's own comment) -- this is
  /// the real owner's only way to actually notice it happened, rather than
  /// silently landing back on a login screen with no explanation.
  void _showSignedOutElsewhereDialog() {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.signedOutElsewhereTitle),
        content: Text(l10n.signedOutElsewhereBody),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(l10n.doneLabel)),
        ],
      ),
    );
  }

  void goToTab(int index) => setState(() => _activeTab = index);

  /// Flips to the logged-in variant and returns to the Home tab. Called
  /// directly by tests; in the real app it fires via [_onAuthChanged] once
  /// [AuthSheet] completes a real login/register against the backend.
  void login() => setState(() {
        _isLoggedIn = true;
        _activeTab = 0;
      });

  /// Clears the real session (AuthSession.logout()), pops back to the root
  /// tab view, and returns to Home — _onAuthChanged flips _isLoggedIn once
  /// the clear completes, swapping back to the guest Home/screens.
  Future<void> _logout(BuildContext context) async {
    await AuthSession.instance.logout();
    if (context.mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() => _activeTab = 0);
  }

  Future<void> _openAuthSheet(BuildContext context) async {
    final success = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const AuthSheet(),
    );
    if (success == true) {
      login();
      // Dismisses whatever pushed screen (Settings/Profile) this was
      // opened from, returning to Home underneath it. Guarded by canPop()
      // (2026-09-06 fix) — Home/Papers's own guest prompts call this
      // straight from tab-level content, not a pushed screen, and an
      // unconditional pop() there popped RootShell's own single root route
      // instead, breaking navigation entirely.
      if (context.mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
    }
  }

  void _openSettings(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SettingsScreen(
            onLogin: () => _openAuthSheet(context),
            onLogout: () => _logout(context),
            onOpenPaywall: () => _openPaywall(context),
          ),
        ),
      );

  void _openProfile(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ProfileScreen(
            onOpenSettings: () => _openSettings(context),
            onLogin: () => _openAuthSheet(context),
            onOpenPaywall: () => _openPaywall(context),
            onOpenQrVault: () => _openQrVault(context),
            onOpenPayments: () => _openPayments(context),
          ),
        ),
      );

  void _openQrVault(BuildContext context, [int? orderId]) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => QrVaultScreen(initialOrderId: orderId)),
      );

  void _openPayments(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TransactionHistoryScreen()));

  void _openNotes(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => NotesScreen()));

  void _openShop(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ShopScreen(onOpenPamphlet: (pamphlet) => _openPamphletSheet(context, pamphlet))),
      );

  void _openNotifications(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => NotificationsScreen(
            onOpenQrVault: (orderId) => _openQrVault(context, orderId),
            onOpenPayments: () => _openPayments(context),
          )),
      );

  void _openPaperDetail(BuildContext context, [PaperSelection? paper]) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => PaperDetailScreen(paper: paper, onOpenPaywall: () => _openPaywall(context))),
      );

  void _openPaywall(BuildContext context) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => PaywallSheet(),
      );

  Future<void> _openPamphlet(BuildContext context) async {
    final pamphlet = await RepositoryLocator.instance.shop.getFeaturedPamphlet();
    if (!context.mounted) return;
    _openPamphletSheet(context, pamphlet);
  }

  void _openPamphletSheet(BuildContext context, Pamphlet pamphlet) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => PamphletSheet(pamphlet: pamphlet),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // Owner-reported (2026-09-02): the hardware/gesture back button closed
    // the whole app outright while on a non-Home tab — RootShell's route is
    // the first (only) one on the root Navigator, so with nothing left to
    // pop, Android's default behavior is to exit. Real bottom-tab apps
    // (Instagram, Twitter, ...) instead treat "back" as "go to Home" first;
    // only a further back press once already on Home actually exits, which
    // is what canPop: true for that case falls through to.
    return PopScope(
      canPop: _activeTab == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        // On the Papers tab, step back through category -> system -> exam
        // type -> track -> subject -> paper list first (owner-reported: back
        // used to skip straight past all of that to Home). Only once
        // PapersScreenState reports there is nothing left to step back
        // through (or the tab isn't Papers, or a guest is seeing the
        // "log in required" view instead of a real PapersScreen at all) does
        // this fall through to the existing "back goes to Home" behavior.
        if (_activeTab == 1 && (_papersKey.currentState?.maybeStepBack() ?? false)) return;
        goToTab(0);
      },
      child: Scaffold(
        backgroundColor: AppColors.surfaceBg,
        // Owner (2026-09-11, second pass): only the thin crescent directly
        // around the center button — between its own circle and the
        // notch's cut curve — needs to be a real hole, not this Scaffold's
        // flat backgroundColor. extendBody makes body paint behind the bar
        // so that crescent can show it. The first attempt at this (#111)
        // ALSO added a manual Padding(bottom: kBottomNavHeight) here,
        // double-counting: every tab screen already has its own nested
        // Scaffold + bare SafeArea() (bottom defaults to true), which
        // extendBody feeds the bar's real height into via MediaQuery
        // automatically — that's what caused the big dead-space gap on
        // Home (owner screenshot: content ending ~150px above the bar
        // instead of flush against it). No manual padding needed at all;
        // each tab's own SafeArea now does this correctly by itself.
        extendBody: true,
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: _activeTab,
            children: [
              Builder(builder: _buildHomeTab),
              Builder(builder: _buildPapersTab),
              SubmitScreen(),
              Builder(
                builder: (context) => ForumScreen(onOpenNotifications: _isLoggedIn ? () => _openNotifications(context) : null),
              ),
              QuizzesScreen(),
            ],
          ),
        ),
        bottomNavigationBar: BottomNav(
          active: _activeTab,
          onChanged: goToTab,
          items: [
            SpekoohNavItem(icon: const Icon(LucideIcons.home), label: l10n.navHome),
            SpekoohNavItem(icon: const Icon(LucideIcons.fileText), label: l10n.navPapers),
            const SpekoohNavItem(icon: Icon(LucideIcons.upload), center: true),
            SpekoohNavItem(icon: const Icon(LucideIcons.messageCircle), label: l10n.navForum),
            SpekoohNavItem(icon: const Icon(LucideIcons.zap), label: l10n.navQuizzes),
          ],
        ),
        floatingActionButton: _isLoggedIn ? AIAssistantFab(onOpenPaywall: () => _openPaywall(context)) : null,
      ),
    );
  }

  // Owner decision (2026-09-06): viewing a paper/report — the Papers tab's
  // entire purpose — is no longer guest-accessible at all, only
  // contributing one still is (PaperSubmissionViewSet's own permission
  // comment on the backend). A guest never even reaches PapersScreen's own
  // taxonomy drill-down now, rather than getting partway through it and
  // hitting a 401 on the final papers-by-year step.
  Widget _buildPapersTab(BuildContext context) {
    if (!_isLoggedIn) {
      final l10n = AppLocalizations.of(context)!;
      return AccountRequiredView(body: l10n.papersRequireAccountBody, onLogin: () => _openAuthSheet(context));
    }
    return PapersScreen(key: _papersKey, onOpenPaper: (paper) => _openPaperDetail(context, paper));
  }

  Widget _buildHomeTab(BuildContext context) {
    if (_isLoggedIn) {
      return LoggedInHomeScreen(
        onOpenSettings: () => _openSettings(context),
        onOpenProfile: () => _openProfile(context),
        onOpenNotes: () => _openNotes(context),
        onOpenShop: () => _openShop(context),
        onOpenNotifications: () => _openNotifications(context),
        onOpenSubmit: () => goToTab(2),
        onOpenPapers: () => goToTab(1),
        onOpenForum: () => goToTab(3),
        onOpenQuizzes: () => goToTab(4),
        onOpenPaywall: () => _openPaywall(context),
        onOpenQrVaultOrder: (orderId) => _openQrVault(context, orderId),
        onOpenFeaturedPamphlet: (pamphlet) => _openPamphletSheet(context, pamphlet),
      );
    }
    return HomeScreen(
      onOpenSettings: () => _openSettings(context),
      onOpenProfile: () => _openProfile(context),
      onOpenNotes: () => _openNotes(context),
      onOpenShop: () => _openShop(context),
      onOpenSubmit: () => goToTab(2),
      onOpenPamphlet: () => _openPamphlet(context),
      onLogin: () => _openAuthSheet(context),
    );
  }
}
