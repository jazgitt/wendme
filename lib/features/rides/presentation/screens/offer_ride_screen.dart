import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/services/google_maps_service.dart';
import '../../domain/entities/address.dart';
import '../../domain/entities/geo_point.dart';
import '../../domain/entities/vehicle.dart';
import '../providers/rides_providers.dart';
import '../widgets/vehicle_form_dialog.dart';

/// Driver flow — offer a ride (docs/specs.md §4 steps 1-5). Layout/copy
/// follows docs/prototype/wendme-prototype.html's `data-id="offer"` section:
/// map preview, From/To fields, Departure + Seats row, a "via <route> ·
/// <km> · <eta>" route card, and a "Publish ride" CTA.
class OfferRideScreen extends ConsumerStatefulWidget {
  const OfferRideScreen({super.key});

  @override
  ConsumerState<OfferRideScreen> createState() => _OfferRideScreenState();
}

class _OfferRideScreenState extends ConsumerState<OfferRideScreen> {
  final _mapsService = GoogleMapsService();

  final _fromController = TextEditingController();
  final _toController = TextEditingController();

  Address? _origin;
  Address? _destination;

  List<PlaceSuggestion> _fromSuggestions = [];
  List<PlaceSuggestion> _toSuggestions = [];
  Timer? _debounce;

  DateTime _departureTime = _nextReasonableSlot();
  int _seatsTotal = 3;

  RouteResult? _route;
  bool _loadingRoute = false;
  String? _routeError;

