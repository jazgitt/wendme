import '../entities/passenger_search.dart';
import '../entities/ride_match.dart';

/// See docs/specs.md §6 (candidate eligibility & ranking) and §7 (explicit
/// two-sided confirmation, no auto-confirm).
abstract class MatchingRepository {
  /// Ranked candidate drivers for [search], best match first, per the
  /// scoring formula in docs/specs.md §6.3.
  Future<List<RideMatch>> findCandidates(PassengerSearch search);

  /// Passenger requests to join [rideId] at the proposed pickup point/time.
  /// Status starts at [MatchStatus.requested].
  Future<RideMatch> requestMatch({
    required String rideId,
    required String passengerId,
    required RideMatch candidate,
  });

  /// Driver responds to a pending request. Accepting moves the match to
  /// [MatchStatus.confirmed]; declining returns the passenger to candidates.
  Future<RideMatch> respondToMatch({
    required String matchId,
    required bool accept,
  });

  Future<void> cancelMatch({
    required String matchId,
    required String cancelledBy,
  });

  Stream<RideMatch> watchMatch(String matchId);
}
