import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/services/google_maps_service.dart';
import '../../domain/entities/address.dart';
import '../../domain/entities/passenger_search.dart';
import '../../domain/entities/time_mode.dart';
import '../providers/rides_providers.dart';

/// Passenger flow — find a ride (docs/specs.md §5 steps 1-5). Layout/copy
/// follows docs/prototype/wendme-prototype.html's `data-id="find"` section:
/// origin/destination fields, a "When" row (Now/specific time/Later),
/// reassurance copy, and a "Search trusted drivers" CTA.
class FindRideScreen extends ConsumerStatefulWidget {
  const FindRideScreen({super.key});

  @override
  ConsumerState<FindRideScreen> createState() => _FindRideScreenState();
}

class _FindRideScreenState extends ConsumerState<FindRideScreen> {
  final _mapsService = GoogleMapsService();

  final _fromController = TextEditingController();
  final _toController = TextEditingController();

  Address? _origin;
  Address? _destination;

  List<PlaceSuggestion> _fromSuggestions = [];
  List<PlaceSuggestion> _toSuggestions = [];
  Timer? _debounce;

  TimeMode _timeMode = TimeMode.now;
  DateTime? _scheduledTime;

  @override
  void dispose() {
    _debounce?.cancel();
    _fromController.dispose();
    _toController.dispose();
    super.dispose();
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
  }

  Future<void> _pickScheduledTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledTime ?? DateTime.now()),
    );
    if (time == null) return;
    final now = DateTime.now();
    setState(() {
      _timeMode = TimeMode.scheduled;
      _scheduledTime = DateTime(now.year, now.month, now.day, time.hour, time.minute);
    });
  }

  void _search() {
    final session = ref.read(sessionProvider).value;
    final origin = _origin;
    final destination = _destination;
    if (session == null || origin == null || destination == null) return;

    final search = PassengerSearch(
      id: 'search-${DateTime.now().microsecondsSinceEpoch}',
      passengerId: session.id,
      organizationId: session.organizationId,
      origin: origin,
      destination: destination,
      timeMode: _timeMode,
      createdAt: DateTime.now(),
      requestedTime: _timeMode == TimeMode.scheduled ? _scheduledTime : null,
    );
    ref.read(passengerSearchProvider.notifier).state = search;
    context.push(AppRoutes.searching);
  }

  @override
  Widget build(BuildContext context) {
    final canSearch = _origin != null &&
        _destination != null &&
        (_timeMode != TimeMode.scheduled || _scheduledTime != null);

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
                Text('Find a ride', style: AppTextStyles.h2),
              ],
            ),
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
            const SizedBox(height: 18),
            Text('When', style: AppTextStyles.tiny),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _WhenButton(
                    label: 'Now',
                    selected: _timeMode == TimeMode.now,
                    onTap: () => setState(() => _timeMode = TimeMode.now),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _WhenButton(
                    label: _scheduledTime != null
                        ? TimeOfDay.fromDateTime(_scheduledTime!).format(context)
                        : 'Schedule',
                    selected: _timeMode == TimeMode.scheduled,
                    onTap: _pickScheduledTime,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _WhenButton(
                    label: 'Later',
                    selected: _timeMode == TimeMode.later,
                    onTap: () => setState(() => _timeMode = TimeMode.later),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.signalTint,
                borderRadius: BorderRadius.circular(AppRadii.sm),
                border: Border.all(color: AppColors.successBorder),
              ),
              child: Row(
                children: [
                  const Icon(Icons.verified_user, color: AppColors.signalDeep, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Only colleagues from your organisation will see your request.',
                      style: AppTextStyles.tiny.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: canSearch ? _search : null,
                child: const Text('Search trusted drivers'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _ActiveField { from, to }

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
            hintText: label == 'From' ? 'Origin address' : 'Destination address',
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

class _WhenButton extends StatelessWidget {
  const _WhenButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.ink : AppColors.white,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          border: Border.all(color: selected ? AppColors.ink : AppColors.line),
        ),
        child: Text(
          label,
          style: AppTextStyles.body.copyWith(
            fontWeight: FontWeight.w700,
            fontSize: 13.5,
            color: selected ? AppColors.white : AppColors.ink,
          ),
        ),
      ),
    );
  }
}
