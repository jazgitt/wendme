import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/services/api_client.dart';
import '../../domain/entities/rating.dart';
import '../../domain/repositories/rating_repository.dart';

/// See supabase/migrations/0001_init_schema.sql for the `ratings` schema and
/// RLS ("select/create own ratings"), and docs/specs.md §7.1 — no-shows are
/// handled via ratings only in v1.
class RatingRepositoryImpl implements RatingRepository {
  RatingRepositoryImpl(this._apiClient);

  final ApiClient _apiClient;
  SupabaseClient get _db => _apiClient.supabase;

  @override
  Future<void> submitRating(Rating rating) async {
    await _db.from('ratings').insert({
      'match_id': rating.matchId,
      'rater_id': rating.raterId,
      'ratee_id': rating.rateeId,
      'stars': rating.stars,
      'note': rating.note,
    });
  }

  @override
  Future<List<Rating>> getRatingsForMember(String memberId) async {
    final rows = await _db.from('ratings').select().eq('ratee_id', memberId);
    return (rows as List)
        .map((row) => _ratingFromRow(row as Map<String, dynamic>))
        .toList();
  }

  static Rating _ratingFromRow(Map<String, dynamic> row) {
    return Rating(
      id: row['id'] as String,
      matchId: row['match_id'] as String,
      raterId: row['rater_id'] as String,
      rateeId: row['ratee_id'] as String,
      stars: row['stars'] as int,
      note: row['note'] as String?,
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }
}
