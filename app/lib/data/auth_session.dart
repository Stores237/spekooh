import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'locale_controller.dart';
import 'token_storage.dart';
import 'accent_controller.dart';

/// Base URL for the auth endpoints specifically, since [AuthSession] can't
/// depend on [ApiClient] (ApiClient depends on AuthSession for its bearer
/// token) — kept in sync with api_client.dart's default/override, including
/// the kIsWeb split (10.0.2.2 resolves to nothing on web).
const String _authDefaultBaseUrl = kIsWeb ? 'http://localhost:8000/api' : 'http://10.0.2.2:8000/api';
const String _authBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: _authDefaultBaseUrl);

/// Which of AuthSession's fixed set of failures happened — the widget layer
/// (which has a BuildContext, so can reach AppLocalizations) maps this to a
/// real localized message rather than AuthSession carrying pre-built,
/// English-only text.
enum AuthErrorCode {
  loginFailed,
  loginFailedEmailNotVerified,
  registerFailedReferral,
  registerFailedGeneric,
  registerFailedInvalidEmailDomain,
  guestFailed,
  passwordResetRequestFailed,
  passwordResetConfirmFailed,
  emailVerificationConfirmFailed,
  emailVerificationResendFailed,
}

class AuthException implements Exception {
  AuthException(this.code, this.debugMessage);
  final AuthErrorCode code;

  /// English, for logs/debugging only — never shown to the user directly.
  final String debugMessage;

  @override
  String toString() => debugMessage;
}

/// Persists JWT tokens in secure storage and exposes login/register/logout.
/// A [ChangeNotifier] so RootShell can listen for login-state changes.
class AuthSession extends ChangeNotifier {
  AuthSession({TokenStorage? storage, http.Client? httpClient})
      : _storage = storage ?? const SecureTokenStorage(),
        _client = httpClient ?? http.Client();

  /// Swappable in tests via [debugSetInstance] — flutter_secure_storage's
  /// platform channel isn't available under `flutter test`.
  static AuthSession instance = AuthSession();

  @visibleForTesting
  static void debugSetInstance(AuthSession session) => instance = session;

  final TokenStorage _storage;
  final http.Client _client;

  static const _accessKey = 'spekooh_access_token';
  static const _refreshKey = 'spekooh_refresh_token';
  static const _userIdKey = 'spekooh_user_id';

  String? accessToken;
  String? refreshToken;
  String? currentUserId;

  bool get isLoggedIn => accessToken != null;

  /// Set true exactly once, right before a proactive [logout] triggered by
  /// _performRefresh detecting this device's refresh token was blacklisted
  /// by a later login elsewhere (single-active-session enforcement --
  /// see apps.accounts.services.revoke_other_sessions's own docstring on
  /// the backend). Read via [consumeSignedOutElsewhere] so the UI (RootShell)
  /// surfaces the "signed out because your account was used elsewhere"
  /// message exactly once, not on every subsequent rebuild.
  bool _signedOutElsewhere = false;

  bool consumeSignedOutElsewhere() {
    final value = _signedOutElsewhere;
    _signedOutElsewhere = false;
    return value;
  }

  /// Reads persisted tokens on app start so a login survives a restart.
  Future<void> bootstrap() async {
    accessToken = await _storage.read(_accessKey);
    refreshToken = await _storage.read(_refreshKey);
    currentUserId = await _storage.read(_userIdKey);
    notifyListeners();
  }

