import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../../core/config/env.dart';
import '../../domain/entities/geo_point.dart';

/// A single Places Autocomplete suggestion.
class PlaceSuggestion {
  const PlaceSuggestion({required this.placeId, required this.description});

  final String placeId;
  final String description;
}

/// A computed driving route between two points, per docs/specs.md §4 step 4.
class RouteResult {
  const RouteResult({
    required this.polyline,
    required this.distanceMeters,
    required this.durationMinutes,
    required this.summary,
  });

  final List<GeoPoint> polyline;
  final double distanceMeters;
  final int durationMinutes;

  /// e.g. "ORR" — the route's short summary, used in "via ORR · 18.2 km".
  final String summary;
}

/// Thin wrapper around the Google Maps Places/Geocoding/Directions REST
/// APIs. Kept as plain `http` calls per the build-plan rather than pulling in
/// heavier Flutter packages — see docs/build-plan.md Phase 1.
class GoogleMapsService {
  GoogleMapsService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _autocompleteUrl =
      'https://maps.googleapis.com/maps/api/place/autocomplete/json';
  static const _placeDetailsUrl =
      'https://maps.googleapis.com/maps/api/place/details/json';
  static const _directionsUrl =
      'https://maps.googleapis.com/maps/api/directions/json';

  Future<List<PlaceSuggestion>> autocomplete(String input) async {
    if (input.trim().isEmpty) return [];
    final uri = Uri.parse(_autocompleteUrl).replace(queryParameters: {
      'input': input,
      'key': Env.googleMapsApiKey,
    });
    final response = await _client.get(uri);
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final predictions = body['predictions'] as List<dynamic>? ?? [];
    return predictions
        .map((p) => p as Map<String, dynamic>)
        .map(
          (p) => PlaceSuggestion(
            placeId: p['place_id'] as String,
            description: p['description'] as String,
          ),
        )
        .toList();
  }

  /// Resolves a place id (from [autocomplete]) to its formatted address and
  /// lat/lng via the Place Details API.
  Future<({String formattedAddress, GeoPoint geoPoint})> placeDetails(
    String placeId,
  ) async {
    final uri = Uri.parse(_placeDetailsUrl).replace(queryParameters: {
      'place_id': placeId,
      'fields': 'formatted_address,geometry',
      'key': Env.googleMapsApiKey,
    });
    final response = await _client.get(uri);
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final result = body['result'] as Map<String, dynamic>;
    final location = result['geometry']['location'] as Map<String, dynamic>;
    return (
      formattedAddress: result['formatted_address'] as String,
      geoPoint: GeoPoint(
        latitude: (location['lat'] as num).toDouble(),
        longitude: (location['lng'] as num).toDouble(),
      ),
    );
  }

  /// Computes the driving route from [origin] to [destination] per
  /// docs/specs.md §4 step 4. [waypoints], if provided, are routed through
  /// in order (e.g. a passenger pickup point) before [destination] — added
  /// additively for the driver-detour calculation in docs/specs.md §6.2
  /// (Phase 2); existing call sites that omit it are unaffected since the
  /// resulting `waypoints` query param is simply omitted when empty.
  ///
  /// Note: when [waypoints] is non-empty, the returned [RouteResult]'s
  /// `distanceMeters`/`durationMinutes` sum across *all* legs (origin ->
  /// waypoint(s) -> destination), not just the first leg, so the result
  /// reflects the full via-waypoint trip.
  Future<RouteResult> getRoute({
    required GeoPoint origin,
    required GeoPoint destination,
    List<GeoPoint> waypoints = const [],
  }) async {
    final queryParameters = {
      'origin': '${origin.latitude},${origin.longitude}',
      'destination': '${destination.latitude},${destination.longitude}',
      'key': Env.googleMapsApiKey,
    };
    if (waypoints.isNotEmpty) {
      queryParameters['waypoints'] = waypoints
          .map((p) => '${p.latitude},${p.longitude}')
          .join('|');
    }
    final uri = Uri.parse(_directionsUrl).replace(queryParameters: queryParameters);
    final response = await _client.get(uri);
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final routes = body['routes'] as List<dynamic>?;
    if (routes == null || routes.isEmpty) {
      throw StateError('No route found between the given points.');
    }
    final route = routes.first as Map<String, dynamic>;
    final legs = route['legs'] as List<dynamic>;
    var totalDistanceMeters = 0.0;
    var totalDurationSeconds = 0.0;
    for (final legDynamic in legs) {
      final leg = legDynamic as Map<String, dynamic>;
      totalDistanceMeters +=
          ((leg['distance'] as Map<String, dynamic>)['value'] as num).toDouble();
      totalDurationSeconds +=
          ((leg['duration'] as Map<String, dynamic>)['value'] as num).toDouble();
    }
    final polylinePoints = decodePolyline(
      (route['overview_polyline'] as Map<String, dynamic>)['points'] as String,
    );
    final summary = (route['summary'] as String?)?.trim();
    return RouteResult(
      polyline: polylinePoints,
      distanceMeters: totalDistanceMeters,
      durationMinutes: (totalDurationSeconds / 60).round(),
      summary: (summary == null || summary.isEmpty) ? 'fastest route' : summary,
    );
  }

  /// Decodes a Google encoded polyline string into a list of [GeoPoint]s.
  /// Standard algorithm — see
  /// https://developers.google.com/maps/documentation/utilities/polylinealgorithm
  static List<GeoPoint> decodePolyline(String encoded) {
    final points = <GeoPoint>[];
    var index = 0;
    var lat = 0;
    var lng = 0;

    while (index < encoded.length) {
      var shift = 0;
      var result = 0;
      int b;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      final deltaLat = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      lat += deltaLat;

      shift = 0;
      result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      final deltaLng = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      lng += deltaLng;

      points.add(GeoPoint(latitude: lat / 1e5, longitude: lng / 1e5));
    }
    return points;
  }
}
