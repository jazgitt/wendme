import 'address.dart';
import 'geo_point.dart';
import 'ride_status.dart';
import 'vehicle.dart';

class Ride {
  const Ride({
    required this.id,
    required this.driverId,
    required this.organizationId,
    required this.vehicle,
    required this.origin,
    required this.destination,
    required this.routePolyline,
    required this.departureTime,
    required this.seatsTotal,
    required this.seatsAvailable,
    required this.distanceMeters,
    required this.durationMinutes,
    required this.status,
    required this.createdAt,
    this.startedAt,
    this.completedAt,
    this.cancelledAt,
  });

  final String id;
  final String driverId;
  final String organizationId;
  final Vehicle vehicle;
  final Address origin;
  final Address destination;
  final List<GeoPoint> routePolyline;
  final DateTime departureTime;
  final int seatsTotal;
  final int seatsAvailable;
  final double distanceMeters;
  final int durationMinutes;
  final RideStatus status;
  final DateTime createdAt;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final DateTime? cancelledAt;
}
