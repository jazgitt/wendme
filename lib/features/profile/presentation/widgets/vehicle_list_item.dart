import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../data/profile_vehicle.dart';

/// Read-only row for one saved vehicle on Profile.
class VehicleListItem extends StatelessWidget {
  const VehicleListItem({required this.vehicle, super.key});

  final ProfileVehicle vehicle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      child: Row(
        children: [
          const Icon(Icons.directions_car_filled, color: AppColors.slate2, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${vehicle.color} ${vehicle.make} ${vehicle.model}',
                  style: AppTextStyles.body.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                Text(vehicle.plateNumber, style: AppTextStyles.tiny),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
