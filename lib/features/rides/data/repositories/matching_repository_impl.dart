import 'dart:math' as math;

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/services/api_client.dart';
import '../../../../core/utils/enum_utils.dart';
import '../../domain/entities/geo_point.dart';
import '../../domain/entities/match_status.dart';
import '../../domain/entities/passenger_search.dart';
import '../../domain/entities/ride_match.dart';
import '../../domain/entities/time_mode.dart';
import '../../domain/repositories/matching_repository.dart';
import '../../domain/repositories/ride_repository.dart';
import '../services/google_maps_service.dart';
import '../services/postgis_codec.dart';

/// Ranking weights from docs/specs.md §6.3:
/// `score = passenger_walk_minutes * W_walk + driver_detour_minutes *
/// W_detour + time_window_deviation_minutes * W_time`. Per the spec these
/// are meant to become server-side config eventually (tunable from real
/// usage data without a release) — not a blocker for v1, hardcoded here.
const kWalkWeight = 1.0;
const kDetourWeight = 1.0;
const kTimeWeight = 0.5;

/// Maximum walking distance (metres) a passenger is asked to walk to a
/// candidate pickup point, per docs/specs.md §6.2.
const _kMaxWalkMeters = 600.0;

/// Average walking speed used to convert walking distance to minutes.
/// docs/specs.md §6.2 doesn't pin an exact conversion — 5 km/h is a
/// standard "average adult walking pace" assumption, documented here since
/// it's not in the spec.
const _kWalkingSpeedKmh = 5.0;

/// Default corridor/time-window tolerances, matching the defaults baked
/// into the `candidate_rides_for_passenger` RPC
/// (supabase/migrations/0002_matching_rls.sql) — kept here too since the
/// RPC call below passes them explicitly rather than relying on Postgres
/// defaults, for clarity at the call site.
const _kCorridorMeters = 1000.0;
const _kNowToleranceMinutes = 10.0;
const _kTimeToleranceMinutes = 10.0;

/// See docs/specs.md §6 (candidate eligibility, pickup-point, and ranking)
/// and §7 (explicit two-sided confirmation). Backed by:
/// - `candidate_rides_for_passenger` RPC (supabase/migrations/0002_matching_rls.sql)
///   for corridor/time-window eligibility filtering (§6.1).
/// - in-Dart geometry (this file) for the candidate pickup point (§6.2).
/// - `GoogleMapsService.getRoute` for driver detour (§6.2).
/// - the `ride_matches` table (supabase/migrations/0001_init_schema.sql) for
///   persisted requests (§7).
class MatchingRepositoryImpl implements MatchingRepository {
  MatchingRepositoryImpl(
    this._apiClient, {
    required RideRepository rideRepository,
    GoogleMapsService? mapsService,
  })  : _rideRepository = rideRepository,
        _mapsService = mapsService ?? GoogleMapsService();

  final ApiClient _apiClient;
  final RideRepository _rideRepository;
  final GoogleMapsService _mapsService;
  SupabaseClient get _db => _apiClient.supabase;

  /// `pickup_point_geojson` is a PostgREST computed column (see
  /// supabase/migrations/0005_ride_matches_pickup_point_geojson.sql) that
  /// exposes `ride_matches.pickup_point` (a PostGIS geography column) as
  /// GeoJSON, same pattern as `rides`' origin/destination/polyline computed
  /// columns from Phase 1 (0003_ride_geojson_computed_columns.sql) — avoids
  /// hand-parsing WKB hex client-side.
  static const _matchSelect = '''
    id, ride_id, driver_id, passenger_id,
    pickup_label, pickup_time, passenger_walk_minutes, driver_detour_minutes,
    time_window_deviation_minutes, score, status,
    requested_at, responded_at, confirmed_at, completed_at, cancelled_at,
    cancelled_by, pickup_point_geojson
  ''';

