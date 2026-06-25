import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/services/api_client.dart';
import '../../domain/entities/app_notification.dart';
import '../../domain/entities/notification_type.dart';
import '../../domain/repositories/notification_repository.dart';

/// See supabase/migrations/0001_init_schema.sql for the `notifications`
/// table this maps to, and supabase/migrations/0004_notifications.sql for
/// the triggers that populate it, and docs/specs.md §8 for the notification
/// types/deep-link expectations this repository serves.
class NotificationRepositoryImpl implements NotificationRepository {
  NotificationRepositoryImpl(this._apiClient);

  final ApiClient _apiClient;
  SupabaseClient get _db => _apiClient.supabase;

  @override
  Stream<List<AppNotification>> watchNotifications(String memberId) {
    return _db
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('recipient_id', memberId)
        .order('created_at', ascending: false)
        .map(
          (rows) => rows
              // One malformed/forward-incompatible row (e.g. a `type` value
              // added server-side before this enum catches up) must not
              // throw inside this map and permanently break the whole
              // stream for the user — skip just that row instead.
              .map((row) {
                try {
                  return NotificationRepositoryImpl.notificationFromRow(row);
                } catch (_) {
                  return null;
                }
              })
              .whereType<AppNotification>()
              .toList(),
        );
  }

  @override
  Future<void> markAsRead(String notificationId) async {
    await _db
        .from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', notificationId);
  }

  /// Visible for testing: maps a raw `notifications` row (as returned by
  /// supabase_flutter) to the `notifications`-owned [AppNotification] entity.
  @visibleForTesting
  static AppNotification notificationFromRow(Map<String, dynamic> row) {
    return AppNotification(
      id: row['id'] as String,
      recipientId: row['recipient_id'] as String,
      type: NotificationRepositoryImpl.typeFromString(row['type'] as String),
      title: row['title'] as String,
      body: row['body'] as String,
      relatedRideId: row['related_ride_id'] as String?,
      relatedMatchId: row['related_match_id'] as String?,
      createdAt: DateTime.parse(row['created_at'] as String),
      readAt: row['read_at'] == null
          ? null
          : DateTime.parse(row['read_at'] as String),
    );
  }

  /// Visible for testing: maps the Postgres `notifications.type` check
  /// constraint values (see 0001_init_schema.sql) to [NotificationType].
  @visibleForTesting
  static NotificationType typeFromString(String value) {
    switch (value) {
      case 'match_found':
        return NotificationType.matchFound;
      case 'request_received':
        return NotificationType.requestReceived;
      case 'request_accepted':
        return NotificationType.requestAccepted;
      case 'request_declined':
        return NotificationType.requestDeclined;
      case 'ride_mate_joined':
        return NotificationType.rideMateJoined;
      case 'org_update':
        return NotificationType.orgUpdate;
      default:
        throw ArgumentError('Unknown notification type: $value');
    }
  }
}
