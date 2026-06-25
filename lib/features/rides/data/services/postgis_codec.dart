import '../../domain/entities/geo_point.dart';

/// WKT/GeoJSON conversions shared by every repository that reads/writes the
/// PostGIS geography columns in supabase/migrations/0001_init_schema.sql —
/// previously duplicated verbatim across RideRepositoryImpl and
/// MatchingRepositoryImpl.
class PostGisCodec {
  PostGisCodec._();

  static String pointWkt(GeoPoint point) {
    return 'SRID=4326;POINT(${point.longitude} ${point.latitude})';
  }

  static String lineStringWkt(List<GeoPoint> points) {
    final coords = points.map((p) => '${p.longitude} ${p.latitude}').join(', ');
    return 'SRID=4326;LINESTRING($coords)';
  }

  /// Parses a PostgREST computed-column GeoJSON `Point` (see e.g.
  /// supabase/migrations/0003_ride_geojson_computed_columns.sql) into a
  /// [GeoPoint].
  static GeoPoint geoPointFromGeojson(Map<String, dynamic> geojson) {
    final coordinates = geojson['coordinates'] as List<dynamic>;
    return GeoPoint(
      latitude: (coordinates[1] as num).toDouble(),
      longitude: (coordinates[0] as num).toDouble(),
    );
  }

  /// Parses a PostgREST computed-column GeoJSON `LineString` into an
  /// ordered list of [GeoPoint]s.
  static List<GeoPoint> lineStringFromGeojson(Map<String, dynamic> geojson) {
    final coordinates = geojson['coordinates'] as List<dynamic>;
    return coordinates
        .map((c) => c as List<dynamic>)
        .map(
          (c) => GeoPoint(
            latitude: (c[1] as num).toDouble(),
            longitude: (c[0] as num).toDouble(),
          ),
        )
        .toList();
  }
}
