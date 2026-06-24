import 'geo_point.dart';

class Address {
  const Address({
    required this.label,
    required this.formattedAddress,
    required this.geoPoint,
  });

  /// Short display name, e.g. "Home" or "Northwind HQ".
  final String label;
  final String formattedAddress;
  final GeoPoint geoPoint;
}
