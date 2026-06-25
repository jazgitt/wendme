import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/providers/api_client_provider.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/entities/match_status.dart';
import '../../domain/entities/ride_match.dart';
import '../providers/rides_providers.dart';

/// Passenger flow — match found (docs/specs.md §5 step 6, §7 step 1).
/// Layout follows docs/prototype/wendme-prototype.html's `data-id="match"`
/// section: best-ranked driver card, suggested pickup point, trip stats,
/// and a "Request to join" CTA. After requesting, this screen watches the
/// match (docs/specs.md §7 step 2-3 — driver must explicitly accept) and
/// auto-navigates to Connect once confirmed, or lets the passenger move to
/// the next-ranked candidate (or back to Searching) on decline.
class MatchFoundScreen extends ConsumerStatefulWidget {
  const MatchFoundScreen({super.key});

  @override
  ConsumerState<MatchFoundScreen> createState() => _MatchFoundScreenState();
}

class _MatchFoundScreenState extends ConsumerState<MatchFoundScreen> {
  bool _requesting = false;
  String? _pendingMatchId;
  String? _error;

  Future<void> _requestToJoin(RideMatch candidate) async {
    final session = ref.read(sessionProvider).value;
    if (session == null) return;

    setState(() {
      _requesting = true;
      _error = null;
    });
    try {
      final persisted = await ref.read(matchingRepositoryProvider).requestMatch(
            rideId: candidate.rideId,
            passengerId: session.id,
            candidate: candidate,
          );
      if (!mounted) return;
      setState(() => _pendingMatchId = persisted.id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not send request: $e');
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  void _tryNextCandidate() {
    setState(() => _pendingMatchId = null);
    ref.read(candidatesProvider.notifier).dropFirst();
    final remaining = ref.read(candidatesProvider);
    if (remaining.isEmpty) {
      context.go(AppRoutes.searching);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pendingMatchId = _pendingMatchId;
    if (pendingMatchId != null) {
      return _WaitingForDriverView(
        matchId: pendingMatchId,
        onDeclined: _tryNextCandidate,
      );
    }

    final candidates = ref.watch(candidatesProvider);
    if (candidates.isEmpty) {
      return Scaffold(
        backgroundColor: AppColors.paper,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('No candidates to show', style: AppTextStyles.h3),
                const SizedBox(height: 10),
                ElevatedButton(
                  onPressed: () => context.go(AppRoutes.searching),
                  child: const Text('Back to searching'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final top = candidates.first;
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(22),
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => context.pop(),
                  icon: const Icon(Icons.arrow_back, color: AppColors.ink),
                ),
                const SizedBox(width: 4),
                Text('Match found', style: AppTextStyles.h2),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.signalTint,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Best match · closest pickup',
                style: AppTextStyles.tiny.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.signalDeep,
                ),
              ),
            ),
            const SizedBox(height: 14),
            _DriverCard(candidate: top),
            const SizedBox(height: 14),
            _PickupPointCard(candidate: top),
            const SizedBox(height: 14),
            _TripStatsRow(candidate: top),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: AppTextStyles.muted.copyWith(color: Colors.red)),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _requesting ? null : () => _requestToJoin(top),
                child: _requesting
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Request to join'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Driver name/rating/vehicle for the top candidate — queried directly via
/// the `members`/`vehicles` tables since no MemberRepository exists (see
/// docs/specs.md repository ownership; same pattern as
/// MatchingRepositoryImpl._driverRatings).
class _DriverCard extends ConsumerWidget {
  const _DriverCard({required this.candidate});

  final RideMatch candidate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final apiClient = ref.watch(apiClientProvider);
    return FutureBuilder<Map<String, dynamic>?>(
      future: apiClient.supabase
          .from('members')
          .select('full_name, rating')
          .eq('id', candidate.driverId)
          .maybeSingle(),
      builder: (context, memberSnapshot) {
        return FutureBuilder<Map<String, dynamic>?>(
          future: apiClient.supabase
              .from('rides')
              .select('vehicles!inner(make, model, color, plate_number)')
              .eq('id', candidate.rideId)
              .maybeSingle(),
          builder: (context, rideSnapshot) {
            final member = memberSnapshot.data;
            final vehicle = rideSnapshot.data?['vehicles'] as Map<String, dynamic>?;
            final name = member?['full_name'] as String? ?? 'Driver';
            final rating = (member?['rating'] as num?)?.toDouble() ?? 5.0;
            final initials = name.isNotEmpty
                ? name.trim().split(' ').map((p) => p.isNotEmpty ? p[0] : '').take(2).join()
                : '?';
            final pickupTime = TimeOfDay.fromDateTime(candidate.pickupTime).format(context);

            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: AppColors.inkSoft,
                        child: Text(initials, style: AppTextStyles.body.copyWith(color: AppColors.white)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  name,
                                  style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w800, fontSize: 16),
                                ),
                                const SizedBox(width: 6),
                                const Icon(Icons.verified, color: AppColors.signal, size: 16),
                              ],
                            ),
                            Text(
                              '★ ${rating.toStringAsFixed(1)}',
                              style: AppTextStyles.tiny,
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(pickupTime, style: AppTextStyles.data.copyWith(fontWeight: FontWeight.w800, fontSize: 17)),
                          Text('pickup', style: AppTextStyles.tiny),
                        ],
                      ),
                    ],
                  ),
                  if (vehicle != null) ...[
                    const Divider(height: 24, color: AppColors.line),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${vehicle['make']} ${vehicle['model']} · ${vehicle['color']}',
                          style: AppTextStyles.tiny.copyWith(fontWeight: FontWeight.w600),
                        ),
                        Text(vehicle['plate_number'] as String, style: AppTextStyles.data),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _PickupPointCard extends StatelessWidget {
  const _PickupPointCard({required this.candidate});

  final RideMatch candidate;

  @override
  Widget build(BuildContext context) {
    final walkMinutes = candidate.passengerWalkMinutes.round();
    return Container(
      padding: const EdgeInsets.all(16),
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
              Text('Pickup point', style: AppTextStyles.h3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.paper,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text('$walkMinutes min walk', style: AppTextStyles.tiny),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(candidate.pickupLabel, style: AppTextStyles.tiny),
        ],
      ),
    );
  }
}

class _TripStatsRow extends StatelessWidget {
  const _TripStatsRow({required this.candidate});

  final RideMatch candidate;

  @override
  Widget build(BuildContext context) {
    final totalMinutes =
        (candidate.passengerWalkMinutes + candidate.driverDetourMinutes).round();
    return Row(
      children: [
        Expanded(child: _Stat(value: '${totalMinutes}m', label: 'Total trip')),
        Expanded(
          child: _Stat(
            value: '${candidate.passengerWalkMinutes.round()}m',
            label: 'Your walk',
          ),
        ),
        Expanded(
          child: _Stat(
            value: '+${candidate.driverDetourMinutes.round()}m',
            label: 'Driver detour',
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: AppTextStyles.data.copyWith(fontWeight: FontWeight.w800, fontSize: 16)),
        Text(label, style: AppTextStyles.tiny),
      ],
    );
  }
}

/// Shown after "Request to join" — watches the persisted match (docs/
/// specs.md §7 step 2-3) and reacts to the driver's response.
class _WaitingForDriverView extends ConsumerWidget {
  const _WaitingForDriverView({required this.matchId, required this.onDeclined});

  final String matchId;
  final VoidCallback onDeclined;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final matchAsync = ref.watch(watchMatchProvider(matchId));

    ref.listen(watchMatchProvider(matchId), (previous, next) {
      final match = next.value;
      if (match == null) return;
      if (match.status == MatchStatus.confirmed) {
        context.go(AppRoutes.connect.replaceFirst(':matchId', match.id));
      } else if (match.status == MatchStatus.declined) {
        onDeclined();
      }
    });

    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: matchAsync.when(
              loading: () => const CircularProgressIndicator(),
              error: (error, _) => Text(
                'Could not check request status: $error',
                style: AppTextStyles.muted,
                textAlign: TextAlign.center,
              ),
              data: (_) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 18),
                  Text('Waiting for the driver to accept…', style: AppTextStyles.h3),
                  const SizedBox(height: 6),
                  Text(
                    'You will be taken to the Connect screen as soon as they confirm.',
                    style: AppTextStyles.tiny,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
