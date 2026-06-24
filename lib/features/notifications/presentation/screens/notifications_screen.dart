import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/entities/app_notification.dart';
import '../../domain/entities/notification_type.dart';
import '../providers/notifications_providers.dart';

/// Notifications / "Alerts" screen (docs/prototype/wendme-prototype.html
/// `data-id="notifications"`, docs/specs.md §8): match found, ride-mate
/// joined (with a prompt to rate), and org-level updates. Tapping a
/// notification marks it read and deep-links to the relevant screen.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);

    return Scaffold(
      backgroundColor: AppColors.paper,
      body: session.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Error: $error')),
        data: (member) {
          if (member == null) return const SizedBox.shrink();
          return _NotificationsBody(memberId: member.id);
        },
      ),
    );
  }
}

class _NotificationsBody extends ConsumerWidget {
  const _NotificationsBody({required this.memberId});

  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(notificationsStreamProvider(memberId));

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 6),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back, color: AppColors.ink),
                ),
                const SizedBox(width: 4),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Alerts', style: AppTextStyles.h1.copyWith(fontSize: 22)),
                    Text(
                      'Matches, pickups and ride updates.',
                      style: AppTextStyles.tiny,
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: notifications.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Text('Could not load alerts: $error', style: AppTextStyles.muted),
              ),
              data: (list) {
                if (list.isEmpty) {
                  return Center(
                    child: Text('No alerts yet.', style: AppTextStyles.muted),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
                  itemCount: list.length,
                  itemBuilder: (context, index) {
                    final notification = list[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _NotificationCard(
                        notification: notification,
                        onTap: () => _handleTap(context, ref, notification),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleTap(
    BuildContext context,
    WidgetRef ref,
    AppNotification notification,
  ) async {
    if (notification.readAt == null) {
      await ref.read(notificationRepositoryProvider).markAsRead(notification.id);
    }

    if (!context.mounted) return;

    // Best-effort deep links: the rides/matching screens (Phase 1/2) may
    // not exist yet in this worktree, so route by literal path string
    // rather than importing AppRoutes constants that don't exist here.
    if (notification.relatedMatchId != null) {
      // TODO: confirm this route exists once Phase 1/2 (matching/connect) merges.
      context.push('/connect/${notification.relatedMatchId}');
    } else if (notification.relatedRideId != null) {
      // TODO: confirm this route exists once Phase 1 (live ride) merges.
      context.push('/live-ride/${notification.relatedRideId}');
    }
    // org_update and any other type with neither id: no navigation, just
    // mark read (handled above).
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.notification, required this.onTap});

  final AppNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isUnread = notification.readAt == null;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.md),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(
            color: isUnread ? AppColors.signal : AppColors.line,
            width: isUnread ? 1.4 : 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _NotificationIcon(type: notification.type),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    notification.title,
                    style: AppTextStyles.body.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(notification.body, style: AppTextStyles.tiny),
                  const SizedBox(height: 4),
                  Text(
                    _relativeTime(notification.createdAt),
                    style: AppTextStyles.tiny.copyWith(color: AppColors.slate2),
                  ),
                ],
              ),
            ),
            if (isUnread)
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: 4, left: 6),
                decoration: const BoxDecoration(
                  color: AppColors.signal,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _relativeTime(DateTime createdAt) {
    final diff = DateTime.now().difference(createdAt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${createdAt.day}/${createdAt.month}/${createdAt.year}';
  }
}

class _NotificationIcon extends StatelessWidget {
  const _NotificationIcon({required this.type});

  final NotificationType type;

  @override
  Widget build(BuildContext context) {
    final (icon, background, foreground) = switch (type) {
      NotificationType.matchFound => (
          Icons.check_circle,
          AppColors.signalTint,
          AppColors.signalDeep,
        ),
      NotificationType.requestReceived => (
          Icons.person_add,
          AppColors.signalTint,
          AppColors.signalDeep,
        ),
      NotificationType.requestAccepted => (
          Icons.thumb_up,
          AppColors.signalTint,
          AppColors.signalDeep,
        ),
      NotificationType.requestDeclined => (
          Icons.thumb_down,
          const Color(0xFFFDF1DD),
          const Color(0xFFA86A12),
        ),
      NotificationType.rideMateJoined => (
          Icons.star,
          const Color(0xFFEEF1F6),
          AppColors.slate,
        ),
      NotificationType.orgUpdate => (
          Icons.shield,
          const Color(0xFFEEF1F6),
          AppColors.slate,
        ),
    };

    return Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadii.sm),
      ),
      child: Icon(icon, color: foreground, size: 20),
    );
  }
}