  bool _publishing = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _fromController.dispose();
    _toController.dispose();
    super.dispose();
  }

  static DateTime _nextReasonableSlot() {
    final now = DateTime.now();
    return now.add(const Duration(minutes: 15));
  }

  void _onFromChanged(String value) {
    _debouncedAutocomplete(value, (results) {
      setState(() => _fromSuggestions = results);
    });
  }

  void _onToChanged(String value) {
    _debouncedAutocomplete(value, (results) {
      setState(() => _toSuggestions = results);
    });
  }

  void _debouncedAutocomplete(
    String input,
    void Function(List<PlaceSuggestion>) onResult,
  ) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final results = await _mapsService.autocomplete(input);
      if (mounted) onResult(results);
    });
  }

  Future<void> _selectSuggestion(
    _ActiveField field,
    PlaceSuggestion suggestion,
  ) async {
    final details = await _mapsService.placeDetails(suggestion.placeId);
    final address = Address(
      label: suggestion.description.split(',').first,
      formattedAddress: details.formattedAddress,
      geoPoint: details.geoPoint,
    );
    setState(() {
      if (field == _ActiveField.from) {
        _origin = address;
        _fromController.text = details.formattedAddress;
        _fromSuggestions = [];
      } else {
        _destination = address;
        _toController.text = details.formattedAddress;
        _toSuggestions = [];
      }
    });
    await _maybeComputeRoute();
  }

  Future<void> _maybeComputeRoute() async {
    final origin = _origin;
    final destination = _destination;
    if (origin == null || destination == null) return;

    setState(() {
      _loadingRoute = true;
      _routeError = null;
    });
    try {
      final route = await _mapsService.getRoute(
        origin: origin.geoPoint,
        destination: destination.geoPoint,
      );
      if (!mounted) return;
      setState(() => _route = route);
    } catch (e) {
      if (!mounted) return;
      setState(() => _routeError = 'Could not compute route: $e');
    } finally {
      if (mounted) setState(() => _loadingRoute = false);
    }
  }

  Future<void> _pickDepartureTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _departureTime,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_departureTime),
    );
    if (time == null) return;
    setState(() {
      _departureTime = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _publish() async {
    final session = ref.read(sessionProvider).value;
    final origin = _origin;
    final destination = _destination;
    if (session == null || origin == null || destination == null) return;

    final vehiclesAsync = ref.read(memberVehiclesProvider(session.id));
    final existingVehicles = vehiclesAsync.value ?? const <Vehicle>[];
    var vehicle = existingVehicles.isEmpty ? null : existingVehicles.first;

    if (vehicle == null) {
      vehicle = await _ensureVehicle(session.id);
      if (vehicle == null) return; // user cancelled the vehicle form
    }

    setState(() => _publishing = true);
    try {
      final ride = await ref.read(rideRepositoryProvider).publishRide(
            driverId: session.id,
            organizationId: session.organizationId,
            vehicle: vehicle,
            origin: origin,
            destination: destination,
            departureTime: _departureTime,
            seatsTotal: _seatsTotal,
          );
      if (!mounted) return;
      context.go(AppRoutes.liveRide.replaceFirst(':rideId', ride.id));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not publish ride: $e')),
      );
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  /// Shows [VehicleFormFields] and saves it, returning the new [Vehicle], or
  /// `null` if the driver dismissed the sheet — see docs/specs.md §4 (a
  /// vehicle is required before a driver can publish a ride).
  Future<Vehicle?> _ensureVehicle(String memberId) async {
    final fields = await showVehicleFormSheet(context);
    if (fields == null) return null;
    return ref.read(memberVehiclesProvider(memberId).notifier).addVehicle(
          ownerId: memberId,
          make: fields.make,
          model: fields.model,
          color: fields.color,
          plateNumber: fields.plateNumber,
        );
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider).value;
    if (session != null) {
      // Touch the vehicles provider so the list is ready by the time
      // _publish() runs (avoids an extra loading flash on first tap).
      ref.watch(memberVehiclesProvider(session.id));
    }

    final canPublish =
        _origin != null && _destination != null && _route != null && !_publishing;

    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(22),
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => context.pop(),
                  icon: const Icon(Icons.arrow_back, color: AppColors.ink),
                ),
                const SizedBox(width: 4),
                Text('Offer a ride', style: AppTextStyles.h2),
              ],
            ),
            const SizedBox(height: 18),
            _RoutePreviewMap(route: _route),
            const SizedBox(height: 18),
            _AddressField(
              label: 'From',
              controller: _fromController,
              onChanged: _onFromChanged,
              suggestions: _fromSuggestions,
              onSelect: (s) => _selectSuggestion(_ActiveField.from, s),
            ),
            const SizedBox(height: 14),
            _AddressField(
              label: 'To',
              controller: _toController,
              onChanged: _onToChanged,
              suggestions: _toSuggestions,
              onSelect: (s) => _selectSuggestion(_ActiveField.to, s),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _DepartureField(
                    departureTime: _departureTime,
                    onTap: _pickDepartureTime,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SeatsStepper(
                    seats: _seatsTotal,
                    onChanged: (v) => setState(() => _seatsTotal = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (_loadingRoute)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_routeError != null)
              Text(_routeError!, style: AppTextStyles.muted.copyWith(color: Colors.red))
            else if (_route != null)
              _RouteSummaryCard(route: _route!),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: canPublish ? _publish : null,
                child: _publishing
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Publish ride'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _ActiveField { from, to }

class _RoutePreviewMap extends StatelessWidget {
  const _RoutePreviewMap({required this.route});

  final RouteResult? route;

  @override
  Widget build(BuildContext context) {
    final route = this.route;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.md),
      child: SizedBox(
        height: 188,
        child: route == null
            ? Container(
                color: AppColors.line,
                alignment: Alignment.center,
                child: Text(
                  'Enter From and To to preview the route',
                  style: AppTextStyles.tiny,
                  textAlign: TextAlign.center,
                ),
              )
            : GoogleMap(
                initialCameraPosition: CameraPosition(
                  target: LatLng(
                    route.polyline.first.latitude,
                    route.polyline.first.longitude,
                  ),
                  zoom: 12,
                ),
                onMapCreated: (controller) {
                  final bounds = _boundsFor(route.polyline);
                  controller.animateCamera(
                    CameraUpdate.newLatLngBounds(bounds, 36),
                  );
                },
                polylines: {
                  Polyline(
                    polylineId: const PolylineId('preview'),
                    color: AppColors.signal,
                    width: 5,
                    points: route.polyline
                        .map((p) => LatLng(p.latitude, p.longitude))
                        .toList(),
                  ),
                },
                markers: {
                  Marker(
                    markerId: const MarkerId('origin'),
                    position: LatLng(
                      route.polyline.first.latitude,
                      route.polyline.first.longitude,
                    ),
                  ),
                  Marker(
                    markerId: const MarkerId('destination'),
                    position: LatLng(
                      route.polyline.last.latitude,
                      route.polyline.last.longitude,
                    ),
                  ),
                },
                zoomControlsEnabled: false,
                myLocationButtonEnabled: false,
              ),
      ),
    );
  }

  LatLngBounds _boundsFor(List<GeoPoint> points) {
    var minLat = points.first.latitude;
    var maxLat = points.first.latitude;
    var minLng = points.first.longitude;
    var maxLng = points.first.longitude;
    for (final p in points) {
      minLat = p.latitude < minLat ? p.latitude : minLat;
      maxLat = p.latitude > maxLat ? p.latitude : maxLat;
      minLng = p.longitude < minLng ? p.longitude : minLng;
      maxLng = p.longitude > maxLng ? p.longitude : maxLng;
    }
    return LatLngBounds(
      southwest: LatLng(minLat, minLng),
      northeast: LatLng(maxLat, maxLng),
    );
  }
}

class _AddressField extends StatelessWidget {
  const _AddressField({
    required this.label,
    required this.controller,
    required this.onChanged,
    required this.suggestions,
    required this.onSelect,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final List<PlaceSuggestion> suggestions;
  final ValueChanged<PlaceSuggestion> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.tiny),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          onChanged: onChanged,
          decoration: InputDecoration(
            hintText: label == 'From' ? 'Pickup address' : 'Destination address',
            prefixIcon: const Icon(Icons.location_on_outlined),
          ),
        ),
        if (suggestions.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(AppRadii.sm),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              children: suggestions
                  .map(
                    (s) => ListTile(
                      dense: true,
                      title: Text(s.description, style: AppTextStyles.body),
                      onTap: () => onSelect(s),
                    ),
                  )
                  .toList(),
            ),
          ),
      ],
    );
  }
}

