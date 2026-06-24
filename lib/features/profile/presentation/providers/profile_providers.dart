import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/api_client_provider.dart';
import '../../data/profile_vehicle.dart';

/// Profile-scoped vehicle list for the signed-in member (read + add only).
///
/// This queries the `vehicles` table directly via `ApiClient` rather than a
/// formal `VehicleRepository` — see `ProfileVehicle`'s doc comment for why.
class ProfileVehiclesNotifier
    extends AutoDisposeFamilyAsyncNotifier<List<ProfileVehicle>, String> {
  @override
  Future<List<ProfileVehicle>> build(String ownerId) async {
    final rows = await ref
        .read(apiClientProvider)
        .supabase
        .from('vehicles')
        .select()
        .eq('owner_id', ownerId)
        .order('id');
    return (rows as List<dynamic>)
        .map((row) => ProfileVehicle.fromRow(row as Map<String, dynamic>))
        .toList();
  }

  Future<void> addVehicle({
    required String make,
    required String model,
    required String color,
    required String plateNumber,
  }) async {
    await ref.read(apiClientProvider).supabase.from('vehicles').insert({
      'owner_id': arg,
      'make': make,
      'model': model,
      'color': color,
      'plate_number': plateNumber,
    });
    state = await AsyncValue.guard(() => build(arg));
  }
}

final profileVehiclesProvider = AsyncNotifierProvider.autoDispose
    .family<ProfileVehiclesNotifier, List<ProfileVehicle>, String>(
  ProfileVehiclesNotifier.new,
);
