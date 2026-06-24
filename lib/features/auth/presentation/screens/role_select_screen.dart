import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../providers/auth_providers.dart';

class RoleSelectScreen extends ConsumerWidget {
  const RoleSelectScreen({super.key});

  Future<void> _selectDriving(WidgetRef ref, bool isDriving) async {
    await ref.read(sessionProvider.notifier).setDrivingModeEnabled(isDriving);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 24),
              Text('How are you\ncommuting today?', style: AppTextStyles.h1),
              const SizedBox(height: 8),
              Text(
                'Switch any time — most members do both.',
                style: AppTextStyles.muted,
              ),
              const SizedBox(height: 24),
              _RoleCard(
                icon: Icons.directions_car,
                title: "I'm driving",
                chipLabel: 'Offer seats',
                description:
                    'Publish your route and pick up colleagues heading the '
                    'same way.',
                onTap: () async {
                  await _selectDriving(ref, true);
                  if (context.mounted) context.go(AppRoutes.home);
                },
              ),
              const SizedBox(height: 16),
              _RoleCard(
                icon: Icons.person_search,
                title: 'I need a ride',
                chipLabel: 'Find a driver',
                description:
                    "Tell us where you're going and match with a trusted "
                    'driver nearby.',
                onTap: () async {
                  await _selectDriving(ref, false);
                  if (context.mounted) context.go(AppRoutes.home);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.icon,
    required this.title,
    required this.chipLabel,
    required this.description,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String chipLabel;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.lg),
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: Border.all(color: AppColors.line, width: 1.6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: AppColors.signalTint,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: AppColors.signalDeep),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(title, style: AppTextStyles.h2),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.signalTint,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    chipLabel,
                    style: AppTextStyles.tiny.copyWith(
                      color: AppColors.signalDeep,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(description, style: AppTextStyles.muted),
          ],
        ),
      ),
    );
  }
}
