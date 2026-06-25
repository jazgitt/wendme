import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../providers/rides_providers.dart';

/// Driver-side "pending requests" view (docs/specs.md §7 step 2 — not in
/// the original prototype, called out in the build plan as a needed
/// addition). Shows requested-but-not-yet-responded `ride_matches` for the
/// driver's current live ride, with Accept/Decline calling
/// MatchingRepository.respondToMatch.
Future<void> showPendingRequestsSheet(BuildContext context, String rideId) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.paper,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.lg)),
    ),
    builder: (context) => PendingRequestsSheet(rideId: rideId),
  );
}

class PendingRequestsSheet extends ConsumerWidget {
  const PendingRequestsSheet({required this.rideId, super.key});

  final String rideId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requestsAsync = ref.watch(pendingRequestsProvider(rideId));

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pending requests', style: AppTextStyles.h2),
            const SizedBox(height: 4),
            Text(
              'Passengers waiting for you to accept or decline.',
              style: AppTextStyles.tiny,
            ),
            const SizedBox(height: 16),
            requestsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => Text(
                'Could not load requests: $error',
                style: AppTextStyles.muted,
              ),
              data: (requests) {
                if (requests.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text('No pending requests right now.', style: AppTextStyles.muted),
                  );
                }
                return ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.5),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: requests.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      return _PendingRequestCard(request: requests[index]);
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _PendingRequestCard extends ConsumerStatefulWidget {
  const _PendingRequestCard({required this.request});

  final Map<String, dynamic> request;

  @override
  ConsumerState<_PendingRequestCard> createState() => _PendingRequestCardState();
}

class _PendingRequestCardState extends ConsumerState<_PendingRequestCard> {
  bool _responding = false;

  Future<void> _respond(bool accept) async {
    setState(() => _responding = true);
    try {
      await ref.read(matchingRepositoryProvider).respondToMatch(
            matchId: widget.request['id'] as String,
            accept: accept,
          );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not respond: $e')),
      );
    } finally {
      if (mounted) setState(() => _responding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final pickupTime = DateTime.parse(request['pickup_time'] as String);
    final detour = (request['driver_detour_minutes'] as num).round();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Pickup ${TimeOfDay.fromDateTime(pickupTime).format(context)}',
                style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700, fontSize: 14.5),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.paper,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text('+$detour min', style: AppTextStyles.tiny),
              ),
            ],
          ),
          Text(request['pickup_label'] as String, style: AppTextStyles.tiny),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _responding ? null : () => _respond(false),
                  child: const Text('Decline'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: _responding ? null : () => _respond(true),
                  child: _responding
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Accept'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
