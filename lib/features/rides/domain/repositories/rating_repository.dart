import '../entities/rating.dart';

/// See docs/specs.md §7.1 — no-shows are handled via ratings only in v1.
abstract class RatingRepository {
  Future<void> submitRating(Rating rating);

  Future<List<Rating>> getRatingsForMember(String memberId);
}
