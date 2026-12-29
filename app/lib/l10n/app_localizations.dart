import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_fr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('fr'),
  ];

  /// Bottom nav tab label
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// Bottom nav tab label
  ///
  /// In en, this message translates to:
  /// **'Papers'**
  String get navPapers;

  /// Bottom nav tab label
  ///
  /// In en, this message translates to:
  /// **'Forum'**
  String get navForum;

  /// Bottom nav tab label
  ///
  /// In en, this message translates to:
  /// **'Quizzes'**
  String get navQuizzes;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Account & app'**
  String get settingsSubtitle;

  /// No description provided for @spekoohProTitle.
  ///
  /// In en, this message translates to:
  /// **'Spekooh Pro'**
  String get spekoohProTitle;

  /// No description provided for @spekoohProSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Unlimited paper views · no ads'**
  String get spekoohProSubtitle;

  /// No description provided for @accountSection.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get accountSection;

  /// No description provided for @changePasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Change password'**
  String get changePasswordTitle;

  /// No description provided for @changePasswordSubtitle.
  ///
  /// In en, this message translates to:
  /// **'We\'ll email you a code to confirm it\'s you'**
  String get changePasswordSubtitle;

  /// No description provided for @languageSection.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageSection;

  /// No description provided for @helpSection.
  ///
  /// In en, this message translates to:
  /// **'Help'**
  String get helpSection;

  /// No description provided for @helpFaqTitle.
  ///
  /// In en, this message translates to:
  /// **'FAQ'**
  String get helpFaqTitle;

  /// No description provided for @helpFaqSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Answers to common questions'**
  String get helpFaqSubtitle;

  /// No description provided for @helpSupportTitle.
  ///
  /// In en, this message translates to:
  /// **'Help & support'**
  String get helpSupportTitle;

  /// No description provided for @helpSupportSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Chat with a real person'**
  String get helpSupportSubtitle;

  /// No description provided for @helpWhatsappTitle.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp support'**
  String get helpWhatsappTitle;

  /// No description provided for @helpWhatsappSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Chat with us on WhatsApp'**
  String get helpWhatsappSubtitle;

  /// No description provided for @helpContactTitle.
  ///
  /// In en, this message translates to:
  /// **'Contact us'**
  String get helpContactTitle;

  /// No description provided for @helpContactSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Questions or feedback'**
  String get helpContactSubtitle;

  /// No description provided for @aboutSection.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get aboutSection;

  /// No description provided for @aboutWebsiteTitle.
  ///
  /// In en, this message translates to:
  /// **'Visit our website'**
  String get aboutWebsiteTitle;

  /// No description provided for @aboutPrivacyTitle.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get aboutPrivacyTitle;

  /// No description provided for @logOut.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get logOut;

  /// No description provided for @logIn.
  ///
  /// In en, this message translates to:
  /// **'Log in'**
  String get logIn;

  /// No description provided for @authCreateAccountTitle.
  ///
  /// In en, this message translates to:
  /// **'Create your account'**
  String get authCreateAccountTitle;

  /// No description provided for @authLoginTitle.
  ///
  /// In en, this message translates to:
  /// **'Log in to Spekooh'**
  String get authLoginTitle;

  /// No description provided for @authNameLabel.
  ///
  /// In en, this message translates to:
  /// **'NAME'**
  String get authNameLabel;

  /// No description provided for @authNameHint.
  ///
  /// In en, this message translates to:
  /// **'Your name'**
  String get authNameHint;

  /// No description provided for @authEmailLabel.
  ///
  /// In en, this message translates to:
  /// **'EMAIL'**
  String get authEmailLabel;

  /// No description provided for @authEmailHint.
  ///
  /// In en, this message translates to:
  /// **'you@example.com'**
  String get authEmailHint;

  /// No description provided for @authPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'PASSWORD'**
  String get authPasswordLabel;

  /// No description provided for @authReferralLabel.
  ///
  /// In en, this message translates to:
  /// **'REFERRAL CODE (OPTIONAL)'**
  String get authReferralLabel;

  /// No description provided for @authReferralHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. A1B2C3D4'**
  String get authReferralHint;

  /// No description provided for @authTermsCheckboxLabel.
  ///
  /// In en, this message translates to:
  /// **'I agree to the Terms of Service and Privacy Policy'**
  String get authTermsCheckboxLabel;

  /// No description provided for @authPleaseWait.
  ///
  /// In en, this message translates to:
  /// **'Please wait…'**
  String get authPleaseWait;

  /// No description provided for @authCreateAccountButton.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get authCreateAccountButton;

  /// No description provided for @authLoginButton.
  ///
  /// In en, this message translates to:
  /// **'Log in'**
  String get authLoginButton;

  /// No description provided for @authSwitchToLogin.
  ///
  /// In en, this message translates to:
  /// **'Already have an account? Log in'**
  String get authSwitchToLogin;

  /// No description provided for @authSwitchToRegister.
  ///
  /// In en, this message translates to:
  /// **'New here? Create an account'**
  String get authSwitchToRegister;

  /// No description provided for @authErrorLogin.
  ///
  /// In en, this message translates to:
  /// **'Login failed. Check your email and password.'**
  String get authErrorLogin;

  /// No description provided for @authErrorLoginEmailNotVerified.
  ///
  /// In en, this message translates to:
  /// **'Please verify your email before logging in.'**
  String get authErrorLoginEmailNotVerified;

  /// No description provided for @verifyEmailLoginRecoveryDoneMessage.
  ///
  /// In en, this message translates to:
  /// **'Email verified. Log in again to continue.'**
  String get verifyEmailLoginRecoveryDoneMessage;

  /// No description provided for @authErrorRegisterReferral.
  ///
  /// In en, this message translates to:
  /// **'Registration failed. Check your details, and that the referral code is correct.'**
  String get authErrorRegisterReferral;

  /// No description provided for @authErrorRegisterGeneric.
  ///
  /// In en, this message translates to:
  /// **'Registration failed. That email may already be in use.'**
  String get authErrorRegisterGeneric;

  /// No description provided for @authErrorRegisterInvalidEmailDomain.
  ///
  /// In en, this message translates to:
  /// **'That email domain doesn\'t appear to accept mail. Check for a typo.'**
  String get authErrorRegisterInvalidEmailDomain;

  /// No description provided for @authErrorGuest.
  ///
  /// In en, this message translates to:
  /// **'Could not continue as guest. Check your connection and try again.'**
  String get authErrorGuest;

  /// No description provided for @authErrorUnknown.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Check your connection and try again.'**
  String get authErrorUnknown;

  /// No description provided for @authErrorPasswordResetRequest.
  ///
  /// In en, this message translates to:
  /// **'Could not send a reset code. Check your connection and try again.'**
  String get authErrorPasswordResetRequest;

  /// No description provided for @authErrorPasswordResetConfirm.
  ///
  /// In en, this message translates to:
  /// **'That code is invalid or has expired.'**
  String get authErrorPasswordResetConfirm;

  /// No description provided for @forgotPasswordLink.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPasswordLink;

  /// No description provided for @resetPasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get resetPasswordTitle;

  /// No description provided for @resetPasswordEmailPrompt.
  ///
  /// In en, this message translates to:
  /// **'Enter your email and we\'ll send you a reset code.'**
  String get resetPasswordEmailPrompt;

  /// No description provided for @resetPasswordCodeSentMessage.
  ///
  /// In en, this message translates to:
  /// **'If that email is registered, a code is on its way. Enter it below along with a new password.'**
  String get resetPasswordCodeSentMessage;

  /// No description provided for @resetPasswordCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'CODE'**
  String get resetPasswordCodeLabel;

  /// No description provided for @resetPasswordCodeHint.
  ///
  /// In en, this message translates to:
  /// **'6-digit code'**
  String get resetPasswordCodeHint;

  /// No description provided for @resetPasswordNewPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'NEW PASSWORD'**
  String get resetPasswordNewPasswordLabel;

  /// No description provided for @resetPasswordSendCodeButton.
  ///
  /// In en, this message translates to:
  /// **'Send code'**
  String get resetPasswordSendCodeButton;

  /// No description provided for @resetPasswordConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get resetPasswordConfirmButton;

  /// No description provided for @resetPasswordBackToLogin.
  ///
  /// In en, this message translates to:
  /// **'Back to log in'**
  String get resetPasswordBackToLogin;

  /// No description provided for @verifyEmailTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify your email'**
  String get verifyEmailTitle;

  /// No description provided for @verifyEmailPrompt.
  ///
  /// In en, this message translates to:
  /// **'We sent a code to your email. Enter it below to verify your account.'**
  String get verifyEmailPrompt;

  /// No description provided for @verifyEmailCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'CODE'**
  String get verifyEmailCodeLabel;

  /// No description provided for @verifyEmailCodeHint.
  ///
  /// In en, this message translates to:
  /// **'6-digit code'**
  String get verifyEmailCodeHint;

  /// No description provided for @verifyEmailConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get verifyEmailConfirmButton;

  /// No description provided for @verifyEmailResendLink.
  ///
  /// In en, this message translates to:
  /// **'Resend code'**
  String get verifyEmailResendLink;

  /// No description provided for @verifyEmailResendSentMessage.
  ///
  /// In en, this message translates to:
  /// **'A new code is on its way.'**
  String get verifyEmailResendSentMessage;

  /// No description provided for @verifyEmailSkipLink.
  ///
  /// In en, this message translates to:
  /// **'Skip for now'**
  String get verifyEmailSkipLink;

  /// No description provided for @authErrorEmailVerificationConfirm.
  ///
  /// In en, this message translates to:
  /// **'That code is invalid or has expired.'**
  String get authErrorEmailVerificationConfirm;

  /// No description provided for @authErrorEmailVerificationResend.
  ///
  /// In en, this message translates to:
  /// **'Could not resend a verification code. Check your connection and try again.'**
  String get authErrorEmailVerificationResend;

  /// No description provided for @homeWelcomeGreeting.
  ///
  /// In en, this message translates to:
  /// **'Welcome'**
  String get homeWelcomeGreeting;

  /// No description provided for @guestLabel.
  ///
  /// In en, this message translates to:
  /// **'Guest'**
  String get guestLabel;

  /// No description provided for @joinFree.
  ///
  /// In en, this message translates to:
  /// **'Join free'**
  String get joinFree;

  /// No description provided for @homeExploringBadge.
  ///
  /// In en, this message translates to:
  /// **'Exploring: no account'**
  String get homeExploringBadge;

  /// No description provided for @accountRequiredTitle.
  ///
  /// In en, this message translates to:
  /// **'Log in to continue'**
  String get accountRequiredTitle;

  /// No description provided for @papersRequireAccountBody.
  ///
  /// In en, this message translates to:
  /// **'Browsing and viewing real papers and reports requires a free account.'**
  String get papersRequireAccountBody;

  /// No description provided for @homeBrowsePapersLabel.
  ///
  /// In en, this message translates to:
  /// **'PAPERS & REPORTS'**
  String get homeBrowsePapersLabel;

  /// No description provided for @homeBrowsePapersTitle.
  ///
  /// In en, this message translates to:
  /// **'Log in to browse papers'**
  String get homeBrowsePapersTitle;

  /// No description provided for @homeBrowsePapersHint.
  ///
  /// In en, this message translates to:
  /// **'Viewing and downloading real past papers and reports requires a free account.'**
  String get homeBrowsePapersHint;

  /// No description provided for @homeContributionTitle.
  ///
  /// In en, this message translates to:
  /// **'Contribution: earn points'**
  String get homeContributionTitle;

  /// No description provided for @homeContributionPrompt.
  ///
  /// In en, this message translates to:
  /// **'Got a past paper or report we don\'t have?'**
  String get homeContributionPrompt;

  /// No description provided for @homeContributionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Snap a photo, tag it, and earn points once it\'s verified. First contribution counts.'**
  String get homeContributionSubtitle;

  /// No description provided for @notesTitle.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get notesTitle;

  /// No description provided for @noteNoTextYet.
  ///
  /// In en, this message translates to:
  /// **'The text for this note isn\'t available yet.'**
  String get noteNoTextYet;

  /// No description provided for @noteLoadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open this note. Check your connection and try again.'**
  String get noteLoadError;

  /// No description provided for @noteTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get noteTryAgain;

  /// No description provided for @notesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Topic study notes by subject'**
  String get notesSubtitle;

  /// No description provided for @shopTitle.
  ///
  /// In en, this message translates to:
  /// **'Shop'**
  String get shopTitle;

  /// No description provided for @pamphletShopTitle.
  ///
  /// In en, this message translates to:
  /// **'Pamphlet Shop'**
  String get pamphletShopTitle;

  /// No description provided for @shopSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Partner pamphlets, QR pickup'**
  String get shopSubtitle;

  /// No description provided for @partnerPamphletsTitle.
  ///
  /// In en, this message translates to:
  /// **'Partner pamphlets'**
  String get partnerPamphletsTitle;

  /// No description provided for @homeNoPamphlet.
  ///
  /// In en, this message translates to:
  /// **'No featured pamphlet right now.'**
  String get homeNoPamphlet;

  /// No description provided for @homePamphletSoldBy.
  ///
  /// In en, this message translates to:
  /// **'Sold by {partner} · pick up with a QR code.'**
  String homePamphletSoldBy(String partner);

  /// No description provided for @buy.
  ///
  /// In en, this message translates to:
  /// **'Buy'**
  String get buy;

  /// No description provided for @homeSignUpPrompt.
  ///
  /// In en, this message translates to:
  /// **'SIGN UP ONLY WHEN YOU WANT TO…'**
  String get homeSignUpPrompt;

  /// No description provided for @homeLockedCredits.
  ///
  /// In en, this message translates to:
  /// **'Earn and spend points'**
  String get homeLockedCredits;

  /// No description provided for @homeLockedTrackContributions.
  ///
  /// In en, this message translates to:
  /// **'Track your contributions'**
  String get homeLockedTrackContributions;

  /// No description provided for @homeLockedInstructorAlerts.
  ///
  /// In en, this message translates to:
  /// **'Get instructor status alerts'**
  String get homeLockedInstructorAlerts;

  /// No description provided for @homeReadingOpenNote.
  ///
  /// In en, this message translates to:
  /// **'Contributing a paper stays open to everyone, no account needed. Reading requires a free account.'**
  String get homeReadingOpenNote;

  /// No description provided for @greetingMorning.
  ///
  /// In en, this message translates to:
  /// **'Good morning'**
  String get greetingMorning;

  /// No description provided for @greetingAfternoon.
  ///
  /// In en, this message translates to:
  /// **'Good afternoon'**
  String get greetingAfternoon;

  /// No description provided for @greetingEvening.
  ///
  /// In en, this message translates to:
  /// **'Good evening'**
  String get greetingEvening;

  /// No description provided for @practiceModeLabel.
  ///
  /// In en, this message translates to:
  /// **'PRACTICE MODE'**
  String get practiceModeLabel;

  /// No description provided for @practiceModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Learn without countdown pressure'**
  String get practiceModeTitle;

  /// No description provided for @practiceModeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Browse real summary notes by subject and level.'**
  String get practiceModeSubtitle;

  /// No description provided for @trialLabel.
  ///
  /// In en, this message translates to:
  /// **'YOUR FREE TRIAL'**
  String get trialLabel;

  /// No description provided for @trialFirstUnlockFree.
  ///
  /// In en, this message translates to:
  /// **'Open your first marking guide free'**
  String get trialFirstUnlockFree;

  /// No description provided for @trialUnlimitedViews.
  ///
  /// In en, this message translates to:
  /// **'Unlimited paper views during your trial'**
  String get trialUnlimitedViews;

  /// No description provided for @trialDaysLeft.
  ///
  /// In en, this message translates to:
  /// **'{days} days left'**
  String trialDaysLeft(int days);

  /// No description provided for @trialFeatures.
  ///
  /// In en, this message translates to:
  /// **'Unlimited paper views · AI assistant'**
  String get trialFeatures;

  /// No description provided for @trialKeepAccess.
  ///
  /// In en, this message translates to:
  /// **'Keep my access'**
  String get trialKeepAccess;

  /// No description provided for @trialEndedLabel.
  ///
  /// In en, this message translates to:
  /// **'YOUR TRIAL HAS ENDED'**
  String get trialEndedLabel;

  /// No description provided for @trialEndedBody.
  ///
  /// In en, this message translates to:
  /// **'Subscribe to keep unlimited paper views and AI assistant access.'**
  String get trialEndedBody;

  /// No description provided for @trialEndedCta.
  ///
  /// In en, this message translates to:
  /// **'Subscribe now'**
  String get trialEndedCta;

  /// No description provided for @quickActionContribute.
  ///
  /// In en, this message translates to:
  /// **'Contribute'**
  String get quickActionContribute;

  /// No description provided for @dailyChallengeLabel.
  ///
  /// In en, this message translates to:
  /// **'Daily challenge'**
  String get dailyChallengeLabel;

  /// No description provided for @dailyChallengeLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get dailyChallengeLoading;

  /// No description provided for @dailyChallengeInfo.
  ///
  /// In en, this message translates to:
  /// **'{title} · {count} questions'**
  String dailyChallengeInfo(String title, int count);

  /// No description provided for @playNow.
  ///
  /// In en, this message translates to:
  /// **'Play now'**
  String get playNow;

  /// No description provided for @streakDayCount.
  ///
  /// In en, this message translates to:
  /// **'{count}-DAY STREAK'**
  String streakDayCount(int count);

  /// No description provided for @startAStreak.
  ///
  /// In en, this message translates to:
  /// **'START A STREAK'**
  String get startAStreak;

  /// No description provided for @streakDaysCount.
  ///
  /// In en, this message translates to:
  /// **'{count} days'**
  String streakDaysCount(int count);

  /// No description provided for @streakStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get streakStart;

  /// No description provided for @streakKeepGoing.
  ///
  /// In en, this message translates to:
  /// **'Keep it going'**
  String get streakKeepGoing;

  /// No description provided for @streakPlayToBegin.
  ///
  /// In en, this message translates to:
  /// **'Play a quiz to begin'**
  String get streakPlayToBegin;

  /// No description provided for @papersTitle.
  ///
  /// In en, this message translates to:
  /// **'Past papers'**
  String get papersTitle;

  /// No description provided for @papersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Every level, every system, from Primary to Concours des Grandes Écoles.'**
  String get papersSubtitle;

  /// No description provided for @categoryLabel.
  ///
  /// In en, this message translates to:
  /// **'CATEGORY'**
  String get categoryLabel;

  /// No description provided for @chooseSystemHeader.
  ///
  /// In en, this message translates to:
  /// **'{category}: choose system'**
  String chooseSystemHeader(String category);

  /// No description provided for @examTypeStepHeaderWithSystem.
  ///
  /// In en, this message translates to:
  /// **'{category} · {system}'**
  String examTypeStepHeaderWithSystem(String category, String system);

  /// No description provided for @examTypeOfficialPlus.
  ///
  /// In en, this message translates to:
  /// **'Official + {variant}'**
  String examTypeOfficialPlus(String variant);

  /// No description provided for @examTypeOfficialOnly.
  ///
  /// In en, this message translates to:
  /// **'Official only'**
  String get examTypeOfficialOnly;

  /// No description provided for @chooseTrackHeader.
  ///
  /// In en, this message translates to:
  /// **'{examType}: choose track'**
  String chooseTrackHeader(String examType);

  /// No description provided for @searchSubjects.
  ///
  /// In en, this message translates to:
  /// **'Search subjects...'**
  String get searchSubjects;

  /// No description provided for @searchSubjectsByNameOrCode.
  ///
  /// In en, this message translates to:
  /// **'Subject name or paper reference'**
  String get searchSubjectsByNameOrCode;

  /// No description provided for @closeSearch.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get closeSearch;

  /// No description provided for @subjectSearchNoResultsBody.
  ///
  /// In en, this message translates to:
  /// **'No subject at this level matches your search.'**
  String get subjectSearchNoResultsBody;

  /// No description provided for @subjectCardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Papers + marking guides'**
  String get subjectCardSubtitle;

  /// No description provided for @paperMarkingGuideAvailable.
  ///
  /// In en, this message translates to:
  /// **'Marking guide available'**
  String get paperMarkingGuideAvailable;

  /// No description provided for @paperMarkingGuideNotYetAvailable.
  ///
  /// In en, this message translates to:
  /// **'Marking guide not yet available'**
  String get paperMarkingGuideNotYetAvailable;

  /// No description provided for @paperUnderReview.
  ///
  /// In en, this message translates to:
  /// **'Under review'**
  String get paperUnderReview;

  /// No description provided for @noSubjectsYetTitle.
  ///
  /// In en, this message translates to:
  /// **'No subjects here yet'**
  String get noSubjectsYetTitle;

  /// No description provided for @noSubjectsYetBody.
  ///
  /// In en, this message translates to:
  /// **'There are no papers for {level} yet. Have one? Submit it from the Submit tab.'**
  String noSubjectsYetBody(String level);

  /// No description provided for @noSubjectsToPick.
  ///
  /// In en, this message translates to:
  /// **'No subject listed for this level yet. Add yours below.'**
  String get noSubjectsToPick;

  /// No description provided for @forumBannerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Ask a question, help another student'**
  String get forumBannerSubtitle;

  /// No description provided for @noPapersYetTitle.
  ///
  /// In en, this message translates to:
  /// **'No papers yet'**
  String get noPapersYetTitle;

  /// No description provided for @noPapersYetBody.
  ///
  /// In en, this message translates to:
  /// **'Nobody has submitted a {subject} paper for this exam type yet. Be the first to submit one from the Submit tab.'**
  String noPapersYetBody(String subject);

  /// No description provided for @noReportsYetBody.
  ///
  /// In en, this message translates to:
  /// **'Nobody has submitted a {examType} yet. Be the first to submit one from the Submit tab.'**
  String noReportsYetBody(String examType);

  /// No description provided for @searchPapersInCategory.
  ///
  /// In en, this message translates to:
  /// **'Search by year...'**
  String get searchPapersInCategory;

  /// No description provided for @searchReportsInCategory.
  ///
  /// In en, this message translates to:
  /// **'Search by title or year...'**
  String get searchReportsInCategory;

  /// No description provided for @paperSearchNoResultsTitle.
  ///
  /// In en, this message translates to:
  /// **'No matches'**
  String get paperSearchNoResultsTitle;

  /// No description provided for @paperSearchNoResultsBody.
  ///
  /// In en, this message translates to:
  /// **'No papers here match your search.'**
  String get paperSearchNoResultsBody;

  /// No description provided for @filterByYearTitle.
  ///
  /// In en, this message translates to:
  /// **'Filter by year'**
  String get filterByYearTitle;

  /// No description provided for @filterAllYears.
  ///
  /// In en, this message translates to:
  /// **'All years'**
  String get filterAllYears;

  /// No description provided for @contributionTitle.
  ///
  /// In en, this message translates to:
  /// **'Contribution'**
  String get contributionTitle;

  /// No description provided for @contributionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Share a past paper or an academic report. Every contribution helps another student.'**
  String get contributionSubtitle;

  /// No description provided for @contributorNameTitle.
  ///
  /// In en, this message translates to:
  /// **'Contributor name'**
  String get contributorNameTitle;

  /// No description provided for @contributorNameSubtitle.
  ///
  /// In en, this message translates to:
  /// **'No account needed to contribute. We\'ll credit this to the name you give us.'**
  String get contributorNameSubtitle;

  /// No description provided for @contributorNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Your name'**
  String get contributorNameLabel;

  /// No description provided for @examPaperTab.
  ///
  /// In en, this message translates to:
  /// **'Exam paper'**
  String get examPaperTab;

  /// No description provided for @academicReportTab.
  ///
  /// In en, this message translates to:
  /// **'Academic report'**
  String get academicReportTab;

  /// No description provided for @notAvailableYet.
  ///
  /// In en, this message translates to:
  /// **'Not available yet'**
  String get notAvailableYet;

  /// No description provided for @academicReportComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Academic report submissions aren\'t wired to the backend yet. Only exam papers can be submitted right now. Check back soon.'**
  String get academicReportComingSoon;

  /// No description provided for @takePhotoOrUploadPdf.
  ///
  /// In en, this message translates to:
  /// **'Take a photo or upload a PDF'**
  String get takePhotoOrUploadPdf;

  /// No description provided for @fileFormatsHint.
  ///
  /// In en, this message translates to:
  /// **'JPG, PNG or PDF · up to 20MB'**
  String get fileFormatsHint;

  /// No description provided for @fileFormatsHintWithSize.
  ///
  /// In en, this message translates to:
  /// **'JPG, PNG or PDF · up to {maxMb}MB'**
  String fileFormatsHintWithSize(int maxMb);

  /// No description provided for @tapToReplace.
  ///
  /// In en, this message translates to:
  /// **'Tap to replace'**
  String get tapToReplace;

  /// No description provided for @educationLevelLabel.
  ///
  /// In en, this message translates to:
  /// **'Education level'**
  String get educationLevelLabel;

  /// No description provided for @systemLabel.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get systemLabel;

  /// No description provided for @examTypeLabel.
  ///
  /// In en, this message translates to:
  /// **'Exam type'**
  String get examTypeLabel;

  /// No description provided for @trackLabel.
  ///
  /// In en, this message translates to:
  /// **'Track'**
  String get trackLabel;

  /// No description provided for @subjectLabel.
  ///
  /// In en, this message translates to:
  /// **'Subject'**
  String get subjectLabel;

  /// No description provided for @addCustomSubject.
  ///
  /// In en, this message translates to:
  /// **'Add a subject'**
  String get addCustomSubject;

  /// No description provided for @customSubjectHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Geology'**
  String get customSubjectHint;

  /// No description provided for @addCustomSubjectCta.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get addCustomSubjectCta;

  /// No description provided for @addCustomSubjectError.
  ///
  /// In en, this message translates to:
  /// **'Could not add that subject. Try again.'**
  String get addCustomSubjectError;

  /// No description provided for @contributorNameRequiredForSubjectError.
  ///
  /// In en, this message translates to:
  /// **'Enter your name above first, so we know who to credit.'**
  String get contributorNameRequiredForSubjectError;

  /// No description provided for @yearLabel.
  ///
  /// In en, this message translates to:
  /// **'Year'**
  String get yearLabel;

  /// No description provided for @examBoardHint.
  ///
  /// In en, this message translates to:
  /// **'Exam board / school (optional)'**
  String get examBoardHint;

  /// No description provided for @contributionBonusBanner.
  ///
  /// In en, this message translates to:
  /// **'New, verified submissions earn points and unlock discount codes for marking guides.'**
  String get contributionBonusBanner;

  /// No description provided for @submitPaperButton.
  ///
  /// In en, this message translates to:
  /// **'Submit paper'**
  String get submitPaperButton;

  /// No description provided for @reportTypeLabel.
  ///
  /// In en, this message translates to:
  /// **'Report type'**
  String get reportTypeLabel;

  /// No description provided for @reportTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Document title'**
  String get reportTitleLabel;

  /// No description provided for @institutionLabel.
  ///
  /// In en, this message translates to:
  /// **'Institution / University'**
  String get institutionLabel;

  /// No description provided for @disciplineLabel.
  ///
  /// In en, this message translates to:
  /// **'Discipline / Department'**
  String get disciplineLabel;

  /// No description provided for @supervisorOptionalLabel.
  ///
  /// In en, this message translates to:
  /// **'Supervisor (optional)'**
  String get supervisorOptionalLabel;

  /// No description provided for @submitReportButton.
  ///
  /// In en, this message translates to:
  /// **'Submit report'**
  String get submitReportButton;

  /// No description provided for @selectPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get selectPlaceholder;

  /// No description provided for @nothingAvailable.
  ///
  /// In en, this message translates to:
  /// **'Nothing available.'**
  String get nothingAvailable;

  /// No description provided for @submitAnother.
  ///
  /// In en, this message translates to:
  /// **'Submit another'**
  String get submitAnother;

  /// No description provided for @contributionReceivedTitle.
  ///
  /// In en, this message translates to:
  /// **'Contribution received'**
  String get contributionReceivedTitle;

  /// No description provided for @contributionReceivedBody.
  ///
  /// In en, this message translates to:
  /// **'We\'ll check it against existing papers first. If it\'s new, it moves to instructor review. Track it under Profile.'**
  String get contributionReceivedBody;

  /// No description provided for @contributionRewardsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Real contributions earn real rewards. Here\'s how it works:'**
  String get contributionRewardsSubtitle;

  /// No description provided for @contributionBenefitCreditTitle.
  ///
  /// In en, this message translates to:
  /// **'Points'**
  String get contributionBenefitCreditTitle;

  /// No description provided for @contributionBenefitDiscountTitle.
  ///
  /// In en, this message translates to:
  /// **'A real discount code'**
  String get contributionBenefitDiscountTitle;

  /// No description provided for @contributionBenefitCheckTitle.
  ///
  /// In en, this message translates to:
  /// **'A quick check first'**
  String get contributionBenefitCheckTitle;

  /// No description provided for @submissionFailed.
  ///
  /// In en, this message translates to:
  /// **'Submission failed: {error}'**
  String submissionFailed(String error);

  /// No description provided for @fileTooLargeError.
  ///
  /// In en, this message translates to:
  /// **'File is too large. This report type allows up to {maxMb}MB.'**
  String fileTooLargeError(int maxMb);

  /// No description provided for @choosePdfOrImage.
  ///
  /// In en, this message translates to:
  /// **'Choose PDF or image'**
  String get choosePdfOrImage;

  /// No description provided for @takePhoto.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get takePhoto;

  /// No description provided for @chooseFromGallery.
  ///
  /// In en, this message translates to:
  /// **'Choose from gallery'**
  String get chooseFromGallery;

  /// No description provided for @scanPagesTitle.
  ///
  /// In en, this message translates to:
  /// **'Scan pages'**
  String get scanPagesTitle;

  /// No description provided for @scanPagesHint.
  ///
  /// In en, this message translates to:
  /// **'Scanned pages are combined into one document, in order.'**
  String get scanPagesHint;

  /// No description provided for @scanAddPage.
  ///
  /// In en, this message translates to:
  /// **'Add page'**
  String get scanAddPage;

  /// No description provided for @scanUsePageSingular.
  ///
  /// In en, this message translates to:
  /// **'Use 1 page'**
  String get scanUsePageSingular;

  /// No description provided for @scanUsePagesPlural.
  ///
  /// In en, this message translates to:
  /// **'Use {count} pages'**
  String scanUsePagesPlural(int count);

  /// No description provided for @scanCombiningPages.
  ///
  /// In en, this message translates to:
  /// **'Combining pages…'**
  String get scanCombiningPages;

  /// No description provided for @avatarUploadError.
  ///
  /// In en, this message translates to:
  /// **'Could not update your photo. Check your connection and try again.'**
  String get avatarUploadError;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @filtersTitle.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get filtersTitle;

  /// No description provided for @filterClearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get filterClearAll;

  /// No description provided for @filterDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get filterDone;

  /// No description provided for @forumFilterMySubjects.
  ///
  /// In en, this message translates to:
  /// **'My subjects'**
  String get forumFilterMySubjects;

  /// No description provided for @forumFilterUnanswered.
  ///
  /// In en, this message translates to:
  /// **'Unanswered'**
  String get forumFilterUnanswered;

  /// No description provided for @forumFilterSolved.
  ///
  /// In en, this message translates to:
  /// **'Solved'**
  String get forumFilterSolved;

  /// No description provided for @forumMySubjectsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Personalizing by subject isn\'t available yet.'**
  String get forumMySubjectsUnavailable;

  /// No description provided for @forumSolvedUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Marking questions as solved isn\'t available yet.'**
  String get forumSolvedUnavailable;

  /// No description provided for @forumNoUnanswered.
  ///
  /// In en, this message translates to:
  /// **'No unanswered questions right now.'**
  String get forumNoUnanswered;

  /// No description provided for @forumNoPosts.
  ///
  /// In en, this message translates to:
  /// **'No posts yet. Be the first to ask.'**
  String get forumNoPosts;

  /// No description provided for @forumAskButton.
  ///
  /// In en, this message translates to:
  /// **'+ Question'**
  String get forumAskButton;

  /// No description provided for @forumAnswersCount.
  ///
  /// In en, this message translates to:
  /// **'{count} answers'**
  String forumAnswersCount(int count);

  /// No description provided for @questionTitle.
  ///
  /// In en, this message translates to:
  /// **'Question'**
  String get questionTitle;

  /// No description provided for @repliesCount.
  ///
  /// In en, this message translates to:
  /// **'{count} replies'**
  String repliesCount(int count);

  /// No description provided for @writeReplyHint.
  ///
  /// In en, this message translates to:
  /// **'Write a reply…'**
  String get writeReplyHint;

  /// No description provided for @askForumTitle.
  ///
  /// In en, this message translates to:
  /// **'Ask the forum'**
  String get askForumTitle;

  /// No description provided for @askSubjectHint.
  ///
  /// In en, this message translates to:
  /// **'Subject (e.g. Physics)'**
  String get askSubjectHint;

  /// No description provided for @askQuestionTitleHint.
  ///
  /// In en, this message translates to:
  /// **'Question title'**
  String get askQuestionTitleHint;

  /// No description provided for @askExplainHint.
  ///
  /// In en, this message translates to:
  /// **'Explain what you need help with…'**
  String get askExplainHint;

  /// No description provided for @askFormRequiredError.
  ///
  /// In en, this message translates to:
  /// **'Title and question are required.'**
  String get askFormRequiredError;

  /// No description provided for @postingLabel.
  ///
  /// In en, this message translates to:
  /// **'Posting…'**
  String get postingLabel;

  /// No description provided for @postQuestionButton.
  ///
  /// In en, this message translates to:
  /// **'Post question'**
  String get postQuestionButton;

  /// No description provided for @quizzesPageTitle.
  ///
  /// In en, this message translates to:
  /// **'Quiz'**
  String get quizzesPageTitle;

  /// No description provided for @dailyChallengeCapsLabel.
  ///
  /// In en, this message translates to:
  /// **'DAILY CHALLENGE'**
  String get dailyChallengeCapsLabel;

  /// No description provided for @resetsInLabel.
  ///
  /// In en, this message translates to:
  /// **'Resets in {hours}h {minutes}m'**
  String resetsInLabel(int hours, int minutes);

  /// No description provided for @dailyQuestionsAndPlayed.
  ///
  /// In en, this message translates to:
  /// **'{count} questions · {played} students played'**
  String dailyQuestionsAndPlayed(int count, int played);

  /// No description provided for @dailyStreakLabel.
  ///
  /// In en, this message translates to:
  /// **'{count}-day streak'**
  String dailyStreakLabel(int count);

  /// No description provided for @playDailyChallenge.
  ///
  /// In en, this message translates to:
  /// **'Play daily challenge'**
  String get playDailyChallenge;

  /// No description provided for @timedPracticeTitle.
  ///
  /// In en, this message translates to:
  /// **'Timed practice'**
  String get timedPracticeTitle;

  /// No description provided for @timedPracticeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Exam conditions'**
  String get timedPracticeSubtitle;

  /// No description provided for @revisionModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Revision mode'**
  String get revisionModeTitle;

  /// No description provided for @revisionModeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'No timer, hints on'**
  String get revisionModeSubtitle;

  /// No description provided for @pastPaperPracticeTitle.
  ///
  /// In en, this message translates to:
  /// **'Past-paper practice'**
  String get pastPaperPracticeTitle;

  /// No description provided for @pastPaperPracticeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Auto-generated from submitted papers (coming soon)'**
  String get pastPaperPracticeSubtitle;

  /// No description provided for @fridayArenaTitle.
  ///
  /// In en, this message translates to:
  /// **'Friday Arena'**
  String get fridayArenaTitle;

  /// No description provided for @fridayArenaSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Live elimination quiz (coming soon)'**
  String get fridayArenaSubtitle;

  /// No description provided for @topPlayers.
  ///
  /// In en, this message translates to:
  /// **'Top players'**
  String get topPlayers;

  /// No description provided for @bySubjectTitle.
  ///
  /// In en, this message translates to:
  /// **'By subject'**
  String get bySubjectTitle;

  /// No description provided for @statQuestionsLabel.
  ///
  /// In en, this message translates to:
  /// **'questions'**
  String get statQuestionsLabel;

  /// No description provided for @statSuggestedLabel.
  ///
  /// In en, this message translates to:
  /// **'suggested'**
  String get statSuggestedLabel;

  /// No description provided for @statPlayedLabel.
  ///
  /// In en, this message translates to:
  /// **'played'**
  String get statPlayedLabel;

  /// No description provided for @timerRowLabel.
  ///
  /// In en, this message translates to:
  /// **'Timer 8:00'**
  String get timerRowLabel;

  /// No description provided for @hintsRowLabel.
  ///
  /// In en, this message translates to:
  /// **'Hints  2 available'**
  String get hintsRowLabel;

  /// No description provided for @shuffleRowLabel.
  ///
  /// In en, this message translates to:
  /// **'Shuffle questions'**
  String get shuffleRowLabel;

  /// No description provided for @quizScoreLine.
  ///
  /// In en, this message translates to:
  /// **'You scored {score} / {total}'**
  String quizScoreLine(int score, int total);

  /// No description provided for @startQuizButton.
  ///
  /// In en, this message translates to:
  /// **'Start quiz'**
  String get startQuizButton;

  /// No description provided for @submittingLabel.
  ///
  /// In en, this message translates to:
  /// **'Submitting…'**
  String get submittingLabel;

  /// No description provided for @doneLabel.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get doneLabel;

  /// No description provided for @quizComingSoonLabel.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get quizComingSoonLabel;

  /// No description provided for @quizSubtitleComingSoon.
  ///
  /// In en, this message translates to:
  /// **'{subtitle} (coming soon)'**
  String quizSubtitleComingSoon(String subtitle);

  /// No description provided for @quizNotYetWrittenBody.
  ///
  /// In en, this message translates to:
  /// **'This quiz hasn\'t been written yet. Check back soon.'**
  String get quizNotYetWrittenBody;

  /// No description provided for @profileTitle.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profileTitle;

  /// No description provided for @submissionsCountBadge.
  ///
  /// In en, this message translates to:
  /// **'{count} submissions'**
  String submissionsCountBadge(int count);

  /// No description provided for @quizzesCountBadge.
  ///
  /// In en, this message translates to:
  /// **'{count} quizzes'**
  String quizzesCountBadge(int count);

  /// No description provided for @bonusCreditBalanceLabel.
  ///
  /// In en, this message translates to:
  /// **'YOUR POINTS'**
  String get bonusCreditBalanceLabel;

  /// No description provided for @ptsLabel.
  ///
  /// In en, this message translates to:
  /// **'pts'**
  String get ptsLabel;

  /// No description provided for @proBadgeLabel.
  ///
  /// In en, this message translates to:
  /// **'PRO'**
  String get proBadgeLabel;

  /// No description provided for @proBadgeSemantics.
  ///
  /// In en, this message translates to:
  /// **'Spekooh Pro member'**
  String get proBadgeSemantics;

  /// No description provided for @pointsBalanceHint.
  ///
  /// In en, this message translates to:
  /// **'Earn points from quizzes, verified papers and referrals. 500 points = +1 offline slot for 3 days.'**
  String get pointsBalanceHint;

  /// No description provided for @redeemCodeNotActive.
  ///
  /// In en, this message translates to:
  /// **'No active redeem code'**
  String get redeemCodeNotActive;

  /// No description provided for @redeemCodeReady.
  ///
  /// In en, this message translates to:
  /// **'Redeem code ready'**
  String get redeemCodeReady;

  /// No description provided for @redeemCodeEarnHint.
  ///
  /// In en, this message translates to:
  /// **'You\'ll get one automatically once a paper of yours is verified and published.'**
  String get redeemCodeEarnHint;

  /// No description provided for @redeemCodeExpires.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =0{Expires today} =1{Expires tomorrow} other{Expires in {days} days}}'**
  String redeemCodeExpires(int days);

  /// No description provided for @shareLabel.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get shareLabel;

  /// No description provided for @shareRedeemCodeMessage.
  ///
  /// In en, this message translates to:
  /// **'Use my Spekooh redeem code {code}: {subtitle}'**
  String shareRedeemCodeMessage(String code, String subtitle);

  /// No description provided for @shareRedeemCodeSubject.
  ///
  /// In en, this message translates to:
  /// **'Spekooh redeem code'**
  String get shareRedeemCodeSubject;

  /// No description provided for @inviteAFriendTitle.
  ///
  /// In en, this message translates to:
  /// **'Invite a friend'**
  String get inviteAFriendTitle;

  /// No description provided for @inviteAFriendSubtitle.
  ///
  /// In en, this message translates to:
  /// **'You earn points once they unlock their first paper.'**
  String get inviteAFriendSubtitle;

  /// No description provided for @shareReferralMessage.
  ///
  /// In en, this message translates to:
  /// **'Join me on Spekooh. Sign up with my referral code {code}.'**
  String shareReferralMessage(String code);

  /// No description provided for @shareReferralSubject.
  ///
  /// In en, this message translates to:
  /// **'Spekooh referral code'**
  String get shareReferralSubject;

  /// No description provided for @badgesSectionLabel.
  ///
  /// In en, this message translates to:
  /// **'Badges'**
  String get badgesSectionLabel;

  /// No description provided for @submissionStatusSectionLabel.
  ///
  /// In en, this message translates to:
  /// **'Submission status'**
  String get submissionStatusSectionLabel;

  /// No description provided for @profileLoginPrompt.
  ///
  /// In en, this message translates to:
  /// **'Log in to see your profile'**
  String get profileLoginPrompt;

  /// No description provided for @profileLoginPromptSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your submissions, points, and badges show up here once you have an account.'**
  String get profileLoginPromptSubtitle;

  /// No description provided for @shopHeaderSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Partner pamphlets · pay in-app, pick up with a QR code'**
  String get shopHeaderSubtitle;

  /// No description provided for @searchPamphlets.
  ///
  /// In en, this message translates to:
  /// **'Search pamphlets...'**
  String get searchPamphlets;

  /// No description provided for @pamphletSoldByQr.
  ///
  /// In en, this message translates to:
  /// **'Sold by {partner} · QR pickup'**
  String pamphletSoldByQr(String partner);

  /// No description provided for @notesScreenSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Topic study notes, contributed alongside papers'**
  String get notesScreenSubtitle;

  /// No description provided for @searchTopics.
  ///
  /// In en, this message translates to:
  /// **'Search topics...'**
  String get searchTopics;

  /// No description provided for @academicLevelFilterLabel.
  ///
  /// In en, this message translates to:
  /// **'Level'**
  String get academicLevelFilterLabel;

  /// No description provided for @notificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notificationsTitle;

  /// No description provided for @allCaughtUp.
  ///
  /// In en, this message translates to:
  /// **'All caught up'**
  String get allCaughtUp;

  /// No description provided for @notificationsUnreadCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 unread notification} other{{count} unread notifications}}'**
  String notificationsUnreadCount(int count);

  /// No description provided for @adNotCompletedError.
  ///
  /// In en, this message translates to:
  /// **'Ad not completed. No view granted.'**
  String get adNotCompletedError;

  /// No description provided for @adLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load an ad: {error}'**
  String adLoadError(String error);

  /// No description provided for @couldNotLoadOptionsError.
  ///
  /// In en, this message translates to:
  /// **'Could not load options: {error}'**
  String couldNotLoadOptionsError(String error);

  /// No description provided for @unlockFailedError.
  ///
  /// In en, this message translates to:
  /// **'Unlock failed: {error}'**
  String unlockFailedError(String error);

  /// No description provided for @couldNotOpenFile.
  ///
  /// In en, this message translates to:
  /// **'Could not open the file.'**
  String get couldNotOpenFile;

  /// No description provided for @couldNotOpenLink.
  ///
  /// In en, this message translates to:
  /// **'Could not open the link.'**
  String get couldNotOpenLink;

  /// No description provided for @editProfileTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit profile'**
  String get editProfileTitle;

  /// No description provided for @editProfileUsernameLabel.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get editProfileUsernameLabel;

  /// No description provided for @editProfilePhoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get editProfilePhoneLabel;

  /// No description provided for @editProfilePhoneHint.
  ///
  /// In en, this message translates to:
  /// **'670 12 34 56'**
  String get editProfilePhoneHint;

  /// No description provided for @saveChangesButton.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get saveChangesButton;

  /// No description provided for @editProfileError.
  ///
  /// In en, this message translates to:
  /// **'Could not save your changes: {error}'**
  String editProfileError(String error);

  /// No description provided for @editProfileEmailChangedNotice.
  ///
  /// In en, this message translates to:
  /// **'We sent a new verification code to your updated email.'**
  String get editProfileEmailChangedNotice;

  /// No description provided for @achievementSparkDescription.
  ///
  /// In en, this message translates to:
  /// **'Submit your first exam paper or report'**
  String get achievementSparkDescription;

  /// No description provided for @achievementEmberDescription.
  ///
  /// In en, this message translates to:
  /// **'Submit 5 papers or reports'**
  String get achievementEmberDescription;

  /// No description provided for @achievementInfernoDescription.
  ///
  /// In en, this message translates to:
  /// **'Submit 15 papers or reports'**
  String get achievementInfernoDescription;

  /// No description provided for @achievementScholarDescription.
  ///
  /// In en, this message translates to:
  /// **'Complete 10 quizzes'**
  String get achievementScholarDescription;

  /// No description provided for @badgesSectionCount.
  ///
  /// In en, this message translates to:
  /// **'All {count}'**
  String badgesSectionCount(int count);

  /// No description provided for @allBadgesSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Badges'**
  String get allBadgesSheetTitle;

  /// No description provided for @badgeEarnedLabel.
  ///
  /// In en, this message translates to:
  /// **'Earned'**
  String get badgeEarnedLabel;

  /// No description provided for @badgeLockedLabel.
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get badgeLockedLabel;

  /// No description provided for @privacyPolicyLastUpdated.
  ///
  /// In en, this message translates to:
  /// **'Last updated {date}'**
  String privacyPolicyLastUpdated(String date);

  /// No description provided for @viewPrivacyPolicyLink.
  ///
  /// In en, this message translates to:
  /// **'View Privacy Policy'**
  String get viewPrivacyPolicyLink;

  /// No description provided for @termsOfServiceTitle.
  ///
  /// In en, this message translates to:
  /// **'Terms of Service'**
  String get termsOfServiceTitle;

  /// No description provided for @termsOfServiceLastUpdated.
  ///
  /// In en, this message translates to:
  /// **'Last updated {date}'**
  String termsOfServiceLastUpdated(String date);

  /// No description provided for @viewTermsOfServiceLink.
  ///
  /// In en, this message translates to:
  /// **'View Terms of Service'**
  String get viewTermsOfServiceLink;

  /// No description provided for @viewOnlyNotice.
  ///
  /// In en, this message translates to:
  /// **'View only. Unlock to download a copy'**
  String get viewOnlyNotice;

  /// No description provided for @reportThanksMessage.
  ///
  /// In en, this message translates to:
  /// **'Thanks! The Review Team has been notified.'**
  String get reportThanksMessage;

  /// No description provided for @reportSendError.
  ///
  /// In en, this message translates to:
  /// **'Could not send report: {error}'**
  String reportSendError(String error);

  /// No description provided for @noPaperSelectedTitle.
  ///
  /// In en, this message translates to:
  /// **'No paper selected'**
  String get noPaperSelectedTitle;

  /// No description provided for @noPaperSelectedBody.
  ///
  /// In en, this message translates to:
  /// **'Browse the Papers tab and pick a subject to open a real paper.'**
  String get noPaperSelectedBody;

  /// No description provided for @backButton.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get backButton;

  /// No description provided for @publishedStatus.
  ///
  /// In en, this message translates to:
  /// **'Published'**
  String get publishedStatus;

  /// No description provided for @reportTooltip.
  ///
  /// In en, this message translates to:
  /// **'Report an issue with this paper'**
  String get reportTooltip;

  /// No description provided for @noScannedFileYet.
  ///
  /// In en, this message translates to:
  /// **'No scanned file on this submission yet.'**
  String get noScannedFileYet;

  /// No description provided for @openScannedPaper.
  ///
  /// In en, this message translates to:
  /// **'Open scanned paper'**
  String get openScannedPaper;

  /// No description provided for @saveOffline.
  ///
  /// In en, this message translates to:
  /// **'Save offline'**
  String get saveOffline;

  /// No description provided for @offlineSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved offline'**
  String get offlineSaved;

  /// No description provided for @offlineSlotsFullPapersError.
  ///
  /// In en, this message translates to:
  /// **'Keep {max} papers offline at a time. Remove one to save another.'**
  String offlineSlotsFullPapersError(int max);

  /// No description provided for @offlineSlotsFullGuidesError.
  ///
  /// In en, this message translates to:
  /// **'Keep {max} corrections offline at a time. Remove one to save another.'**
  String offlineSlotsFullGuidesError(int max);

  /// No description provided for @myDownloadsTitle.
  ///
  /// In en, this message translates to:
  /// **'My Downloads'**
  String get myDownloadsTitle;

  /// No description provided for @myDownloadsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{count} saved on this phone'**
  String myDownloadsSubtitle(int count);

  /// No description provided for @downloadsPapersTabLabel.
  ///
  /// In en, this message translates to:
  /// **'Papers'**
  String get downloadsPapersTabLabel;

  /// No description provided for @downloadsCorrectionsTabLabel.
  ///
  /// In en, this message translates to:
  /// **'Corrections'**
  String get downloadsCorrectionsTabLabel;

  /// No description provided for @downloadSlotsTitle.
  ///
  /// In en, this message translates to:
  /// **'Download slots'**
  String get downloadSlotsTitle;

  /// No description provided for @downloadSlotsUsed.
  ///
  /// In en, this message translates to:
  /// **'{used} OF {max} USED'**
  String downloadSlotsUsed(int used, int max);

  /// No description provided for @noDownloadsYetPapers.
  ///
  /// In en, this message translates to:
  /// **'No downloads yet. Open a paper and tap Save to read it offline.'**
  String get noDownloadsYetPapers;

  /// No description provided for @noDownloadsYetGuides.
  ///
  /// In en, this message translates to:
  /// **'No downloads yet. Open a paper\'s marking guide and tap Save to read it offline.'**
  String get noDownloadsYetGuides;

  /// No description provided for @getMoreSlotsTitle.
  ///
  /// In en, this message translates to:
  /// **'GET MORE SLOTS'**
  String get getMoreSlotsTitle;

  /// No description provided for @xpRedeemSlotTitle.
  ///
  /// In en, this message translates to:
  /// **'+1 slot for 3 days'**
  String get xpRedeemSlotTitle;

  /// No description provided for @xpYouHaveLabel.
  ///
  /// In en, this message translates to:
  /// **'You have {xp} points'**
  String xpYouHaveLabel(int xp);

  /// No description provided for @xpRedeemButton.
  ///
  /// In en, this message translates to:
  /// **'Redeem'**
  String get xpRedeemButton;

  /// No description provided for @xpSlotBonusActiveLabel.
  ///
  /// In en, this message translates to:
  /// **'Bonus slot active'**
  String get xpSlotBonusActiveLabel;

  /// No description provided for @spekoohPlusUnlimitedTitle.
  ///
  /// In en, this message translates to:
  /// **'Spekooh Pro: unlimited downloads'**
  String get spekoohPlusUnlimitedTitle;

  /// No description provided for @spekoohPlusUnlimitedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Plus unlimited AI & no banner ads'**
  String get spekoohPlusUnlimitedSubtitle;

  /// No description provided for @spekoohPlusPriceLabel.
  ///
  /// In en, this message translates to:
  /// **'500 FCFA/mo'**
  String get spekoohPlusPriceLabel;

  /// No description provided for @houseAdSponsoredLabel.
  ///
  /// In en, this message translates to:
  /// **'SPONSORED'**
  String get houseAdSponsoredLabel;

  /// No description provided for @houseAdTitle.
  ///
  /// In en, this message translates to:
  /// **'Advertise your business on Spekooh'**
  String get houseAdTitle;

  /// No description provided for @houseAdSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Reach thousands of students across Cameroon.'**
  String get houseAdSubtitle;

  /// No description provided for @houseAdWhyThisAd.
  ///
  /// In en, this message translates to:
  /// **'Why this ad?'**
  String get houseAdWhyThisAd;

  /// No description provided for @houseAdExplanation.
  ///
  /// In en, this message translates to:
  /// **'This is a message from Spekooh, not a targeted ad. We\'re always open to featuring real businesses to our student audience, not just schools.'**
  String get houseAdExplanation;

  /// No description provided for @recentShopItemsSponsoredLabel.
  ///
  /// In en, this message translates to:
  /// **'SPONSORED'**
  String get recentShopItemsSponsoredLabel;

  /// No description provided for @recentShopItemsTitle.
  ///
  /// In en, this message translates to:
  /// **'Recent shop items'**
  String get recentShopItemsTitle;

  /// No description provided for @recentShopItemsSeeAll.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get recentShopItemsSeeAll;

  /// No description provided for @recentShopItemsStatusPaidHeld.
  ///
  /// In en, this message translates to:
  /// **'Payment held'**
  String get recentShopItemsStatusPaidHeld;

  /// No description provided for @recentShopItemsStatusQrIssued.
  ///
  /// In en, this message translates to:
  /// **'Ready for pickup'**
  String get recentShopItemsStatusQrIssued;

  /// No description provided for @recentShopItemsStatusReleased.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get recentShopItemsStatusReleased;

  /// No description provided for @recentShopItemsStatusExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get recentShopItemsStatusExpired;

  /// No description provided for @recentShopItemsStatusDisputed.
  ///
  /// In en, this message translates to:
  /// **'Disputed'**
  String get recentShopItemsStatusDisputed;

  /// No description provided for @qrVaultShortcutLabel.
  ///
  /// In en, this message translates to:
  /// **'QR Vault'**
  String get qrVaultShortcutLabel;

  /// No description provided for @qrVaultTitle.
  ///
  /// In en, this message translates to:
  /// **'QR Vault'**
  String get qrVaultTitle;

  /// No description provided for @qrVaultEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No pickup tickets yet'**
  String get qrVaultEmptyTitle;

  /// No description provided for @qrVaultEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Order a pamphlet from the shop to get a real pickup QR here.'**
  String get qrVaultEmptyBody;

  /// No description provided for @qrVaultTicketRefLabel.
  ///
  /// In en, this message translates to:
  /// **'TICKET REF'**
  String get qrVaultTicketRefLabel;

  /// No description provided for @qrVaultSingleUseNote.
  ///
  /// In en, this message translates to:
  /// **'Single-use: show this to the bookshop to collect your order.'**
  String get qrVaultSingleUseNote;

  /// No description provided for @qrVaultPickupLocationLabel.
  ///
  /// In en, this message translates to:
  /// **'PICKUP LOCATION'**
  String get qrVaultPickupLocationLabel;

  /// No description provided for @qrVaultPinHint.
  ///
  /// In en, this message translates to:
  /// **'4-digit PIN'**
  String get qrVaultPinHint;

  /// No description provided for @qrVaultContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get qrVaultContinue;

  /// No description provided for @qrVaultResetPin.
  ///
  /// In en, this message translates to:
  /// **'Forgot?'**
  String get qrVaultResetPin;

  /// No description provided for @qrVaultResetPinConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset your QR Vault PIN?'**
  String get qrVaultResetPinConfirmTitle;

  /// No description provided for @qrVaultResetPinConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'You\'ll need to set a new 4-digit PIN before you can open QR Vault again.'**
  String get qrVaultResetPinConfirmBody;

  /// No description provided for @qrVaultResetPinConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Reset PIN'**
  String get qrVaultResetPinConfirmAction;

  /// No description provided for @qrVaultUseFingerprint.
  ///
  /// In en, this message translates to:
  /// **'Use fingerprint instead'**
  String get qrVaultUseFingerprint;

  /// No description provided for @qrVaultBiometricReason.
  ///
  /// In en, this message translates to:
  /// **'Unlock your QR Vault'**
  String get qrVaultBiometricReason;

  /// No description provided for @qrVaultEnableBiometricTitle.
  ///
  /// In en, this message translates to:
  /// **'Use fingerprint to unlock?'**
  String get qrVaultEnableBiometricTitle;

  /// No description provided for @qrVaultEnableBiometricBody.
  ///
  /// In en, this message translates to:
  /// **'Unlock QR Vault faster next time with your fingerprint or face, instead of typing your PIN.'**
  String get qrVaultEnableBiometricBody;

  /// No description provided for @qrVaultEnableBiometricEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get qrVaultEnableBiometricEnable;

  /// No description provided for @qrVaultEnableBiometricNotNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get qrVaultEnableBiometricNotNow;

  /// No description provided for @qrVaultSetPinTitle.
  ///
  /// In en, this message translates to:
  /// **'Set a QR Vault PIN'**
  String get qrVaultSetPinTitle;

  /// No description provided for @qrVaultSetPinSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a 4-digit PIN to protect your pickup tickets.'**
  String get qrVaultSetPinSubtitle;

  /// No description provided for @qrVaultConfirmPinSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter the same PIN again to confirm.'**
  String get qrVaultConfirmPinSubtitle;

  /// No description provided for @qrVaultEnterPinTitle.
  ///
  /// In en, this message translates to:
  /// **'Enter your QR Vault PIN'**
  String get qrVaultEnterPinTitle;

  /// No description provided for @qrVaultEnterPinSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your pickup tickets are protected. Enter your PIN to continue.'**
  String get qrVaultEnterPinSubtitle;

  /// No description provided for @qrVaultPinMustBe4Digits.
  ///
  /// In en, this message translates to:
  /// **'Enter exactly 4 digits.'**
  String get qrVaultPinMustBe4Digits;

  /// No description provided for @qrVaultPinsDontMatch.
  ///
  /// In en, this message translates to:
  /// **'Those PINs don\'t match. Try again.'**
  String get qrVaultPinsDontMatch;

  /// No description provided for @qrVaultWrongPinAttemptsLeft.
  ///
  /// In en, this message translates to:
  /// **'Wrong PIN. {remaining} attempts left.'**
  String qrVaultWrongPinAttemptsLeft(int remaining);

  /// No description provided for @qrVaultLockedOut.
  ///
  /// In en, this message translates to:
  /// **'Too many wrong attempts. Try again in {minutes} min.'**
  String qrVaultLockedOut(int minutes);

  /// No description provided for @qrVaultSettingsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Vault settings'**
  String get qrVaultSettingsTooltip;

  /// No description provided for @qrVaultSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Vault settings'**
  String get qrVaultSettingsTitle;

  /// No description provided for @qrVaultBiometricSettingLabel.
  ///
  /// In en, this message translates to:
  /// **'Unlock with fingerprint / Face ID'**
  String get qrVaultBiometricSettingLabel;

  /// No description provided for @qrVaultBiometricSettingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Use your fingerprint or face instead of your PIN to open QR Vault.'**
  String get qrVaultBiometricSettingSubtitle;

  /// No description provided for @qrVaultBiometricSettingConfirmFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t confirm your fingerprint or face. Try again.'**
  String get qrVaultBiometricSettingConfirmFailed;

  /// No description provided for @qrVaultBiometricNotSupported.
  ///
  /// In en, this message translates to:
  /// **'This device doesn\'t support fingerprint or face unlock.'**
  String get qrVaultBiometricNotSupported;

  /// No description provided for @qrVaultDeleteTicketAction.
  ///
  /// In en, this message translates to:
  /// **'Delete ticket'**
  String get qrVaultDeleteTicketAction;

  /// No description provided for @qrVaultDeleteTicketConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this ticket?'**
  String get qrVaultDeleteTicketConfirmTitle;

  /// No description provided for @qrVaultDeleteTicketConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This order is already picked up. Deleting the ticket only removes it from this list, it never affects the order itself.'**
  String get qrVaultDeleteTicketConfirmBody;

  /// No description provided for @qrVaultDeleteTicketConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get qrVaultDeleteTicketConfirmAction;

  /// No description provided for @pickupReadyBannerCta.
  ///
  /// In en, this message translates to:
  /// **'Tap to view your pickup QR'**
  String get pickupReadyBannerCta;

  /// No description provided for @offlineSaveError.
  ///
  /// In en, this message translates to:
  /// **'Could not save for offline: {error}'**
  String offlineSaveError(String error);

  /// No description provided for @examBoardLabel.
  ///
  /// In en, this message translates to:
  /// **'Exam board: {board}'**
  String examBoardLabel(String board);

  /// No description provided for @watchAdForView.
  ///
  /// In en, this message translates to:
  /// **'Watch ad for +1 view'**
  String get watchAdForView;

  /// No description provided for @markingGuideTitle.
  ///
  /// In en, this message translates to:
  /// **'Marking guide'**
  String get markingGuideTitle;

  /// No description provided for @markingGuideSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Instructor-authored + in-house MCQ key'**
  String get markingGuideSubtitle;

  /// No description provided for @markingGuideNotYetAvailable.
  ///
  /// In en, this message translates to:
  /// **'The paper is here, but its marking guide isn\'t ready yet. Check back soon.'**
  String get markingGuideNotYetAvailable;

  /// No description provided for @markingGuideViewButton.
  ///
  /// In en, this message translates to:
  /// **'View guide'**
  String get markingGuideViewButton;

  /// No description provided for @markingGuideMcqSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Multiple choice answers'**
  String get markingGuideMcqSectionTitle;

  /// No description provided for @markingGuideWrittenSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Written answers'**
  String get markingGuideWrittenSectionTitle;

  /// No description provided for @markingGuideLockedError.
  ///
  /// In en, this message translates to:
  /// **'Unlock this paper\'s marking guide to view it.'**
  String get markingGuideLockedError;

  /// No description provided for @reportDownloadTitle.
  ///
  /// In en, this message translates to:
  /// **'Download access'**
  String get reportDownloadTitle;

  /// No description provided for @reportDownloadSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Viewing in the app is free. Unlock once to save a copy for offline reading'**
  String get reportDownloadSubtitle;

  /// No description provided for @unlockedForAmount.
  ///
  /// In en, this message translates to:
  /// **'Unlocked for {amount} FCFA.'**
  String unlockedForAmount(int amount);

  /// No description provided for @unlockButton.
  ///
  /// In en, this message translates to:
  /// **'Unlock: 500 FCFA'**
  String get unlockButton;

  /// No description provided for @alreadyUnlocked.
  ///
  /// In en, this message translates to:
  /// **'Unlocked.'**
  String get alreadyUnlocked;

  /// No description provided for @viewButton.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get viewButton;

  /// No description provided for @reportLockedTitle.
  ///
  /// In en, this message translates to:
  /// **'This report requires unlocking'**
  String get reportLockedTitle;

  /// No description provided for @reportLockedMessage.
  ///
  /// In en, this message translates to:
  /// **'PhD and Master\'s theses require payment to view. Unlock below to read it.'**
  String get reportLockedMessage;

  /// No description provided for @paperViewLimitLockedTitle.
  ///
  /// In en, this message translates to:
  /// **'Daily view limit reached'**
  String get paperViewLimitLockedTitle;

  /// No description provided for @unlockToDownloadHint.
  ///
  /// In en, this message translates to:
  /// **'Unlock below to save a copy for offline reading.'**
  String get unlockToDownloadHint;

  /// No description provided for @unlockDownloadButton.
  ///
  /// In en, this message translates to:
  /// **'Unlock download: {amount} FCFA'**
  String unlockDownloadButton(int amount);

  /// No description provided for @haveRedeemCode.
  ///
  /// In en, this message translates to:
  /// **'Have a redeem code?'**
  String get haveRedeemCode;

  /// No description provided for @redeemCodeHint.
  ///
  /// In en, this message translates to:
  /// **'Redeem code'**
  String get redeemCodeHint;

  /// No description provided for @mcqDisclaimer.
  ///
  /// In en, this message translates to:
  /// **'Objective/MCQ answers are marked in-house by the Spekooh review team, not the instructor.'**
  String get mcqDisclaimer;

  /// No description provided for @aiSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'AI summary'**
  String get aiSummaryTitle;

  /// No description provided for @aiSummaryGenerating.
  ///
  /// In en, this message translates to:
  /// **'Generating a summary of this paper…'**
  String get aiSummaryGenerating;

  /// No description provided for @aiSummaryFailed.
  ///
  /// In en, this message translates to:
  /// **'A summary isn\'t available for this paper yet.'**
  String get aiSummaryFailed;

  /// No description provided for @aiSummaryCheckAgain.
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get aiSummaryCheckAgain;

  /// No description provided for @aiSummaryDisclaimer.
  ///
  /// In en, this message translates to:
  /// **'AI-generated. Always check the original paper for the exact wording.'**
  String get aiSummaryDisclaimer;

  /// No description provided for @chatEntryButtonLabel.
  ///
  /// In en, this message translates to:
  /// **'Ask AI about this paper'**
  String get chatEntryButtonLabel;

  /// No description provided for @chatScreenTitle.
  ///
  /// In en, this message translates to:
  /// **'Ask AI'**
  String get chatScreenTitle;

  /// No description provided for @chatEmptyStateHint.
  ///
  /// In en, this message translates to:
  /// **'Ask me anything about this paper. I can explain concepts and how to approach each question.'**
  String get chatEmptyStateHint;

  /// No description provided for @chatInputHint.
  ///
  /// In en, this message translates to:
  /// **'Type your question…'**
  String get chatInputHint;

  /// No description provided for @chatQuotaRemaining.
  ///
  /// In en, this message translates to:
  /// **'{count} free left today'**
  String chatQuotaRemaining(int count);

  /// No description provided for @chatQuotaExceededMessage.
  ///
  /// In en, this message translates to:
  /// **'You\'ve used today\'s free chat messages.'**
  String get chatQuotaExceededMessage;

  /// No description provided for @chatUpgradeButton.
  ///
  /// In en, this message translates to:
  /// **'Upgrade'**
  String get chatUpgradeButton;

  /// No description provided for @chatSendError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send that: {detail}'**
  String chatSendError(String detail);

  /// No description provided for @reportDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Report an issue'**
  String get reportDialogTitle;

  /// No description provided for @reportWhatsWrong.
  ///
  /// In en, this message translates to:
  /// **'What\'s wrong?'**
  String get reportWhatsWrong;

  /// No description provided for @reportDetailsOptional.
  ///
  /// In en, this message translates to:
  /// **'Details (optional)'**
  String get reportDetailsOptional;

  /// No description provided for @cancelButton.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancelButton;

  /// No description provided for @submitButton.
  ///
  /// In en, this message translates to:
  /// **'Submit'**
  String get submitButton;

  /// No description provided for @contributeNudgeTitle.
  ///
  /// In en, this message translates to:
  /// **'Help other students'**
  String get contributeNudgeTitle;

  /// No description provided for @contributeNudgeBody.
  ///
  /// In en, this message translates to:
  /// **'If you have a past paper or academic report, submitting it accurately and as soon as you can helps other students who need it right now. Every contribution makes a real difference.'**
  String get contributeNudgeBody;

  /// No description provided for @contributeNudgeCta.
  ///
  /// In en, this message translates to:
  /// **'Contribute now'**
  String get contributeNudgeCta;

  /// No description provided for @contributeNudgeDismiss.
  ///
  /// In en, this message translates to:
  /// **'Maybe later'**
  String get contributeNudgeDismiss;

  /// No description provided for @termsUpdateTitle.
  ///
  /// In en, this message translates to:
  /// **'We\'ve updated our Terms of Service'**
  String get termsUpdateTitle;

  /// No description provided for @termsUpdateBody.
  ///
  /// In en, this message translates to:
  /// **'To keep using your account, please read the updated Terms and accept them.'**
  String get termsUpdateBody;

  /// No description provided for @termsUpdateRead.
  ///
  /// In en, this message translates to:
  /// **'Read the Terms of Service'**
  String get termsUpdateRead;

  /// No description provided for @termsUpdateAgree.
  ///
  /// In en, this message translates to:
  /// **'I have read and agree to the updated Terms of Service'**
  String get termsUpdateAgree;

  /// No description provided for @termsUpdateAccept.
  ///
  /// In en, this message translates to:
  /// **'Accept and continue'**
  String get termsUpdateAccept;

  /// No description provided for @termsUpdateLogout.
  ///
  /// In en, this message translates to:
  /// **'Log out instead'**
  String get termsUpdateLogout;

  /// No description provided for @termsUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save your choice. Check your connection and try again.'**
  String get termsUpdateFailed;

  /// No description provided for @signedOutElsewhereTitle.
  ///
  /// In en, this message translates to:
  /// **'Signed out'**
  String get signedOutElsewhereTitle;

  /// No description provided for @signedOutElsewhereBody.
  ///
  /// In en, this message translates to:
  /// **'Your account was signed in on another device, so you were signed out here. If this wasn\'t you, reset your password as soon as possible.'**
  String get signedOutElsewhereBody;

  /// No description provided for @reasonWrongAnswers.
  ///
  /// In en, this message translates to:
  /// **'Wrong or missing answers'**
  String get reasonWrongAnswers;

  /// No description provided for @reasonPoorQuality.
  ///
  /// In en, this message translates to:
  /// **'Poor scan quality / unreadable'**
  String get reasonPoorQuality;

  /// No description provided for @reasonWrongSubject.
  ///
  /// In en, this message translates to:
  /// **'Wrong subject or exam type'**
  String get reasonWrongSubject;

  /// No description provided for @reasonDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate of another paper'**
  String get reasonDuplicate;

  /// No description provided for @reasonCopyright.
  ///
  /// In en, this message translates to:
  /// **'Copyright concern'**
  String get reasonCopyright;

  /// No description provided for @reasonOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get reasonOther;

  /// No description provided for @paywallEnterPhoneError.
  ///
  /// In en, this message translates to:
  /// **'Enter your MTN MoMo or Orange Money number.'**
  String get paywallEnterPhoneError;

  /// No description provided for @paywallSubscriptionFailed.
  ///
  /// In en, this message translates to:
  /// **'Subscription failed: {error}'**
  String paywallSubscriptionFailed(String error);

  /// No description provided for @paywallYoureProTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re Pro'**
  String get paywallYoureProTitle;

  /// No description provided for @paywallGetProTitle.
  ///
  /// In en, this message translates to:
  /// **'Get Spekooh Pro'**
  String get paywallGetProTitle;

  /// No description provided for @paywallRenewsOn.
  ///
  /// In en, this message translates to:
  /// **'Renews {date}.'**
  String paywallRenewsOn(String date);

  /// No description provided for @paywallDescription.
  ///
  /// In en, this message translates to:
  /// **'Unlimited question-paper views and an ad-free app. Marking guides are always unlocked separately.'**
  String get paywallDescription;

  /// No description provided for @paywallBenefitViews.
  ///
  /// In en, this message translates to:
  /// **'Unlimited question paper views'**
  String get paywallBenefitViews;

  /// No description provided for @paywallBenefitAds.
  ///
  /// In en, this message translates to:
  /// **'Zero ads while you study'**
  String get paywallBenefitAds;

  /// No description provided for @paywallBenefitAlerts.
  ///
  /// In en, this message translates to:
  /// **'Instructor status alerts'**
  String get paywallBenefitAlerts;

  /// No description provided for @paywallBenefitChat.
  ///
  /// In en, this message translates to:
  /// **'Unlimited AI chat about any paper'**
  String get paywallBenefitChat;

  /// No description provided for @spekoohProCaps.
  ///
  /// In en, this message translates to:
  /// **'SPEKOOH PRO'**
  String get spekoohProCaps;

  /// No description provided for @momoOrangeLabel.
  ///
  /// In en, this message translates to:
  /// **'MTN MOMO OR ORANGE MONEY NUMBER'**
  String get momoOrangeLabel;

  /// No description provided for @payButton.
  ///
  /// In en, this message translates to:
  /// **'Pay 500 FCFA'**
  String get payButton;

  /// No description provided for @paymentsTestModeNotice.
  ///
  /// In en, this message translates to:
  /// **'Test mode: payments aren\'t live yet. This works like the real thing, but no money is charged.'**
  String get paymentsTestModeNotice;

  /// No description provided for @paywallDisclaimer.
  ///
  /// In en, this message translates to:
  /// **'Official Spekooh merchant · we never ask for your PIN · receipt + SMS within 2 min'**
  String get paywallDisclaimer;

  /// No description provided for @pamphletSoldBy.
  ///
  /// In en, this message translates to:
  /// **'Sold by {partner}'**
  String pamphletSoldBy(String partner);

  /// No description provided for @escrowExplanation.
  ///
  /// In en, this message translates to:
  /// **'Spekooh holds your payment in escrow. You\'ll get a one-time QR ticket to collect it at the bookshop. Payment only releases to the partner once they scan it.'**
  String get escrowExplanation;

  /// No description provided for @pickupInStoreLabel.
  ///
  /// In en, this message translates to:
  /// **'PICKUP · IN-STORE'**
  String get pickupInStoreLabel;

  /// No description provided for @payAndReserve.
  ///
  /// In en, this message translates to:
  /// **'Pay & reserve: {amount} FCFA'**
  String payAndReserve(String amount);

  /// No description provided for @processingLabel.
  ///
  /// In en, this message translates to:
  /// **'Processing…'**
  String get processingLabel;

  /// No description provided for @escrowFooterNote.
  ///
  /// In en, this message translates to:
  /// **'Held in escrow · released to partner only after pickup is confirmed · 5% platform commission'**
  String get escrowFooterNote;

  /// No description provided for @pickupTicketReady.
  ///
  /// In en, this message translates to:
  /// **'Pickup ticket ready'**
  String get pickupTicketReady;

  /// No description provided for @showQrAtPartner.
  ///
  /// In en, this message translates to:
  /// **'Show this QR at {partner}. Single-use, expires in 30 days. Payment releases to the partner once they scan it.'**
  String showQrAtPartner(String partner);

  /// No description provided for @ticketRefLabel.
  ///
  /// In en, this message translates to:
  /// **'Ticket ref: {ref}…'**
  String ticketRefLabel(String ref);

  /// No description provided for @paymentFailedGeneric.
  ///
  /// In en, this message translates to:
  /// **'Payment failed. Check your connection and try again.'**
  String get paymentFailedGeneric;

  /// No description provided for @pamphletQuantityLabel.
  ///
  /// In en, this message translates to:
  /// **'Number of copies'**
  String get pamphletQuantityLabel;

  /// No description provided for @pamphletPickupOptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Collect at shop location'**
  String get pamphletPickupOptionLabel;

  /// No description provided for @pamphletDeliveryOptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Delivery'**
  String get pamphletDeliveryOptionLabel;

  /// No description provided for @pamphletViewOnMap.
  ///
  /// In en, this message translates to:
  /// **'View on map'**
  String get pamphletViewOnMap;

  /// No description provided for @pamphletDeliveryAddressLabel.
  ///
  /// In en, this message translates to:
  /// **'Delivery address / Town'**
  String get pamphletDeliveryAddressLabel;

  /// No description provided for @pamphletDeliveryAddressHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Molyko, Buea'**
  String get pamphletDeliveryAddressHint;

  /// No description provided for @pamphletDeliveryAddressRequired.
  ///
  /// In en, this message translates to:
  /// **'A delivery address is required.'**
  String get pamphletDeliveryAddressRequired;

  /// No description provided for @paywallBlockedMessage.
  ///
  /// In en, this message translates to:
  /// **'Daily free view limit reached. Watch a rewarded ad or upgrade to Pro.'**
  String get paywallBlockedMessage;

  /// No description provided for @alreadyReportedMessage.
  ///
  /// In en, this message translates to:
  /// **'You\'ve already reported this paper.'**
  String get alreadyReportedMessage;

  /// No description provided for @aiAssistantTitle.
  ///
  /// In en, this message translates to:
  /// **'Spekooh Assistant'**
  String get aiAssistantTitle;

  /// No description provided for @assistantHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Chat history'**
  String get assistantHistoryTitle;

  /// No description provided for @assistantHistoryButton.
  ///
  /// In en, this message translates to:
  /// **'Chat history'**
  String get assistantHistoryButton;

  /// No description provided for @assistantNewChat.
  ///
  /// In en, this message translates to:
  /// **'New chat'**
  String get assistantNewChat;

  /// No description provided for @assistantHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No saved chats yet. Your conversations with the assistant are saved on this phone only.'**
  String get assistantHistoryEmpty;

  /// No description provided for @assistantHistoryMessageCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 message} other{{count} messages}}'**
  String assistantHistoryMessageCount(int count);

  /// No description provided for @assistantHistoryDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this chat?'**
  String get assistantHistoryDeleteTitle;

  /// No description provided for @assistantHistoryDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'It will be removed from this phone. This can\'t be undone.'**
  String get assistantHistoryDeleteBody;

  /// No description provided for @assistantHistoryClearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get assistantHistoryClearAll;

  /// No description provided for @assistantHistoryClearTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete all saved chats?'**
  String get assistantHistoryClearTitle;

  /// No description provided for @assistantHistoryClearBody.
  ///
  /// In en, this message translates to:
  /// **'Every saved chat will be removed from this phone. This can\'t be undone.'**
  String get assistantHistoryClearBody;

  /// No description provided for @assistantHistoryConfirmDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get assistantHistoryConfirmDelete;

  /// No description provided for @assistantHistoryCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get assistantHistoryCancel;

  /// No description provided for @aiAssistantSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Explains topics using real past papers'**
  String get aiAssistantSubtitle;

  /// No description provided for @aiPromptExplainPhysics.
  ///
  /// In en, this message translates to:
  /// **'Explain a hard Physics topic'**
  String get aiPromptExplainPhysics;

  /// No description provided for @aiPromptMathsQuestions.
  ///
  /// In en, this message translates to:
  /// **'Give me 5 Maths practice questions'**
  String get aiPromptMathsQuestions;

  /// No description provided for @aiPromptStudyPlan.
  ///
  /// In en, this message translates to:
  /// **'Help me plan a study schedule'**
  String get aiPromptStudyPlan;

  /// No description provided for @aiAssistantInputHint.
  ///
  /// In en, this message translates to:
  /// **'Ask about a topic or paper...'**
  String get aiAssistantInputHint;

  /// No description provided for @aiAssistantEmptyStateHint.
  ///
  /// In en, this message translates to:
  /// **'Ask me anything about your schoolwork. I can explain a concept, help you practice, or point you toward what to study next.'**
  String get aiAssistantEmptyStateHint;

  /// No description provided for @submissionRejectedTitle.
  ///
  /// In en, this message translates to:
  /// **'Submission not accepted'**
  String get submissionRejectedTitle;

  /// No description provided for @submissionRejectedIntro.
  ///
  /// In en, this message translates to:
  /// **'The Review Team didn\'t accept this submission:'**
  String get submissionRejectedIntro;

  /// No description provided for @dismissSubmissionButton.
  ///
  /// In en, this message translates to:
  /// **'Got it, dismiss'**
  String get dismissSubmissionButton;

  /// No description provided for @submissionDeleteTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delete submission'**
  String get submissionDeleteTooltip;

  /// No description provided for @submissionDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this submission?'**
  String get submissionDeleteTitle;

  /// No description provided for @submissionDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'This only removes it from your list. A published paper stays available to other students, and your points aren\'t affected.'**
  String get submissionDeleteBody;

  /// No description provided for @submissionDeleteAction.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get submissionDeleteAction;

  /// No description provided for @editProfileAccentTitle.
  ///
  /// In en, this message translates to:
  /// **'App colour'**
  String get editProfileAccentTitle;

  /// No description provided for @accentPickerHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a colour, or two to blend them into a gradient.'**
  String get accentPickerHint;

  /// No description provided for @accentPreviewButton.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get accentPreviewButton;

  /// No description provided for @accentPreviewLink.
  ///
  /// In en, this message translates to:
  /// **'A link'**
  String get accentPreviewLink;

  /// No description provided for @accentReset.
  ///
  /// In en, this message translates to:
  /// **'Back to Spekooh gold'**
  String get accentReset;

  /// No description provided for @accentGold.
  ///
  /// In en, this message translates to:
  /// **'Gold'**
  String get accentGold;

  /// No description provided for @accentOrange.
  ///
  /// In en, this message translates to:
  /// **'Orange'**
  String get accentOrange;

  /// No description provided for @accentCoral.
  ///
  /// In en, this message translates to:
  /// **'Coral'**
  String get accentCoral;

  /// No description provided for @accentRose.
  ///
  /// In en, this message translates to:
  /// **'Pink'**
  String get accentRose;

  /// No description provided for @accentMauve.
  ///
  /// In en, this message translates to:
  /// **'Mauve'**
  String get accentMauve;

  /// No description provided for @accentIndigo.
  ///
  /// In en, this message translates to:
  /// **'Indigo'**
  String get accentIndigo;

  /// No description provided for @accentBlue.
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get accentBlue;

  /// No description provided for @accentTeal.
  ///
  /// In en, this message translates to:
  /// **'Teal'**
  String get accentTeal;

  /// No description provided for @accentGreen.
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get accentGreen;

  /// No description provided for @accentInk.
  ///
  /// In en, this message translates to:
  /// **'Ink'**
  String get accentInk;

  /// No description provided for @mobileMoneyPayWith.
  ///
  /// In en, this message translates to:
  /// **'Pay with'**
  String get mobileMoneyPayWith;

  /// No description provided for @mobileMoneyChooseOperator.
  ///
  /// In en, this message translates to:
  /// **'Choose MTN MoMo or Orange Money.'**
  String get mobileMoneyChooseOperator;

  /// No description provided for @mobileMoneyPayTitle.
  ///
  /// In en, this message translates to:
  /// **'Pay {amount} FCFA with {operator}'**
  String mobileMoneyPayTitle(int amount, String operator);

  /// No description provided for @mobileMoneyDialHint.
  ///
  /// In en, this message translates to:
  /// **'Tap below: your phone\'s dialer opens with everything filled in. Press call, then type only your PIN.'**
  String get mobileMoneyDialHint;

  /// No description provided for @mobileMoneyOpenDialer.
  ///
  /// In en, this message translates to:
  /// **'Open the dialer'**
  String get mobileMoneyOpenDialer;

  /// No description provided for @mobileMoneyDialerFailed.
  ///
  /// In en, this message translates to:
  /// **'The dialer didn\'t open. Follow the steps below instead.'**
  String get mobileMoneyDialerFailed;

  /// No description provided for @mobileMoneyManualFallbackTitle.
  ///
  /// In en, this message translates to:
  /// **'Dialer didn\'t work? Pay by hand:'**
  String get mobileMoneyManualFallbackTitle;

  /// No description provided for @mobileMoneyManualTitle.
  ///
  /// In en, this message translates to:
  /// **'Pay from your phone:'**
  String get mobileMoneyManualTitle;

  /// No description provided for @mobileMoneyManualDial.
  ///
  /// In en, this message translates to:
  /// **'Dial'**
  String get mobileMoneyManualDial;

  /// No description provided for @mobileMoneyManualSendTo.
  ///
  /// In en, this message translates to:
  /// **'Send to'**
  String get mobileMoneyManualSendTo;

  /// No description provided for @mobileMoneyManualAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get mobileMoneyManualAmount;

  /// No description provided for @mobileMoneyWaitingNote.
  ///
  /// In en, this message translates to:
  /// **'It unlocks as soon as our team confirms your payment. You\'ll get a notification, and this screen updates by itself.'**
  String get mobileMoneyWaitingNote;

  /// No description provided for @mobileMoneyBookletWaitingNote.
  ///
  /// In en, this message translates to:
  /// **'Your pickup ticket is created as soon as our team confirms your payment. You\'ll get a notification, and this screen updates by itself.'**
  String get mobileMoneyBookletWaitingNote;

  /// No description provided for @mobileMoneyChangeOrder.
  ///
  /// In en, this message translates to:
  /// **'Change my order'**
  String get mobileMoneyChangeOrder;

  /// No description provided for @mobileMoneyCheckButton.
  ///
  /// In en, this message translates to:
  /// **'I\'ve paid, check now'**
  String get mobileMoneyCheckButton;

  /// No description provided for @mobileMoneyStillWaiting.
  ///
  /// In en, this message translates to:
  /// **'Not confirmed yet. We\'ll keep checking.'**
  String get mobileMoneyStillWaiting;

  /// No description provided for @mobileMoneyConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Payment confirmed. Unlocked!'**
  String get mobileMoneyConfirmed;

  /// No description provided for @mobileMoneyRejected.
  ///
  /// In en, this message translates to:
  /// **'Payment not received: {reason}'**
  String mobileMoneyRejected(String reason);

  /// No description provided for @transactionHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Transaction history'**
  String get transactionHistoryTitle;

  /// No description provided for @transactionHistorySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Check a payment or report a problem'**
  String get transactionHistorySubtitle;

  /// No description provided for @transactionHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'You haven\'t made any payments yet.'**
  String get transactionHistoryEmpty;

  /// No description provided for @transactionHistoryLoadError.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load your payments. Check your connection and try again.'**
  String get transactionHistoryLoadError;

  /// No description provided for @transactionHistoryRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get transactionHistoryRetry;

  /// No description provided for @paymentStatusPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get paymentStatusPending;

  /// No description provided for @paymentStatusConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get paymentStatusConfirmed;

  /// No description provided for @paymentStatusRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get paymentStatusRejected;

  /// No description provided for @paymentKindBooklet.
  ///
  /// In en, this message translates to:
  /// **'Booklet'**
  String get paymentKindBooklet;

  /// No description provided for @paymentKindPro.
  ///
  /// In en, this message translates to:
  /// **'Spekooh Pro'**
  String get paymentKindPro;

  /// No description provided for @paymentKindDownload.
  ///
  /// In en, this message translates to:
  /// **'Paper download'**
  String get paymentKindDownload;

  /// No description provided for @paymentKindUnlock.
  ///
  /// In en, this message translates to:
  /// **'Paper unlock'**
  String get paymentKindUnlock;

  /// No description provided for @paymentDetailAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get paymentDetailAmount;

  /// No description provided for @paymentDetailFor.
  ///
  /// In en, this message translates to:
  /// **'For'**
  String get paymentDetailFor;

  /// No description provided for @paymentDetailDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get paymentDetailDate;

  /// No description provided for @paymentDetailOperator.
  ///
  /// In en, this message translates to:
  /// **'Paid with'**
  String get paymentDetailOperator;

  /// No description provided for @paymentDetailPhone.
  ///
  /// In en, this message translates to:
  /// **'Your number'**
  String get paymentDetailPhone;

  /// No description provided for @paymentDetailReference.
  ///
  /// In en, this message translates to:
  /// **'Reference'**
  String get paymentDetailReference;

  /// No description provided for @paymentDetailReason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get paymentDetailReason;

  /// No description provided for @paymentNowConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Payment confirmed.'**
  String get paymentNowConfirmed;

  /// No description provided for @paymentProblemButton.
  ///
  /// In en, this message translates to:
  /// **'Report a problem'**
  String get paymentProblemButton;

  /// No description provided for @paymentProblemQuestion.
  ///
  /// In en, this message translates to:
  /// **'What went wrong with this payment?'**
  String get paymentProblemQuestion;

  /// No description provided for @paymentProblemNotConfirmed.
  ///
  /// In en, this message translates to:
  /// **'I sent the money but it isn\'t confirmed'**
  String get paymentProblemNotConfirmed;

  /// No description provided for @paymentProblemNotDelivered.
  ///
  /// In en, this message translates to:
  /// **'I paid but didn\'t get what I bought'**
  String get paymentProblemNotDelivered;

  /// No description provided for @paymentProblemWrongAmount.
  ///
  /// In en, this message translates to:
  /// **'The amount is wrong'**
  String get paymentProblemWrongAmount;

  /// No description provided for @paymentProblemOther.
  ///
  /// In en, this message translates to:
  /// **'Something else'**
  String get paymentProblemOther;

  /// No description provided for @paymentProblemMessageHint.
  ///
  /// In en, this message translates to:
  /// **'Details, e.g. the transaction ID in your SMS'**
  String get paymentProblemMessageHint;

  /// No description provided for @paymentProblemChooseReason.
  ///
  /// In en, this message translates to:
  /// **'Choose what went wrong.'**
  String get paymentProblemChooseReason;

  /// No description provided for @paymentProblemMessageRequired.
  ///
  /// In en, this message translates to:
  /// **'Tell us what went wrong.'**
  String get paymentProblemMessageRequired;

  /// No description provided for @paymentProblemSend.
  ///
  /// In en, this message translates to:
  /// **'Send to our team'**
  String get paymentProblemSend;

  /// No description provided for @paymentProblemSent.
  ///
  /// In en, this message translates to:
  /// **'Sent. Our team will look into it and you\'ll get a notification.'**
  String get paymentProblemSent;

  /// No description provided for @paymentProblemSendError.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t send your report. Check your connection and try again.'**
  String get paymentProblemSendError;

  /// No description provided for @paymentProblemOpenShort.
  ///
  /// In en, this message translates to:
  /// **'Problem reported'**
  String get paymentProblemOpenShort;

  /// No description provided for @paymentProblemOpen.
  ///
  /// In en, this message translates to:
  /// **'You reported a problem. Our team is looking into it.'**
  String get paymentProblemOpen;

  /// No description provided for @paymentProblemResolved.
  ///
  /// In en, this message translates to:
  /// **'Your last report was handled. Still wrong? You can report it again.'**
  String get paymentProblemResolved;

  /// No description provided for @copiedToClipboard.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copiedToClipboard;

  /// No description provided for @poweredBy.
  ///
  /// In en, this message translates to:
  /// **'Powered by'**
  String get poweredBy;

  /// No description provided for @appVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version} ({build})'**
  String appVersion(String version, String build);

  /// No description provided for @appVersionShort.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String appVersionShort(String version);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'fr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'fr':
      return AppLocalizationsFr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