  @override
  Future<List<RideMatch>> findCandidates(PassengerSearch search) async {
    final originWkt = PostGisCodec.pointWkt(search.origin.geoPoint);
    final destinationWkt = PostGisCodec.pointWkt(search.destination.geoPoint);

    final candidateRows = await _db.rpc<List<dynamic>>(
      'candidate_rides_for_passenger',
      params: {
        'p_origin': originWkt,
        'p_destination': destinationWkt,
        'p_time_mode': _timeModeParam(search.timeMode),
        'p_requested_time': search.requestedTime?.toUtc().toIso8601String(),
        'p_corridor_meters': _kCorridorMeters,
        'p_now_tolerance_minutes': _kNowToleranceMinutes,
        'p_time_tolerance_minutes': _kTimeToleranceMinutes,
      },
    );

    final rideIds = candidateRows
        .map((row) => (row as Map<String, dynamic>)['id'] as String)
        .toList();
    if (rideIds.isEmpty) return [];

    // Re-fetch each candidate via the existing, already-working
    // RideRepository.getRide rather than hand-parsing the RPC's raw WKB
    // geography columns — slightly more round trips, but reuses Phase 1's
    // GeoJSON parsing instead of duplicating it (see class doc above).
    final rides = await Future.wait(rideIds.map(_rideRepository.getRide));

    // Compute each candidate's pickup point synchronously first (cheap, pure
    // geometry), then fetch detour routes for the surviving candidates in
    // parallel rather than one-by-one — with each candidate's Directions API
    // call isolated so a single failing route lookup just drops that
    // candidate instead of failing the whole search (docs/specs.md §6.1
    // treats "zero eligible candidates" as a graceful state, not an error).
    final pickupsByRideId = <String, ({GeoPoint point, double distanceMeters})>{};
    for (final ride in rides) {
      final pickup = _closestPointOnPolyline(
        ride.routePolyline,
        search.origin.geoPoint,
      );
      if (pickup != null) pickupsByRideId[ride.id] = pickup; // else beyond the 600m walking cap.
    }

    final routeResults = await Future.wait(
      rides.where((ride) => pickupsByRideId.containsKey(ride.id)).map((ride) async {
        final pickup = pickupsByRideId[ride.id]!;
        try {
          final viaPickupRoute = await _mapsService.getRoute(
            origin: ride.origin.geoPoint,
            destination: ride.destination.geoPoint,
            waypoints: [pickup.point],
          );
          return (ride: ride, pickup: pickup, route: viaPickupRoute);
        } catch (_) {
          return null;
        }
      }),
    );

    final candidates = <RideMatch>[];
    for (final result in routeResults) {
      if (result == null) continue;
      final ride = result.ride;
      final pickup = result.pickup;

      final walkMinutes = _metersToWalkMinutes(pickup.distanceMeters);
      final detourMinutes = math.max(
        0,
        result.route.durationMinutes - ride.durationMinutes,
      ).toDouble();
      final timeDeviationMinutes = _timeWindowDeviationMinutes(
        search: search,
        rideDepartureTime: ride.departureTime,
      );

      final score = walkMinutes * kWalkWeight +
          detourMinutes * kDetourWeight +
          timeDeviationMinutes * kTimeWeight;

      candidates.add(
        RideMatch(
          // Not yet a persisted ride_matches row — this candidate only
          // becomes a real row (with a real id) via requestMatch(). The id
          // here is a deterministic, ephemeral placeholder so the UI has
          // something stable to key widgets on before that happens; it
          // must never be sent to the backend as a real match id.
          id: 'candidate-${ride.id}',
          rideId: ride.id,
          driverId: ride.driverId,
          passengerId: search.passengerId,
          pickupPoint: pickup.point,
          pickupLabel: '${pickup.distanceMeters.round()} m from your route',
          pickupTime: ride.departureTime,
          passengerWalkMinutes: walkMinutes,
          driverDetourMinutes: detourMinutes,
          timeWindowDeviationMinutes: timeDeviationMinutes,
          score: score,
          status: MatchStatus.requested,
          requestedAt: DateTime.now().toUtc(),
        ),
      );
    }

    // Sort ascending by score (lower is better); ties broken by higher
    // driver rating, then earliest departure (§6.3).
    final driverIds = candidates.map((c) => c.driverId).toSet().toList();
    final ratingsByDriverId = await _driverRatings(driverIds);
    final rideById = {for (final ride in rides) ride.id: ride};

    candidates.sort((a, b) {
      final scoreCompare = a.score.compareTo(b.score);
      if (scoreCompare != 0) return scoreCompare;
      final ratingA = ratingsByDriverId[a.driverId] ?? 0.0;
      final ratingB = ratingsByDriverId[b.driverId] ?? 0.0;
      final ratingCompare = ratingB.compareTo(ratingA); // higher rating wins
      if (ratingCompare != 0) return ratingCompare;
      final departureA = rideById[a.rideId]!.departureTime;
      final departureB = rideById[b.rideId]!.departureTime;
      return departureA.compareTo(departureB);
    });

    return candidates;
  }