  Future<void> login({required String email, required String password}) async {
    final response = await _client.post(
      Uri.parse('$_authBaseUrl/auth/login/'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    if (response.statusCode != 200) {
      // EmailTokenObtainPairSerializer reports the REQUIRE_EMAIL_VERIFICATION
      // gate as {"code": ["email_not_verified"]} — a stable machine-readable
      // signal, distinct from a plain wrong-password rejection, so the UI
      // can offer a real recovery path instead of a dead-end generic error.
      Map<String, dynamic>? body;
      try {
        body = jsonDecode(response.body) as Map<String, dynamic>;
      } catch (_) {
        // Non-JSON error body — fall through to the generic message below.
      }
      final code = body?['code'];
      if (code is List && code.contains('email_not_verified')) {
        throw AuthException(AuthErrorCode.loginFailedEmailNotVerified, 'Please verify your email before logging in.');
      }
      throw AuthException(AuthErrorCode.loginFailed, 'Login failed. Check your email and password.');
    }
    await _storeTokens(jsonDecode(response.body));
  }

  /// Returns whether the new account still needs email verification (i.e.
  /// the caller should follow up with [confirmEmailVerification]) — the
  /// backend already issued+sent a real code as part of this same request
  /// (RegisterView), so this is never a separate round trip.
  Future<bool> register({
    required String email,
    required String name,
    required String password,
    required bool termsAccepted,
    String? referralCode,
  }) async {
    final response = await _client.post(
      Uri.parse('$_authBaseUrl/auth/register/'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email,
        'name': name,
        'password': password,
        'terms_accepted': termsAccepted,
        if (referralCode != null && referralCode.isNotEmpty) 'referral_code': referralCode,
      }),
    );
    if (response.statusCode != 201) {
      // RegisterSerializer.validate_email (the verify-email-domain edge
      // function check) reports its rejection as a field error on "email"
      // — surface that specifically, since "that email may already be in
      // use" would be actively wrong advice for a typo'd domain.
      Map<String, dynamic>? body;
      try {
        body = jsonDecode(response.body) as Map<String, dynamic>;
      } catch (_) {
        // Non-JSON error body — fall through to the generic message below.
      }
      if (body?['email'] != null) {
        throw AuthException(
          AuthErrorCode.registerFailedInvalidEmailDomain,
          "Registration failed. That email domain doesn't appear to accept mail.",
        );
      }
      if (referralCode != null && referralCode.isNotEmpty) {
        throw AuthException(
          AuthErrorCode.registerFailedReferral,
          "Registration failed. Check your details, and that the referral code is correct.",
        );
      }
      throw AuthException(AuthErrorCode.registerFailedGeneric, 'Registration failed. That email may already be in use.');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    await _storeTokens(data);
    final user = data['user'] as Map<String, dynamic>;
    return user['email_verified'] != true;
  }

  /// Owner decision: contributing (Submit) shouldn't require a real
  /// account, but every contributor still has to be identified by a real
  /// name they typed. This is deliberately NOT a login: it mints a real
  /// guest User row on the backend (so the submission has a real owner
  /// and the contributor bonus has somewhere to land) but returns the raw
  /// access token to the caller instead of storing it on this session —
  /// [isLoggedIn], [accessToken], and secure-storage persistence are all
  /// untouched. The token exists only for whatever single request the
  /// caller passes it to (see PapersRepository.submitPaper's
  /// guestAccessToken param); nothing about this guest identity survives
  /// the app closing, and every other action in the app still requires a
  /// real account. Each call mints a fresh, separate guest — there's
  /// nothing to reuse across calls by design.
  Future<String> mintGuestAccessToken({required String name}) async {
    final response = await _client.post(
      Uri.parse('$_authBaseUrl/auth/guest/'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'name': name}),
    );
    if (response.statusCode != 201) {
      throw AuthException(AuthErrorCode.guestFailed, 'Could not continue as guest.');
    }
    return (jsonDecode(response.body) as Map<String, dynamic>)['access'] as String;
  }

  /// Always a 200 from the backend regardless of whether [email] matches a
  /// real account (see PasswordResetRequestSerializer) — this only throws
  /// on a genuine network/server failure (or the rate limit), never on "no
  /// such account", so the UI can't be used to probe which emails exist.
  Future<void> requestPasswordReset({required String email}) async {
    final response = await _client.post(
      Uri.parse('$_authBaseUrl/auth/password-reset/'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email}),
    );
    if (response.statusCode != 200) {
      throw AuthException(AuthErrorCode.passwordResetRequestFailed, 'Could not request a password reset code.');
    }
  }

