import '../../models/notification_item.dart';
import '../mock/mock_notifications.dart';

abstract class NotificationsRepository {
  Future<List<NotificationItem>> getNotifications();

  /// Just the number, for the bell's counter: far lighter than the list.
  Future<int> getUnreadCount();
  Future<void> markAllRead();
}

class MockNotificationsRepository implements NotificationsRepository {
  @override
  Future<List<NotificationItem>> getNotifications() => Future.value(mockNotifications);

  @override
  Future<int> getUnreadCount() => Future.value(mockNotifications.where((n) => !n.isRead).length);

  @override
  Future<void> markAllRead() async {}
}