  @override
  Future<RideMatch> requestMatch({
    required String rideId,
    required String passengerId,
    required RideMatch candidate,
  }) async {
    final row = await _db
        .from('ride_matches')
        .insert({
          'ride_id': rideId,
          'driver_id': candidate.driverId,
          'passenger_id': passengerId,
          'pickup_point': PostGisCodec.pointWkt(candidate.pickupPoint),
          'pickup_label': candidate.pickupLabel,
          'pickup_time': candidate.pickupTime.toUtc().toIso8601String(),
          'passenger_walk_minutes': candidate.passengerWalkMinutes,
          'driver_detour_minutes': candidate.driverDetourMinutes,
          'time_window_deviation_minutes': candidate.timeWindowDeviationMinutes,
          'score': candidate.score,
          'status': 'requested',
        })
        .select(_matchSelect)
        .single();

    return _matchFromRow(row);
  }

  @override
  Future<RideMatch> respondToMatch({
    required String matchId,
    required bool accept,
  }) async {
    // Ambiguity resolution (docs/specs.md §6.4 vs §7): §6.4's literal state
    // list implies Requested -> Accepted -> Confirmed as separate steps, but
    // §7's narrative says "Only once the driver accepts does the ride move
    // to locked in/confirmed status and the Connect screen unlocks" — i.e.
    // driver-accepts IS the confirm action, with no meaningful intermediate
    // state a UI would ever observe. This impl collapses accept-and-confirm
    // into one step: accept => status='confirmed' directly (skipping a
    // separate 'accepted' value at rest), matching the narrative and saving
    // the passenger an extra round trip waiting on a state nobody acts on.
    //
    // The seats_available decrement (and flipping the ride to 'full') used
    // to happen here as a second, separate round trip — a real race if two
    // requests for the same ride were accepted in close succession. It's now
    // done atomically by the `guard_ride_match_transition` trigger
    // (supabase/migrations/0006_hardening.sql) in the same statement as the
    // status change, which also enforces that only the driver may transition
    // a 'requested' match to 'confirmed'/'declined'.
    final now = DateTime.now().toUtc().toIso8601String();
    final row = await _db
        .from('ride_matches')
        .update({
          'status': accept ? 'confirmed' : 'declined',
          'responded_at': now,
          if (accept) 'confirmed_at': now,
        })
        .eq('id', matchId)
        .select(_matchSelect)
        .single();

    return _matchFromRow(row);
  }

  @override
  Future<void> cancelMatch({
    required String matchId,
    required String cancelledBy,
  }) async {
    // If the match was 'confirmed', `guard_ride_match_transition`
    // (supabase/migrations/0006_hardening.sql) restores the ride's
    // seats_available (and un-fulls it) atomically as part of this update.
    await _db
        .from('ride_matches')
        .update({
          'status': 'cancelled',
          'cancelled_at': DateTime.now().toUtc().toIso8601String(),
          'cancelled_by': cancelledBy,
        })
        .eq('id', matchId);
  }

