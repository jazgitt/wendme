/// Minimal, Profile-scoped read model for the `vehicles` table
/// (supabase/migrations/0001_init_schema.sql: id, owner_id, make, model,
/// color, plate_number).
///
/// `rides` owns the real `Vehicle` domain entity per CLAUDE.md, but no
/// `VehicleRepository` exists yet for it. This is intentionally a small,
/// local stand-in so Profile can show/add saved vehicles now; expect Phase 1
/// (driver flow) to introduce the real `VehicleRepository` and reconcile any
/// overlap with this Profile-only vehicle list/add UI.
class ProfileVehicle {
  const ProfileVehicle({
    required this.id,
    required this.ownerId,
    required this.make,
    required this.model,
    required this.color,
    required this.plateNumber,
  });

  final String id;
  final String ownerId;
  final String make;
  final String model;
  final String color;
  final String plateNumber;

  factory ProfileVehicle.fromRow(Map<String, dynamic> row) {
    return ProfileVehicle(
      id: row['id'] as String,
      ownerId: row['owner_id'] as String,
      make: row['make'] as String,
      model: row['model'] as String,
      color: row['color'] as String,
      plateNumber: row['plate_number'] as String,
    );
  }
}
