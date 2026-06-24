import 'geo_point.dart';
import 'match_status.dart';

/// A candidate or confirmed pairing between one ride (driver) and one
/// passenger search. See docs/specs.md §6-7.
class RideMatch {
  const RideMatch({
    required this.id,
    required this.rideId,
    required this.driverId,
    required this.passengerId,
    required this.pickupPoint,
    required this.pickupLabel,
    required this.pickupTime,
    required this.passengerWalkMinutes,
    required this.driverDetourMinutes,
    required this.timeWindowDeviationMinutes,
    required this.score,
    required this.status,
    required this.requestedAt,
    this.respondedAt,
    this.confirmedAt,
    this.completedAt,
    this.cancelledAt,
    this.cancelledBy,
  });

  final String id;
  final String rideId;
  final String driverId;
  final String passengerId;

  final GeoPoint pickupPoint;
  final String pickupLabel;
  final DateTime pickupTime;

  final double passengerWalkMinutes;
  final double driverDetourMinutes;
  final double timeWindowDeviationMinutes;

  /// Combined ranking score per docs/specs.md §6.3 (lower is better).
  final double score;

  final MatchStatus status;
  final DateTime requestedAt;
  final DateTime? respondedAt;
  final DateTime? confirmedAt;
  final DateTime? completedAt;
  final DateTime? cancelledAt;

  /// Member id of whoever cancelled, when [status] is [MatchStatus.cancelled].
  final String? cancelledBy;
}
