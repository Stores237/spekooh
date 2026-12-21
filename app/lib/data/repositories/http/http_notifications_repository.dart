import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../models/notification_item.dart';
import '../../../widgets/icon_chip.dart';
import '../../api_client.dart';
import '../notifications_repository.dart';

class HttpNotificationsRepository implements NotificationsRepository {
  HttpNotificationsRepository(this._client);
  final ApiClient _client;

  static const _iconByKind = {
    'ONBOARDING': LucideIcons.sparkles,
    'SUBMISSION_STATUS': LucideIcons.check,
    'CREDIT_AWARDED': LucideIcons.sparkles,
    'PAMPHLET_READY': LucideIcons.qrCode,
    'GENERIC': LucideIcons.bell,
  };

  static const _tintByKind = {
    'ONBOARDING': IconChipTint.amber,
    'SUBMISSION_STATUS': IconChipTint.green,
    'CREDIT_AWARDED': IconChipTint.blue,
    'PAMPHLET_READY': IconChipTint.green,
    'GENERIC': IconChipTint.blue,
  };

  static String _timeAgo(String isoTimestamp) {
    final date = DateTime.tryParse(isoTimestamp);
    if (date == null) return '';
    final diff = DateTime.now().toUtc().difference(date.toUtc());
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays} day${diff.inDays == 1 ? '' : 's'} ago';
  }

  @override
  Future<List<NotificationItem>> getNotifications() async {
    final rows = await _client.get('/notifications/') as List;
    return rows.map((row) {
      final kind = row['kind'] as String;
      return NotificationItem(
        id: row['id'] as int,
        icon: _iconByKind[kind] ?? LucideIcons.bell,
        tint: _tintByKind[kind] ?? IconChipTint.blue,
        title: row['title'] as String,
        body: row['body'] as String,
        time: _timeAgo(row['created_at'] as String),
        isRead: row['is_read'] as bool? ?? false,
        link: row['link'] as String? ?? '',
      );
    }).toList();
  }

  @override
  Future<int> getUnreadCount() async {
    final row = await _client.get('/notifications/unread-count/') as Map<String, dynamic>;
    return row['unread'] as int;
  }

  @override
  Future<void> markAllRead() => _client.post('/notifications/mark-all-read/');
}
