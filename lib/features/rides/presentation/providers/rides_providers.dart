import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/api_client_provider.dart';
import '../../data/repositories/chat_repository_impl.dart';
import '../../data/repositories/matching_repository_impl.dart';
import '../../data/repositories/rating_repository_impl.dart';
import '../../data/repositories/ride_repository_impl.dart';
import '../../domain/entities/chat_message.dart';
import '../../domain/entities/passenger_search.dart';
import '../../domain/entities/ride.dart';
import '../../domain/entities/ride_match.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/repositories/chat_repository.dart';
import '../../domain/repositories/matching_repository.dart';
import '../../domain/repositories/rating_repository.dart';
import '../../domain/repositories/ride_repository.dart';

final rideRepositoryProvider = Provider<RideRepository>((ref) {
  return RideRepositoryImpl(ref.read(apiClientProvider));
});

/// See docs/specs.md §6-§7 (matching/coordination) — Phase 2.
final matchingRepositoryProvider = Provider<MatchingRepository>((ref) {
  return MatchingRepositoryImpl(
    ref.read(apiClientProvider),
    rideRepository: ref.read(rideRepositoryProvider),
  );
});

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepositoryImpl(ref.read(apiClientProvider));
});

final ratingRepositoryProvider = Provider<RatingRepository>((ref) {
  return RatingRepositoryImpl(ref.read(apiClientProvider));
});

/// Vehicles owned by [memberId] — see supabase/migrations/0001_init_schema.sql
/// `vehicles` table. There's no dedicated VehicleRepository per
/// docs/specs.md's repository ownership (vehicles are a small supporting
/// concept for the driver flow, not an independent concern like
/// publish/match/chat/rate), so this queries Supabase directly via
/// [apiClientProvider] — same spirit as AdminRepositoryImpl's direct table
/// queries.
class MemberVehiclesNotifier
    extends AutoDisposeFamilyAsyncNotifier<List<Vehicle>, String> {
  @override
  Future<List<Vehicle>> build(String memberId) async {
    final db = ref.read(apiClientProvider).supabase;
    final rows = await db
        .from('vehicles')
        .select()
        .eq('owner_id', memberId)
        .order('id');
    return (rows as List)
        .map((row) => _vehicleFromRow(row as Map<String, dynamic>))
        .toList();
  }

  Future<Vehicle> addVehicle({
    required String ownerId,
    required String make,
    required String model,
    required String color,
    required String plateNumber,
  }) async {
    final db = ref.read(apiClientProvider).supabase;
    final row = await db
        .from('vehicles')
        .insert({
          'owner_id': ownerId,
          'make': make,
          'model': model,
          'color': color,
          'plate_number': plateNumber,
        })
        .select()
        .single();
    final vehicle = _vehicleFromRow(row);
    state = await AsyncValue.guard(() => build(arg));
    return vehicle;
  }

  static Vehicle _vehicleFromRow(Map<String, dynamic> row) {
    return Vehicle(
      id: row['id'] as String,
      ownerId: row['owner_id'] as String,
      make: row['make'] as String,
      model: row['model'] as String,
      color: row['color'] as String,
      plateNumber: row['plate_number'] as String,
    );
  }
}

final memberVehiclesProvider = AsyncNotifierProvider.autoDispose
    .family<MemberVehiclesNotifier, List<Vehicle>, String>(
  MemberVehiclesNotifier.new,
);

/// Live updates for a single ride — thin wrapper around
/// [RideRepository.watchRide] for [LiveRideScreen].
final watchRideProvider = StreamProvider.autoDispose.family<Ride, String>(
  (ref, rideId) => ref.read(rideRepositoryProvider).watchRide(rideId),
);

/// Live updates for a single match — thin wrapper around
/// [MatchingRepository.watchMatch] for [MatchFoundScreen]/[ConnectScreen].
final watchMatchProvider = StreamProvider.autoDispose.family<RideMatch, String>(
  (ref, matchId) => ref.read(matchingRepositoryProvider).watchMatch(matchId),
);