  @override
  Stream<RideMatch> watchMatch(String matchId) {
    // Same change-signal-then-refetch pattern as RideRepositoryImpl.watchRide
    // (see lib/features/rides/data/repositories/ride_repository_impl.dart) —
    // `.stream()` only supports plain column selects on the base table, so
    // it's used purely to detect a change, with a full refetch (via the
    // richer `_matchFromRow`-shaped select) on every emission.
    return _db
        .from('ride_matches')
        .stream(primaryKey: ['id'])
        .eq('id', matchId)
        .asyncMap((_) => _getMatch(matchId));
  }

  Future<RideMatch> _getMatch(String matchId) async {
    final row = await _db
        .from('ride_matches')
        .select(_matchSelect)
        .eq('id', matchId)
        .single();
    return _matchFromRow(row);
  }

  /// Driver ratings keyed by member id — no MemberRepository exists (per
  /// CLAUDE.md, only `auth`'s AuthRepository, which doesn't expose
  /// lookup-by-id), so this queries the `members` table directly via
  /// ApiClient, same spirit as Phase 1's direct vehicles-table queries in
  /// rides_providers.dart.
  Future<Map<String, double>> _driverRatings(List<String> driverIds) async {
    if (driverIds.isEmpty) return {};
    final rows = await _db
        .from('members')
        .select('id, rating')
        .inFilter('id', driverIds);
    return {
      for (final row in (rows as List).cast<Map<String, dynamic>>())
        row['id'] as String: (row['rating'] as num).toDouble(),
    };
  }

  static String _timeModeParam(TimeMode mode) {
    switch (mode) {
      case TimeMode.now:
        return 'now';
      case TimeMode.scheduled:
        return 'scheduled';
      case TimeMode.later:
        return 'later';
    }
  }

  /// Time window deviation per docs/specs.md §6.3: 0 for "now"/"later"
  /// (already inside the RPC's eligible window), or the absolute difference
  /// in minutes between the candidate's departure time and the passenger's
  /// requested time for "scheduled".
  static double _timeWindowDeviationMinutes({
    required PassengerSearch search,
    required DateTime rideDepartureTime,
  }) {
    if (search.timeMode != TimeMode.scheduled || search.requestedTime == null) {
      return 0;
    }
    return rideDepartureTime
        .difference(search.requestedTime!)
        .inSeconds
        .abs() /
        60.0;
  }

  static double _metersToWalkMinutes(double meters) {
    // 5 km/h assumption documented in the _kWalkingSpeedKmh doc comment
    // above (docs/specs.md §6.2 doesn't pin an exact conversion).
    const kmh = _kWalkingSpeedKmh;
    final hours = (meters / 1000) / kmh;
    return hours * 60;
  }

  /// Finds the point on [polyline] closest to [target], by checking the
  /// closest point on every line *segment* (not just vertices) via standard
  /// 2D point-to-segment projection. Lat/lng are treated as locally-flat
  /// (an acceptable approximation at these short, sub-corridor distances —
  /// avoids a paid API call per candidate point per docs/specs.md §6.2).
  /// Returns null if the closest point is beyond [_kMaxWalkMeters].
  static ({GeoPoint point, double distanceMeters})? _closestPointOnPolyline(
    List<GeoPoint> polyline,
    GeoPoint target,
  ) {
    if (polyline.isEmpty) return null;
    if (polyline.length == 1) {
      final d = _haversineMeters(polyline.first, target);
      return d <= _kMaxWalkMeters ? (point: polyline.first, distanceMeters: d) : null;
    }

    GeoPoint? bestPoint;
    var bestDistance = double.infinity;

    for (var i = 0; i < polyline.length - 1; i++) {
      final segmentStart = polyline[i];
      final segmentEnd = polyline[i + 1];
      final projected = _closestPointOnSegment(segmentStart, segmentEnd, target);
      final distance = _haversineMeters(projected, target);
      if (distance < bestDistance) {
        bestDistance = distance;
        bestPoint = projected;
      }
    }

    if (bestPoint == null || bestDistance > _kMaxWalkMeters) return null;
    return (point: bestPoint, distanceMeters: bestDistance);
  }

