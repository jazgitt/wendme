import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/providers/api_client_provider.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../domain/entities/ride.dart';
import '../providers/rides_providers.dart';
import '../widgets/pending_requests_sheet.dart';

/// Driver flow — live ride (docs/specs.md §4 steps 6-7). Full-bleed map with
/// the driver's live position and route, the ride id banner, a list of
/// matched passengers (queried directly from `ride_matches` — matching
/// itself is Phase 2, not built here), and an End ride action.
class LiveRideScreen extends ConsumerStatefulWidget {
  const LiveRideScreen({required this.rideId, super.key});

  final String rideId;

  @override
  ConsumerState<LiveRideScreen> createState() => _LiveRideScreenState();
}

class _LiveRideScreenState extends ConsumerState<LiveRideScreen> {
  StreamSubscription<Position>? _positionSubscription;
  LatLng? _driverPosition;
  bool _ending = false;

  @override
  void initState() {
    super.initState();
    _startTrackingPosition();
  }

  Future<void> _startTrackingPosition() async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return;
    }
    _positionSubscription = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      ),
    ).listen((position) {
      if (!mounted) return;
      setState(() {
        _driverPosition = LatLng(position.latitude, position.longitude);
      });
    });
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    super.dispose();
  }

  Future<void> _endRide() async {
    setState(() => _ending = true);
    try {
      await ref.read(rideRepositoryProvider).endRide(widget.rideId);
      if (!mounted) return;
      context.go(AppRoutes.home);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not end ride: $e')),
      );
      setState(() => _ending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rideAsync = ref.watch(watchRideProvider(widget.rideId));

    return Scaffold(
      backgroundColor: AppColors.ink,
      body: rideAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Text(
            'Could not load ride: $error',
            style: AppTextStyles.body.copyWith(color: AppColors.white),
          ),
        ),
        data: (ride) => _LiveRideBody(
          ride: ride,
          driverPosition: _driverPosition,
          ending: _ending,
          onEndRide: _endRide,
        ),
      ),
    );
  }
}

class _LiveRideBody extends ConsumerWidget {
  const _LiveRideBody({
    required this.ride,
    required this.driverPosition,
    required this.ending,
    required this.onEndRide,
  });

  final Ride ride;
  final LatLng? driverPosition;
  final bool ending;
  final VoidCallback onEndRide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shortId = ride.id.length > 8 ? ride.id.substring(0, 8) : ride.id;

    return Column(
      children: [
        Expanded(
          flex: 5,
          child: Stack(
            children: [
              GoogleMap(
                initialCameraPosition: CameraPosition(
                  target: LatLng(
                    ride.origin.geoPoint.latitude,
                    ride.origin.geoPoint.longitude,
                  ),
                  zoom: 12,
                ),
                polylines: {
                  Polyline(
                    polylineId: const PolylineId('route'),
                    color: AppColors.signal,
                    width: 5,
                    points: ride.routePolyline
                        .map((p) => LatLng(p.latitude, p.longitude))
                        .toList(),
                  ),
                },
                markers: {
                  Marker(
                    markerId: const MarkerId('origin'),
                    position: LatLng(
                      ride.origin.geoPoint.latitude,
                      ride.origin.geoPoint.longitude,
                    ),
                    infoWindow: InfoWindow(title: ride.origin.label),
                  ),
                  Marker(
                    markerId: const MarkerId('destination'),
                    position: LatLng(
                      ride.destination.geoPoint.latitude,
                      ride.destination.geoPoint.longitude,
                    ),
                    infoWindow: InfoWindow(title: ride.destination.label),
                  ),
                  if (driverPosition != null)
                    Marker(
                      markerId: const MarkerId('driver'),
                      position: driverPosition!,
                      icon: BitmapDescriptor.defaultMarkerWithHue(
                        BitmapDescriptor.hueGreen,
                      ),
                      infoWindow: const InfoWindow(title: 'You'),
                    ),
                },
                zoomControlsEnabled: false,
                myLocationButtonEnabled: false,
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.only(top: 8, left: 8),
                  child: IconButton(
                    onPressed: () => context.go(AppRoutes.home),
                    icon: const Icon(Icons.arrow_back, color: AppColors.white),
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.ink.withValues(alpha: 0.6),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          flex: 4,
          child: Container(
            color: AppColors.paper,
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.signalTint,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Ride live',
                        style: AppTextStyles.tiny.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.signalDeep,
                        ),
                      ),
                    ),
                    Text(
                      'RIDE #${shortId.toUpperCase()}',
                      style: AppTextStyles.tiny.copyWith(
                        fontFamily: AppTextStyles.data.fontFamily,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _PendingRequestsButton(rideId: ride.id),
                const SizedBox(height: 10),
                Expanded(
                  child: _MatchedPassengersList(rideId: ride.id),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: ending ? null : onEndRide,
                    child: ending
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('End ride'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Confirmed passenger matches for this ride, queried directly from
/// `ride_matches` (docs/specs.md §6.4). Requested-but-unconfirmed matches
/// are surfaced separately via [_PendingRequestsButton]/
/// PendingRequestsSheet (docs/specs.md §7 step 2).
class _MatchedPassengersList extends ConsumerWidget {
  const _MatchedPassengersList({required this.rideId});

  final String rideId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final apiClient = ref.watch(apiClientProvider);
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: apiClient.supabase
          .from('ride_matches')
          .select('id, passenger_id, pickup_label, pickup_time, driver_detour_minutes')
          .eq('ride_id', rideId)
          .eq('status', 'confirmed')
          .then((rows) => (rows as List).cast<Map<String, dynamic>>()),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final matches = snapshot.data ?? const [];
        if (matches.isEmpty) {
          return Center(
            child: Text(
              'No passengers matched yet',
              style: AppTextStyles.muted,
            ),
          );
        }
        return ListView.separated(
          itemCount: matches.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final match = matches[index];
            final pickupTime = DateTime.parse(match['pickup_time'] as String);
            final detour = (match['driver_detour_minutes'] as num).round();
            return Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.line),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pickup ${TimeOfDay.fromDateTime(pickupTime).format(context)}',
                          style: AppTextStyles.body
                              .copyWith(fontWeight: FontWeight.w700, fontSize: 14.5),
                        ),
                        Text(
                          match['pickup_label'] as String,
                          style: AppTextStyles.tiny,
                        ),
                      ],
                    ),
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
            );
          },
        );
      },
    );
  }
}

/// Opens [PendingRequestsSheet] for this ride, badged with the current
/// count of requested-but-unresponded matches (docs/specs.md §7 step 2).
class _PendingRequestsButton extends ConsumerWidget {
  const _PendingRequestsButton({required this.rideId});

  final String rideId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingAsync = ref.watch(pendingRequestsProvider(rideId));
    final count = pendingAsync.value?.length ?? 0;

    return OutlinedButton(
      onPressed: () => showPendingRequestsSheet(context, rideId),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.person_add_alt, size: 18),
          const SizedBox(width: 8),
          Text(count > 0 ? 'Pending requests ($count)' : 'Pending requests'),
        ],
      ),
    );
  }
}
