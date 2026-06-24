import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../auth/presentation/providers/auth_providers.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);

    return Scaffold(
      body: session.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Error: $error')),
        data: (member) {
          if (member == null) {
            // Session was cleared (e.g. signed out) — bounce back to sign-in.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              context.go(AppRoutes.signIn);
            });
            return const SizedBox.shrink();
          }
          return SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(22),
              children: [
                _Header(
                  name: member.fullName,
                  onSignOut: () => _confirmSignOut(context, ref),
                ),
                const SizedBox(height: 18),
                const _UsualRideCard(),
                const SizedBox(height: 22),
                Text('What do you want to do?', style: AppTextStyles.h3),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _QuickAction(
                        icon: Icons.directions_car,
                        label: 'Offer a ride',
                        onTap: () => context.push(
                          '${AppRoutes.comingSoon}?title=Offer a ride',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _QuickAction(
                        icon: Icons.search,
                        label: 'Find a ride',
                        onTap: () => context.push(
                          '${AppRoutes.comingSoon}?title=Find a ride',
                        ),
                      ),
                    ),
                  ],
                ),
                if (member.isOrgAdmin) ...[
                  const SizedBox(height: 22),
                  Text('Organisation', style: AppTextStyles.h3),
                  const SizedBox(height: 12),
                  _MenuRow(
                    label: 'Admin console',
                    onTap: () => context.push(AppRoutes.admin),
                  ),
                ],
                const SizedBox(height: 22),
                Text('Help & trust', style: AppTextStyles.h3),
                const SizedBox(height: 12),
                _MenuRow(
                  label: 'Alerts',
                  onTap: () => context.push(AppRoutes.notifications),
                ),
                const SizedBox(height: 10),
                _MenuRow(
                  label: 'Help & FAQ',
                  onTap: () => context.push(AppRoutes.helpFaq),
                ),
                const SizedBox(height: 10),
                _MenuRow(
                  label: 'Privacy & security',
                  onTap: () => context.push(AppRoutes.privacySecurity),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text("You'll need to verify your work email again to sign back in."),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(sessionProvider.notifier).signOut();
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.name, required this.onSignOut});

  final String name;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Good morning', style: AppTextStyles.tiny),
            Text(name, style: AppTextStyles.h2),
          ],
        ),
        Row(
          children: [
            IconButton(
              onPressed: onSignOut,
              tooltip: 'Sign out',
              icon: const Icon(Icons.logout, color: AppColors.slate),
            ),
            CircleAvatar(
              backgroundColor: AppColors.inkSoft,
              child: Text(
                name.isNotEmpty ? name[0] : '?',
                style: AppTextStyles.body.copyWith(color: AppColors.white),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _UsualRideCard extends StatelessWidget {
  const _UsualRideCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'No usual route saved yet',
            style: AppTextStyles.h3.copyWith(color: AppColors.white),
          ),
          const SizedBox(height: 6),
          Text(
            'Offer or find a ride to start building your commute history.',
            style: AppTextStyles.tiny.copyWith(color: AppColors.slate2),
          ),
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600, fontSize: 14),
            ),
            const Icon(Icons.chevron_right, color: AppColors.slate2, size: 18),
          ],
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.md),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          children: [
            Icon(icon, color: AppColors.signalDeep),
            const SizedBox(height: 8),
            Text(
              label,
              style: AppTextStyles.h3,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
