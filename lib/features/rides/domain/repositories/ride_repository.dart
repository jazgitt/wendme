import '../entities/address.dart';
import '../entities/ride.dart';
import '../entities/vehicle.dart';

/// See docs/specs.md §4, §6.4.
abstract class RideRepository {
  Future<Ride> publishRide({
    required String driverId,
    required String organizationId,
    required Vehicle vehicle,
    required Address origin,
    required Address destination,
    required DateTime departureTime,
    required int seatsTotal,
  });

  Future<Ride> getRide(String rideId);

  /// Live updates for a single ride (seat count, status, position).
  Stream<Ride> watchRide(String rideId);

  /// Rides currently visible to passenger search within [organizationId].
  Future<List<Ride>> getLiveRides(String organizationId);

  Future<void> endRide(String rideId);

  Future<void> cancelRide(String rideId);
}
