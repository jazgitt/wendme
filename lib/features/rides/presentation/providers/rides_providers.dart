import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/api_client_provider.dart';
import '../../data/repositories/ride_repository_impl.dart';
import '../../domain/entities/ride.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/repositories/ride_repository.dart';

final rideRepositoryProvider = Provider<RideRepository>((ref) {
  return RideRepositoryImpl(ref.read(apiClientProvider));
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
