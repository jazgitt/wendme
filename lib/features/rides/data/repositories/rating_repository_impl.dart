import '../../../../core/services/api_client.dart';
import '../../domain/entities/rating.dart';
import '../../domain/repositories/rating_repository.dart';

class RatingRepositoryImpl implements RatingRepository {
  RatingRepositoryImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<void> submitRating(Rating rating) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<List<Rating>> getRatingsForMember(String memberId) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }
}
