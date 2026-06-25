import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// One of the three lifetime-stat cards on Profile (docs/specs.md §8: rides
/// shared, CO2 saved, fuel saved) — matches the prototype's `.stat` markup
/// under `data-id="profile"`.
class ProfileStatCard extends StatelessWidget {
  const ProfileStatCard({required this.value, required this.label, super.key});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: AppTextStyles.data.copyWith(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          textAlign: TextAlign.center,
          style: AppTextStyles.tiny.copyWith(color: AppColors.mutedSlate),
        ),
      ],
    );
  }
}
