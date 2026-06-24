import '../entities/app_notification.dart';

abstract class NotificationRepository {
  Stream<List<AppNotification>> watchNotifications(String memberId);

  Future<void> markAsRead(String notificationId);
}
