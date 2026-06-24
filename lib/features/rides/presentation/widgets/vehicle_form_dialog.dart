import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../domain/entities/vehicle.dart';

/// Bottom sheet capturing make/model/color/plate number for a new
/// [Vehicle], shown by [OfferRideScreen] when the driver has none saved yet
/// — see docs/specs.md §4 (a driver needs a vehicle on record before
/// publishing a ride).
///
/// Returns the entered field values via [showVehicleFormSheet], or `null`
/// if the sheet was dismissed without submitting.
class VehicleFormFields {
  const VehicleFormFields({
    required this.make,
    required this.model,
    required this.color,
    required this.plateNumber,
  });

  final String make;
  final String model;
  final String color;
  final String plateNumber;
}

Future<VehicleFormFields?> showVehicleFormSheet(BuildContext context) {
  return showModalBottomSheet<VehicleFormFields>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.lg)),
    ),
    builder: (context) => const _VehicleFormSheet(),
  );
}

class _VehicleFormSheet extends StatefulWidget {
  const _VehicleFormSheet();

  @override
  State<_VehicleFormSheet> createState() => _VehicleFormSheetState();
}

class _VehicleFormSheetState extends State<_VehicleFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _makeController = TextEditingController();
  final _modelController = TextEditingController();
  final _colorController = TextEditingController();
  final _plateController = TextEditingController();

  @override
  void dispose() {
    _makeController.dispose();
    _modelController.dispose();
    _colorController.dispose();
    _plateController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(
      VehicleFormFields(
        make: _makeController.text.trim(),
        model: _modelController.text.trim(),
        color: _colorController.text.trim(),
        plateNumber: _plateController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 22,
        right: 22,
        top: 18,
        bottom: 18 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Add your vehicle', style: AppTextStyles.h2),
            const SizedBox(height: 4),
            Text(
              "You'll need a vehicle on file before you can offer a ride.",
              style: AppTextStyles.muted,
            ),
            const SizedBox(height: 18),
            _LabeledField(label: 'Make', controller: _makeController, hint: 'Toyota'),
            const SizedBox(height: 14),
            _LabeledField(label: 'Model', controller: _modelController, hint: 'Corolla'),
            const SizedBox(height: 14),
            _LabeledField(label: 'Colour', controller: _colorController, hint: 'White'),
            const SizedBox(height: 14),
            _LabeledField(
              label: 'Plate number',
              controller: _plateController,
              hint: 'KA-01-AB-1234',
              textCapitalization: TextCapitalization.characters,
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _submit,
                child: const Text('Save vehicle'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  const _LabeledField({
    required this.label,
    required this.controller,
    required this.hint,
    this.textCapitalization = TextCapitalization.words,
  });

  final String label;
  final TextEditingController controller;
  final String hint;
  final TextCapitalization textCapitalization;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.tiny),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          textCapitalization: textCapitalization,
          decoration: InputDecoration(hintText: hint),
          validator: (value) =>
              (value == null || value.trim().isEmpty) ? 'Required' : null,
        ),
      ],
    );
  }
}