/// In-app chat messages for a confirmed match — thin wrapper around
/// [ChatRepository.watchMessages] for [ConnectScreen].
final chatMessagesProvider =
    StreamProvider.autoDispose.family<List<ChatMessage>, String>(
  (ref, matchId) => ref.read(chatRepositoryProvider).watchMessages(matchId),
);

/// Requested-but-not-yet-responded matches for a driver's live ride, used by
/// [PendingRequestsSheet]. Queried directly via [apiClientProvider] (same
/// spirit as Phase 1's direct vehicles-table queries above) rather than
/// through MatchingRepository, since this is a simple status-filtered list
/// read, not part of the matching algorithm itself.
final pendingRequestsProvider =
    StreamProvider.autoDispose.family<List<Map<String, dynamic>>, String>(
  (ref, rideId) {
    final db = ref.read(apiClientProvider).supabase;
    return db
        .from('ride_matches')
        .stream(primaryKey: ['id'])
        .eq('ride_id', rideId)
        .map(
          (rows) => rows
              .where((row) => row['status'] == 'requested')
              .toList(),
        );
  },
);

/// Holds the passenger's in-progress search (built on FindRideScreen, read
/// by SearchingScreen/MatchFoundScreen) between screens — simple shared
/// state for a short-lived, single-flow value, same spirit as
/// [pendingSignInEmailProvider] in auth_providers.dart.
final passengerSearchProvider = StateProvider<PassengerSearch?>((ref) => null);

/// Ranked candidates for the current [passengerSearchProvider], plus which
/// one is currently being shown on MatchFoundScreen — holds the *ranked
/// list* in memory so "next candidate" (on decline) doesn't require
/// re-running findCandidates per docs/specs.md §7 step 4.
class CandidatesNotifier extends AutoDisposeNotifier<List<RideMatch>> {
  @override
  List<RideMatch> build() => const [];

  void setCandidates(List<RideMatch> candidates) => state = candidates;

  /// Removes the first (current top) candidate, e.g. after a decline, so
  /// the next-ranked one becomes index 0.
  void dropFirst() {
    if (state.isEmpty) return;
    state = state.sublist(1);
  }
}

final candidatesProvider =
    AutoDisposeNotifierProvider<CandidatesNotifier, List<RideMatch>>(
  CandidatesNotifier.new,
);

/// A match's other-party display name — no MemberRepository exists (per
/// CLAUDE.md), so this queries `members` directly via [apiClientProvider],
/// same spirit as [pendingRequestsProvider]/[memberVehiclesProvider] above.
/// Centralizing this here (rather than a raw `FutureBuilder` inside a
/// screen's widget tree, as ConnectScreen/MatchFoundScreen used to do)
/// keeps data access in the providers layer and gives it Riverpod's
/// per-key caching instead of refetching on every rebuild.
final memberNameProvider =
    FutureProvider.autoDispose.family<String?, String>((ref, memberId) async {
  final db = ref.read(apiClientProvider).supabase;
  final row = await db
      .from('members')
      .select('full_name')
      .eq('id', memberId)
      .maybeSingle();
  return row?['full_name'] as String?;
});

/// A driver's display name and rating, for [MatchFoundScreen]'s driver card.
final memberSummaryProvider = FutureProvider.autoDispose
    .family<({String? name, double? rating}), String>((ref, memberId) async {
  final db = ref.read(apiClientProvider).supabase;
  final row = await db
      .from('members')
      .select('full_name, rating')
      .eq('id', memberId)
      .maybeSingle();
  return (
    name: row?['full_name'] as String?,
    rating: (row?['rating'] as num?)?.toDouble(),
  );
});

/// A ride's vehicle (make/model/color/plate), for [MatchFoundScreen]'s
/// driver card.
final rideVehicleProvider =
    FutureProvider.autoDispose.family<Map<String, dynamic>?, String>((ref, rideId) async {
  final db = ref.read(apiClientProvider).supabase;
  final row = await db
      .from('rides')
      .select('vehicles!inner(make, model, color, plate_number)')
      .eq('id', rideId)
      .maybeSingle();
  return row?['vehicles'] as Map<String, dynamic>?;
});
