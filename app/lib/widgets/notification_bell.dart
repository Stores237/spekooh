import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/repositories/notifications_repository.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// The bell on Home and Forum, with a red counter while there are unread
/// notifications (owner request, 2026-12-21).
///
/// The app has no push messages, so the count is asked for when its screen or
/// tab opens or is shown again (e.g. back from Notifications, which marks
/// everything read), when the app returns to the foreground, and every
/// [refreshInterval] while it is showing. The tab behind it stays built, so a
/// bell on a hidden tab must not keep asking. A failed check keeps the
/// last known count.
class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key, required this.repository, this.onTap, this.onLight = false});

  static const refreshInterval = Duration(minutes: 1);

  final NotificationsRepository repository;
  final VoidCallback? onTap;

  /// For a light screen background (Forum) rather than Home's dark header.
  final bool onLight;

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  int _unread = 0;
  int _latestRequest = 0;
  bool _screenVisible = false;
  bool _appInForeground = true;
  Timer? _timer;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onShow: () {
        _appInForeground = true;
        _update();
      },
      onHide: () {
        _appInForeground = false;
        _update();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Depends on the route and on the bottom tab, so this runs again when a
    // screen or sheet opens over this one or closes, and when tabs change.
    final visible = (ModalRoute.of(context)?.isCurrent ?? true) & Visibility.of(context);
    if (visible == _screenVisible) return;
    _screenVisible = visible;
    _update();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _update() {
    _timer?.cancel();
    _timer = null;
    if (!_screenVisible || !_appInForeground) return;
    _refresh();
    _timer = Timer.periodic(NotificationBell.refreshInterval, (_) => _refresh());
  }

  Future<void> _refresh() async {
    final request = ++_latestRequest;
    try {
      final count = await widget.repository.getUnreadCount();
      // A slow, older answer must not overwrite a newer one.
      if (mounted && request == _latestRequest && count != _unread) setState(() => _unread = count);
    } catch (_) {
      // Offline or the server is down: keep the last known count.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Semantics(
      button: true,
      label: _unread > 0 ? l10n.notificationsUnreadCount(_unread) : l10n.notificationsTitle,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.onLight ? AppColors.white : Colors.white.withValues(alpha: 0.12),
                border: widget.onLight ? Border.all(color: AppColors.borderSubtle) : null,
              ),
              alignment: Alignment.center,
              child: Icon(LucideIcons.bell, size: 15, color: widget.onLight ? AppColors.textPrimary : AppColors.white),
            ),
            if (_unread > 0)
              Positioned(
                top: -5,
                right: -5,
                child: Container(
                  key: const Key('notificationBellCount'),
                  constraints: const BoxConstraints(minWidth: 18),
                  height: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.flameInferno,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: widget.onLight ? AppColors.surfaceBg : AppColors.ink900, width: 1.5),
                  ),
                  child: Text(
                    _unread > 9 ? '9+' : '$_unread',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(fontFamily: plusJakartaSansFamily, fontWeight: FontWeight.w800, fontSize: 10, height: 1, color: AppColors.white),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
