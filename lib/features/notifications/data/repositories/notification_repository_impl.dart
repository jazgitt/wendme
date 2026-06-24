import '../../../../core/services/api_client.dart';
import '../../domain/entities/app_notification.dart';
import '../../domain/repositories/notification_repository.dart';

class NotificationRepositoryImpl implements NotificationRepository {
  NotificationRepositoryImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Stream<List<AppNotification>> watchNotifications(String memberId) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<void> markAsRead(String notificationId) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }
}
