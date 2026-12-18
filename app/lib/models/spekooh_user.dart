class SpekoohUser {
  const SpekoohUser({
    required this.name,
    required this.joinDate,
    required this.submissionsCount,
    required this.quizzesCount,
    required this.redeemCode,
    required this.redeemCodeSubtitle,
    this.redeemCodeExpiresAt,
    this.trialDaysRemaining = 0,
    this.firstUnlockFreeEligible = false,
    this.isPlusSubscriber = false,
    this.xpBalance = 0,
    this.hasActiveSlotBonus = false,
    this.referralCode = '',
    this.avatarUrl,
    this.email = '',
    this.phoneNumber = '',
    this.accentColors = const [],
  });

  final String name;
  final String joinDate;

  /// Empty means genuinely not set (a guest, or a registered user who
  /// skipped it) — never a fabricated placeholder. Pre-fills the real Edit
  /// profile sheet; see ProfileRepository.updateProfile.
  final String email;
  final String phoneNumber;

  /// The app colour picked in Edit Profile (palette keys: none for Spekooh
  /// gold, one for solid, two for a gradient). See theme/accent.dart.
  final List<String> accentColors;
  final int submissionsCount;
  final int quizzesCount;
  final String redeemCode;
  final String redeemCodeSubtitle;

  /// When the active code stops working (null when there is no active code).
  /// A contributor's one code is upgraded and extended by each newly accepted
  /// paper (apps.credits.services.grant_redeem_code), so this moves.
  final DateTime? redeemCodeExpiresAt;
  final int trialDaysRemaining;
  final bool firstUnlockFreeEligible;

  /// Real Subscription.objects.has_active(user) — lets the home screen tell
  /// "trial ended, never subscribed" apart from "trial ended, already
  /// paying" so the post-trial upsell banner never nags a paying user.
  final bool isPlusSubscriber;

  /// Real XP economy (owner request, 2026-09-11) — see backend
  /// apps.xp.services. xpBalance is a real sum of this account's own
  /// ledger, never a fabricated number; hasActiveSlotBonus reflects a real
  /// redeemed +1 offline-download-slot perk still within its 3-day window.
  final int xpBalance;
  final bool hasActiveSlotBonus;

  /// Null means genuinely no photo set — the profile screen falls back to
  /// an initial-letter avatar, never a fabricated placeholder image.
  final String? avatarUrl;

  /// Shareable code a new signup can enter at registration — the referrer
  /// earns a real credit bonus once the referred user completes their first
  /// paper unlock (see apps.credits.services.award_referral_bonus).
  final String referralCode;
}
