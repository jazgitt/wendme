import '../../../../core/services/api_client.dart';
import '../../domain/entities/passenger_search.dart';
import '../../domain/entities/ride_match.dart';
import '../../domain/repositories/matching_repository.dart';

class MatchingRepositoryImpl implements MatchingRepository {
  MatchingRepositoryImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<List<RideMatch>> findCandidates(PassengerSearch search) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<RideMatch> requestMatch({
    required String rideId,
    required String passengerId,
    required RideMatch candidate,
  }) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<RideMatch> respondToMatch({
    required String matchId,
    required bool accept,
  }) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<void> cancelMatch({
    required String matchId,
    required String cancelledBy,
  }) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Stream<RideMatch> watchMatch(String matchId) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }
}