  /// Not a login — doesn't touch [accessToken]/[isLoggedIn]. The caller
  /// (PasswordResetSheet) sends the user to the login form afterward.
  Future<void> confirmPasswordReset({required String email, required String code, required String newPassword}) async {
    final response = await _client.post(
      Uri.parse('$_authBaseUrl/auth/password-reset/confirm/'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'code': code, 'new_password': newPassword}),
    );
    if (response.statusCode != 200) {
      throw AuthException(AuthErrorCode.passwordResetConfirmFailed, 'That code is invalid or has expired.');
    }
  }

  /// Confirms the code RegisterView already sent at signup. Authenticated
  /// (unlike password reset, this always runs from an already-logged-in
  /// session — registration itself grants tokens).
  Future<void> confirmEmailVerification({required String code}) async {
    final response = await _client.post(
      Uri.parse('$_authBaseUrl/auth/verify-email/'),
      headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $accessToken'},
      body: jsonEncode({'code': code}),
    );
    if (response.statusCode != 200) {
      throw AuthException(AuthErrorCode.emailVerificationConfirmFailed, 'That code is invalid or has expired.');
    }
  }

  Future<void> resendEmailVerification() async {
    final response = await _client.post(
      Uri.parse('$_authBaseUrl/auth/verify-email/resend/'),
      headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $accessToken'},
    );
    if (response.statusCode != 200) {
      throw AuthException(AuthErrorCode.emailVerificationResendFailed, 'Could not resend a verification code.');
    }
  }

  /// Recovery path for a registered account stranded by
  /// REQUIRE_EMAIL_VERIFICATION: no session to call [resendEmailVerification]
  /// with (the original in-session code from signup is long gone), so this
  /// requests a fresh one by email instead — same non-revealing shape as
  /// [requestPasswordReset] (always succeeds from the caller's point of
  /// view). Used from AuthSheet's login-failure recovery, not registration.
  Future<void> requestEmailVerificationByEmail({required String email}) async {
    final response = await _client.post(
      Uri.parse('$_authBaseUrl/auth/verify-email/request-by-email/'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email}),
    );
    if (response.statusCode != 200) {
      throw AuthException(AuthErrorCode.emailVerificationResendFailed, 'Could not resend a verification code.');
    }
  }

  /// Confirms the code from [requestEmailVerificationByEmail] — does NOT
  /// log the caller in (unlike registration's flow, there's no session
  /// here to grant tokens into). The caller logs in for real afterward
  /// with their password.
  Future<void> confirmEmailVerificationByEmail({required String email, required String code}) async {
    final response = await _client.post(
      Uri.parse('$_authBaseUrl/auth/verify-email/confirm-by-email/'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'code': code}),
    );
    if (response.statusCode != 200) {
      throw AuthException(AuthErrorCode.emailVerificationConfirmFailed, 'That code is invalid or has expired.');
    }
  }

  Future<void> _storeTokens(Map<String, dynamic> data) async {
    accessToken = data['access'] as String;
    refreshToken = data['refresh'] as String;
    final user = data['user'] as Map<String, dynamic>;
    currentUserId = user['id'] as String;
    await _storage.write(_accessKey, accessToken!);
    await _storage.write(_refreshKey, refreshToken!);
    await _storage.write(_userIdKey, currentUserId!);
    // The account's own language_pref wins over this device's system
    // default the first time we learn it — but not over a choice this
    // device already made explicitly (see LocaleController.syncFromAccount).
    await LocaleController.instance.syncFromAccount(user['language_pref'] as String?);
    await AccentController.instance.syncFromAccount(user['accent_colors'] as List?);
    notifyListeners();
  }

  /// Attempts a silent refresh using the stored refresh token. Returns
  /// whether it succeeded — on failure, [ApiClient] surfaces the original 401.
  ///
  /// Security hardening (2026-09-02): the backend now rotates the refresh
  /// token on every use and blacklists the one just spent
  /// (SIMPLE_JWT.ROTATE_REFRESH_TOKENS/BLACKLIST_AFTER_ROTATION) — a stolen
  /// refresh token becomes single-use instead of valid for its whole
  /// lifetime. That only works if this client actually keeps up: it must
  /// persist the new `refresh` value from every response, or its own next
  /// refresh attempt would present the now-blacklisted old one and force a
  /// real logout. Falls back to keeping the current token if the backend
  /// response doesn't include a new one (e.g. rotation ever gets disabled
  /// again) — never leaves refreshToken null after a successful refresh.
  /// Shares one real refresh attempt across every concurrent caller — see
  /// refreshAccessToken's own comment for the real bug this fixes.
  Future<bool>? _refreshInFlight;

  /// Real bug found live (2026-09-14, /design-review): ApiClient's own
  /// one-shot 401-refresh-retry (see its own doc comment) calls this
  /// independently from every request that happens to 401 around the same
  /// moment — e.g. a paper detail screen's quota check and its chat send
  /// landing close together. The backend rotates AND blacklists the
  /// refresh token on the first successful call (SIMPLE_JWT's
  /// ROTATE_REFRESH_TOKENS + BLACKLIST_AFTER_ROTATION), so every other
  /// concurrent caller's own /auth/refresh/ call used an already-consumed
  /// token and failed — reproduced live as a real chat message that never
  /// got a reply, with repeated 401s in the console and no path back to a
  /// working session short of a full re-login. Memoizing the in-flight
  /// Future means every concurrent caller shares the one real attempt
  /// (and its result) instead of racing separate ones against the same
  /// single-use token.
  Future<bool> refreshAccessToken() {
    return _refreshInFlight ??= _performRefresh().whenComplete(() => _refreshInFlight = null);
  }

  Future<bool> _performRefresh() async {
    final refresh = refreshToken;
    if (refresh == null) return false;
    try {
      final response = await _client.post(
        Uri.parse('$_authBaseUrl/auth/refresh/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'refresh': refresh}),
      );
      if (response.statusCode != 200) {
        // A blacklisted refresh token specifically means single-active-
        // session enforcement kicked this device out because the account
        // logged in somewhere else -- it can never succeed again, so
        // proactively clear local state right now rather than waiting for
        // some other stray 401 to eventually force it, and let the UI
        // explain why instead of a silent/generic logout. Matched by exact
        // string since rest_framework_simplejwt doesn't expose a distinct
        // machine-readable code for this specific reason (every invalid-
        // refresh-token case shares "code": "token_not_valid") -- if this
        // string ever changes in a future simplejwt version, the worst
        // case is just falling back to the generic "log in again" path
        // below instead of the specific message, never a security
        // regression.
        try {
          final body = jsonDecode(response.body) as Map<String, dynamic>;
          if (body['detail'] == 'Token is blacklisted') {
            _signedOutElsewhere = true;
            await logout();
          }
        } catch (_) {
          // Non-JSON error body -- nothing to detect either way.
        }
        return false;
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      accessToken = data['access'] as String;
      await _storage.write(_accessKey, accessToken!);
      final rotatedRefresh = data['refresh'] as String?;
      if (rotatedRefresh != null) {
        refreshToken = rotatedRefresh;
        await _storage.write(_refreshKey, rotatedRefresh);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> logout() async {
    accessToken = null;
    refreshToken = null;
    currentUserId = null;
    await _storage.delete(_accessKey);
    await _storage.delete(_refreshKey);
    await _storage.delete(_userIdKey);
    // The next person on this phone starts in Spekooh gold, not in the
    // previous student's colour.
    await AccentController.instance.setColors(const []);
    notifyListeners();
  }
}
