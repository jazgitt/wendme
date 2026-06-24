import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/services/api_client.dart';
import '../../domain/entities/address.dart';
import '../../domain/entities/geo_point.dart';
import '../../domain/entities/ride.dart';
import '../../domain/entities/ride_status.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/repositories/ride_repository.dart';
import '../services/google_maps_service.dart';

/// See supabase/migrations/0001_init_schema.sql for the `rides`/`vehicles`
/// schema this maps to, and docs/specs.md §4/§6.4 for the driver-flow/ride
/// lifecycle behaviour this implements.
class RideRepositoryImpl implements RideRepository {
  RideRepositoryImpl(this._apiClient, {GoogleMapsService? mapsService})
      : _mapsService = mapsService ?? GoogleMapsService();

  final ApiClient _apiClient;
  final GoogleMapsService _mapsService;
  SupabaseClient get _db => _apiClient.supabase;

  /// Columns shared by every ride select. `origin_point_geojson`,
  /// `destination_point_geojson`, and `route_polyline_geojson` are PostgREST
  /// "computed columns" (SQL functions taking the `rides` row as their sole
  /// argument — see supabase/migrations/0003_ride_geojson_computed_columns.sql)
  /// that expose the underlying PostGIS geography columns as GeoJSON, since
  /// PostgREST's select syntax can't call st_asgeojson(...) inline and the
  /// raw geography columns would otherwise come back as WKB hex.
  static const _rideSelect = '''
    id, driver_id, organization_id, vehicle_id,
    origin_label, origin_address, destination_label, destination_address,
    departure_time, seats_total, seats_available, distance_meters,
    duration_minutes, status, created_at, started_at, completed_at, cancelled_at,
    origin_point_geojson, destination_point_geojson, route_polyline_geojson,
    vehicles!inner(id, owner_id, make, model, color, plate_number)
  ''';

  @override
  Future<Ride> publishRide({
    required String driverId,
    required String organizationId,
    required Vehicle vehicle,
    required Address origin,
    required Address destination,
    required DateTime departureTime,
    required int seatsTotal,
  }) async {
    // RideRepository.publishRide doesn't carry route data (distance,
    // duration, polyline) in its signature, so the route is (re)computed
    // here via the Directions API immediately before persisting — this
    // keeps the published ride's stored route guaranteed fresh/consistent
    // with origin/destination rather than trusting a value passed in from
    // the UI layer, at the cost of one extra API call per publish.
    final route = await _mapsService.getRoute(
      origin: origin.geoPoint,
      destination: destination.geoPoint,
    );

    final originWkt = _pointWkt(origin.geoPoint);
    final destinationWkt = _pointWkt(destination.geoPoint);
    final polylineWkt = _lineStringWkt(route.polyline);

    final row = await _db
        .from('rides')
        .insert({
          'driver_id': driverId,
          'organization_id': organizationId,
          'vehicle_id': vehicle.id,
          'origin_label': origin.label,
          'origin_address': origin.formattedAddress,
          'origin_point': originWkt,
          'destination_label': destination.label,
          'destination_address': destination.formattedAddress,
          'destination_point': destinationWkt,
          'route_polyline': polylineWkt,
          'departure_time': departureTime.toUtc().toIso8601String(),
          'seats_total': seatsTotal,
          'seats_available': seatsTotal,
          'distance_meters': route.distanceMeters,
          'duration_minutes': route.durationMinutes,
          'status': 'live',
        })
        .select('id')
        .single();

    return getRide(row['id'] as String);
  }

  @override
  Future<Ride> getRide(String rideId) async {
    final row = await _db
        .from('rides')
        .select(_rideSelect)
        .eq('id', rideId)
        .single();
    return RideRepositoryImpl.rideFromRow(row);
  }

  @override
  Stream<Ride> watchRide(String rideId) {
    // supabase_flutter v2's `.stream()` only supports plain column selects
    // on the base table — it can't include the computed GeoJSON columns
    // (or the vehicles join) used by `_rideSelect`, so the geography columns
    // would come back as raw WKB hex that's awkward to parse client-side.
    // Instead, `.stream()` is used purely as a change signal (any row change
    // on this id) and each emission triggers a full refetch via `getRide` —
    // simpler and more robust than hand-parsing WKB.
    return _db
        .from('rides')
        .stream(primaryKey: ['id'])
        .eq('id', rideId)
        .asyncMap((_) => getRide(rideId));
  }

