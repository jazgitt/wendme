import 'notification_type.dart';

class AppNotification {
  const AppNotification({
    required this.id,
    required this.recipientId,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.relatedRideId,
    this.relatedMatchId,
    this.readAt,
  });

  final String id;
  final String recipientId;
  final NotificationType type;
  final String title;
  final String body;
  final String? relatedRideId;
  final String? relatedMatchId;
  final DateTime createdAt;
  final DateTime? readAt;
}