  /// Projects [target] onto the segment [a]-[b], treating lat/lng as a
  /// locally-flat 2D plane (fine at sub-km scale). Clamps to the segment's
  /// endpoints if the perpendicular projection falls outside it.
  static GeoPoint _closestPointOnSegment(GeoPoint a, GeoPoint b, GeoPoint target) {
    final ax = a.longitude, ay = a.latitude;
    final bx = b.longitude, by = b.latitude;
    final tx = target.longitude, ty = target.latitude;

    final abx = bx - ax;
    final aby = by - ay;
    final lengthSquared = abx * abx + aby * aby;

    if (lengthSquared == 0) return a; // a == b

    final t = ((tx - ax) * abx + (ty - ay) * aby) / lengthSquared;
    final clampedT = t.clamp(0.0, 1.0);

    return GeoPoint(
      latitude: ay + clampedT * aby,
      longitude: ax + clampedT * abx,
    );
  }

  /// Great-circle distance in metres between two [GeoPoint]s.
  static double _haversineMeters(GeoPoint a, GeoPoint b) {
    const earthRadiusMeters = 6371000.0;
    final lat1 = _degToRad(a.latitude);
    final lat2 = _degToRad(b.latitude);
    final deltaLat = _degToRad(b.latitude - a.latitude);
    final deltaLng = _degToRad(b.longitude - a.longitude);

    final sinDLat = math.sin(deltaLat / 2);
    final sinDLng = math.sin(deltaLng / 2);
    final h = sinDLat * sinDLat +
        math.cos(lat1) * math.cos(lat2) * sinDLng * sinDLng;
    final c = 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
    return earthRadiusMeters * c;
  }

  static double _degToRad(double deg) => deg * math.pi / 180;

  static RideMatch _matchFromRow(Map<String, dynamic> row) {
    return RideMatch(
      id: row['id'] as String,
      rideId: row['ride_id'] as String,
      driverId: row['driver_id'] as String,
      passengerId: row['passenger_id'] as String,
      pickupPoint: PostGisCodec.geoPointFromGeojson(
        row['pickup_point_geojson'] as Map<String, dynamic>,
      ),
      pickupLabel: row['pickup_label'] as String,
      pickupTime: DateTime.parse(row['pickup_time'] as String),
      passengerWalkMinutes: (row['passenger_walk_minutes'] as num).toDouble(),
      driverDetourMinutes: (row['driver_detour_minutes'] as num).toDouble(),
      timeWindowDeviationMinutes:
          (row['time_window_deviation_minutes'] as num).toDouble(),
      score: (row['score'] as num).toDouble(),
      status: _statusFromString(row['status'] as String),
      requestedAt: DateTime.parse(row['requested_at'] as String),
      respondedAt: row['responded_at'] == null
          ? null
          : DateTime.parse(row['responded_at'] as String),
      confirmedAt: row['confirmed_at'] == null
          ? null
          : DateTime.parse(row['confirmed_at'] as String),
      completedAt: row['completed_at'] == null
          ? null
          : DateTime.parse(row['completed_at'] as String),
      cancelledAt: row['cancelled_at'] == null
          ? null
          : DateTime.parse(row['cancelled_at'] as String),
      cancelledBy: row['cancelled_by'] as String?,
    );
  }

  static MatchStatus _statusFromString(String value) {
    return enumFromName(MatchStatus.values, value);
  }
}