  @override
  Future<List<Ride>> getLiveRides(String organizationId) async {
    final rows = await _db
        .from('rides')
        .select(_rideSelect)
        .eq('organization_id', organizationId)
        .eq('status', 'live');
    return (rows as List)
        .map((row) => RideRepositoryImpl.rideFromRow(row as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<void> endRide(String rideId) async {
    await _db
        .from('rides')
        .update({
          'status': 'completed',
          'completed_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', rideId);
  }

  @override
  Future<void> cancelRide(String rideId) async {
    await _db
        .from('rides')
        .update({
          'status': 'cancelled',
          'cancelled_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', rideId);
  }

  static String _pointWkt(GeoPoint point) {
    return 'SRID=4326;POINT(${point.longitude} ${point.latitude})';
  }

  static String _lineStringWkt(List<GeoPoint> points) {
    final coords = points
        .map((p) => '${p.longitude} ${p.latitude}')
        .join(', ');
    return 'SRID=4326;LINESTRING($coords)';
  }

  /// Visible for testing: maps a raw `rides` row (joined with `vehicles`,
  /// with geography columns exposed as GeoJSON via the computed columns in
  /// [_rideSelect]) into the `rides`-owned [Ride] entity.
  static Ride rideFromRow(Map<String, dynamic> row) {
    final vehicleRow = row['vehicles'] as Map<String, dynamic>;
    return Ride(
      id: row['id'] as String,
      driverId: row['driver_id'] as String,
      organizationId: row['organization_id'] as String,
      vehicle: Vehicle(
        id: vehicleRow['id'] as String,
        ownerId: vehicleRow['owner_id'] as String,
        make: vehicleRow['make'] as String,
        model: vehicleRow['model'] as String,
        color: vehicleRow['color'] as String,
        plateNumber: vehicleRow['plate_number'] as String,
      ),
      origin: Address(
        label: row['origin_label'] as String,
        formattedAddress: row['origin_address'] as String,
        geoPoint: _geoPointFromGeojson(
          row['origin_point_geojson'] as Map<String, dynamic>,
        ),
      ),
      destination: Address(
        label: row['destination_label'] as String,
        formattedAddress: row['destination_address'] as String,
        geoPoint: _geoPointFromGeojson(
          row['destination_point_geojson'] as Map<String, dynamic>,
        ),
      ),
      routePolyline: _lineStringFromGeojson(
        row['route_polyline_geojson'] as Map<String, dynamic>,
      ),
      departureTime: DateTime.parse(row['departure_time'] as String),
      seatsTotal: row['seats_total'] as int,
      seatsAvailable: row['seats_available'] as int,
      distanceMeters: (row['distance_meters'] as num).toDouble(),
      durationMinutes: row['duration_minutes'] as int,
      status: _statusFromString(row['status'] as String),
      createdAt: DateTime.parse(row['created_at'] as String),
      startedAt: row['started_at'] == null
          ? null
          : DateTime.parse(row['started_at'] as String),
      completedAt: row['completed_at'] == null
          ? null
          : DateTime.parse(row['completed_at'] as String),
      cancelledAt: row['cancelled_at'] == null
          ? null
          : DateTime.parse(row['cancelled_at'] as String),
    );
  }

  static GeoPoint _geoPointFromGeojson(Map<String, dynamic> geojson) {
    final coordinates = geojson['coordinates'] as List<dynamic>;
    return GeoPoint(
      latitude: (coordinates[1] as num).toDouble(),
      longitude: (coordinates[0] as num).toDouble(),
    );
  }

  static List<GeoPoint> _lineStringFromGeojson(Map<String, dynamic> geojson) {
    final coordinates = geojson['coordinates'] as List<dynamic>;
    return coordinates
        .map((c) => c as List<dynamic>)
        .map(
          (c) => GeoPoint(
            latitude: (c[1] as num).toDouble(),
            longitude: (c[0] as num).toDouble(),
          ),
        )
        .toList();
  }

  static RideStatus _statusFromString(String value) {
    return RideStatus.values.firstWhere((s) => s.name == value);
  }
}
