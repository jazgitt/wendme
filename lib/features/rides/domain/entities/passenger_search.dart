import 'address.dart';
import 'time_mode.dart';

class PassengerSearch {
  const PassengerSearch({
    required this.id,
    required this.passengerId,
    required this.organizationId,
    required this.origin,
    required this.destination,
    required this.timeMode,
    required this.createdAt,
    this.requestedTime,
  });

  final String id;
  final String passengerId;
  final String organizationId;
  final Address origin;
  final Address destination;
  final TimeMode timeMode;
  final DateTime createdAt;

  /// Required when [timeMode] is [TimeMode.scheduled]; null for "Now"/"Later".
  final DateTime? requestedTime;
}