class _DepartureField extends StatelessWidget {
  const _DepartureField({required this.departureTime, required this.onTap});

  final DateTime departureTime;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hour = TimeOfDay.fromDateTime(departureTime).format(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Departure', style: AppTextStyles.tiny),
        const SizedBox(height: 6),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(AppRadii.sm),
              border: Border.all(color: AppColors.line, width: 1.5),
            ),
            child: Text(hour, style: AppTextStyles.data),
          ),
        ),
      ],
    );
  }
}

class _SeatsStepper extends StatelessWidget {
  const _SeatsStepper({required this.seats, required this.onChanged});

  final int seats;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Seats open', style: AppTextStyles.tiny),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            border: Border.all(color: AppColors.line, width: 1.5),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                onPressed: seats > 1 ? () => onChanged(seats - 1) : null,
                icon: const Icon(Icons.remove),
              ),
              Text('$seats', style: AppTextStyles.data),
              IconButton(
                onPressed: seats < 6 ? () => onChanged(seats + 1) : null,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RouteSummaryCard extends StatelessWidget {
  const _RouteSummaryCard({required this.route});

  final RouteResult route;

  @override
  Widget build(BuildContext context) {
    final km = (route.distanceMeters / 1000).toStringAsFixed(1);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Route', style: AppTextStyles.h3.copyWith(fontSize: 14)),
              const SizedBox(height: 2),
              Text('via ${route.summary} · $km km', style: AppTextStyles.tiny),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.signalTint,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${route.durationMinutes} min',
              style: AppTextStyles.tiny.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.signalDeep,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
