import 'package:flutter/foundation.dart';

import '../theme/accent.dart';
import 'token_storage.dart';

/// The student's app colour (Edit Profile), applied app-wide through
/// [Accent]. Cached on the device so the app opens in the right colour
/// straight away, and kept on the account (User.accent_colors) so it
/// follows the student to a new phone.
class AccentController extends ChangeNotifier {
  AccentController({TokenStorage? storage}) : _storage = storage ?? const SecureTokenStorage();

  static AccentController instance = AccentController();

  @visibleForTesting
  static void debugSetInstance(AccentController controller) => instance = controller;

  final TokenStorage _storage;
  static const _key = 'spekooh_accent';

  AccentTheme _theme = AccentTheme.spekoohGold;
  AccentTheme get theme => _theme;

  Future<void> bootstrap() async {
    try {
      final saved = await _storage.read(_key);
      if (saved != null && saved.isNotEmpty) _apply(saved.split(','));
    } catch (_) {
      // Storage unavailable: start in Spekooh gold.
    }
  }

  /// The account's saved colour wins over the device cache (it's what the
  /// student last chose, on whichever phone).
  Future<void> syncFromAccount(List<dynamic>? keys) async {
    if (keys == null) return;
    await setColors([for (final k in keys) k.toString()]);
  }

  /// [keys]: none for Spekooh gold, one for a solid colour, two for a
  /// gradient. Saves to the device; the caller saves it to the account.
  Future<void> setColors(List<String> keys) async {
    if (!_apply(keys)) return;
    try {
      await _storage.write(_key, _theme.keys.join(','));
    } catch (_) {}
  }

  bool _apply(List<String> keys) {
    final next = keys.isEmpty ? AccentTheme.spekoohGold : AccentTheme.fromKeys(keys);
    if (listEquals(next.keys, _theme.keys)) return false;
    _theme = next;
    notifyListeners();
    return true;
  }
}
