import '../../../../core/services/api_client.dart';
import '../../domain/entities/address.dart';
import '../../domain/entities/ride.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/repositories/ride_repository.dart';

class RideRepositoryImpl implements RideRepository {
  RideRepositoryImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<Ride> publishRide({
    required String driverId,
    required String organizationId,
    required Vehicle vehicle,
    required Address origin,
    required Address destination,
    required DateTime departureTime,
    required int seatsTotal,
  }) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<Ride> getRide(String rideId) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Stream<Ride> watchRide(String rideId) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<List<Ride>> getLiveRides(String organizationId) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<void> endRide(String rideId) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<void> cancelRide(String rideId) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }
}
