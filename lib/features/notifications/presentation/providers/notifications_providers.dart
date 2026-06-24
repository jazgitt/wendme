import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/api_client_provider.dart';
import '../../data/repositories/notification_repository_impl.dart';
import '../../domain/entities/app_notification.dart';
import '../../domain/repositories/notification_repository.dart';

final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  return NotificationRepositoryImpl(ref.read(apiClientProvider));
});

/// Live notifications for [memberId], newest first (see
/// NotificationRepository.watchNotifications). Keyed by member id so the
/// stream is re-created if the signed-in member changes.
final notificationsStreamProvider = StreamProvider.autoDispose
    .family<List<AppNotification>, String>((ref, memberId) {
  return ref.read(notificationRepositoryProvider).watchNotifications(memberId);
});

/// Unread notification count for [memberId], derived from the same stream
/// the notifications screen renders — kept simple rather than introducing a
/// second backend query for the badge.
final unreadNotificationsCountProvider = Provider.autoDispose
    .family<int, String>((ref, memberId) {
  final notifications = ref.watch(notificationsStreamProvider(memberId));
  return notifications.maybeWhen(
    data: (list) => list.where((n) => n.readAt == null).length,
    orElse: () => 0,
  );
});
