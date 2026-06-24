import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../auth/domain/entities/member.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../providers/profile_providers.dart';
import '../widgets/profile_stat_card.dart';
import '../widgets/vehicle_list_item.dart';

/// Profile screen (docs/specs.md §8): identity, rating, lifetime stats,
/// driving-mode toggle, saved vehicles, phone number capture, links to
/// Admin console / Help & FAQ / Privacy & Security, and sign out. Layout
/// follows the prototype's `data-id="profile"` section.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);

    return Scaffold(
      backgroundColor: AppColors.paper,
      body: session.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Error: $error')),
        data: (member) {
          if (member == null) return const SizedBox.shrink();
          return _ProfileBody(member: member);
        },
      ),
    );
  }
}

class _ProfileBody extends ConsumerStatefulWidget {
  const _ProfileBody({required this.member});

  final Member member;

  @override
  ConsumerState<_ProfileBody> createState() => _ProfileBodyState();
}

class _ProfileBodyState extends ConsumerState<_ProfileBody> {
  late final TextEditingController _phoneController;
  bool _editingPhone = false;

  @override
  void initState() {
    super.initState();
    _phoneController = TextEditingController(text: widget.member.phoneNumber ?? '');
  }

  @override
  void didUpdateWidget(covariant _ProfileBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editingPhone && oldWidget.member.phoneNumber != widget.member.phoneNumber) {
      _phoneController.text = widget.member.phoneNumber ?? '';
    }
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _savePhoneNumber() async {
    final value = _phoneController.text.trim();
    setState(() => _editingPhone = false);
    await ref.read(sessionProvider.notifier).updatePhoneNumber(value);
  }

  Future<void> _confirmSignOut(BuildContext context) async {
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

  Future<void> _addVehicleDialog(BuildContext context) async {
    final makeController = TextEditingController();
    final modelController = TextEditingController();
    final colorController = TextEditingController();
    final plateController = TextEditingController();

    final added = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add vehicle'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: makeController,
              decoration: const InputDecoration(labelText: 'Make'),
            ),
            TextField(
              controller: modelController,
              decoration: const InputDecoration(labelText: 'Model'),
            ),
            TextField(
              controller: colorController,
              decoration: const InputDecoration(labelText: 'Color'),
            ),
            TextField(
              controller: plateController,
              decoration: const InputDecoration(labelText: 'Plate number'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (added == true &&
        makeController.text.trim().isNotEmpty &&
        modelController.text.trim().isNotEmpty) {
      await ref.read(profileVehiclesProvider(widget.member.id).notifier).addVehicle(
            make: makeController.text.trim(),
            model: modelController.text.trim(),
            color: colorController.text.trim(),
            plateNumber: plateController.text.trim(),
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final member = widget.member;
    final initials = member.fullName.isNotEmpty ? member.fullName[0].toUpperCase() : '?';
    final vehicles = ref.watch(profileVehiclesProvider(member.id));

    return SafeArea(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            width: double.infinity,
            color: AppColors.ink,
            padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 22),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: AppColors.inkSoft,
                  child: Text(
                    initials,
                    style: AppTextStyles.h1.copyWith(color: AppColors.white),
                  ),
                ),
                const SizedBox(height: 12),
                Text(member.fullName, style: AppTextStyles.h2.copyWith(color: AppColors.white)),
                const SizedBox(height: 4),
                Text(
                  '${member.workEmail} · ★ ${member.rating.toStringAsFixed(1)}',
                  style: AppTextStyles.tiny.copyWith(color: const Color(0xFF9FB1C6)),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: AppColors.ink,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: ProfileStatCard(
                          value: '${member.ridesSharedCount}',
                          label: 'Rides shared',
                        ),
                      ),
                      Expanded(
                        child: ProfileStatCard(
                          value: '${member.co2SavedKg.toStringAsFixed(0)}kg',
                          label: 'CO₂ saved',
                        ),
                      ),
                      Expanded(
                        child: ProfileStatCard(
                          value: member.fuelSavedAmount.toStringAsFixed(0),
                          label: 'Fuel saved',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    border: Border.all(color: AppColors.line),
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Driving mode', style: AppTextStyles.h3.copyWith(fontSize: 14)),
                          Text('Offer seats on your commute', style: AppTextStyles.tiny),
                        ],
                      ),
                      Switch(
                        value: member.isDrivingModeEnabled,
                        activeThumbColor: AppColors.signal,
                        onChanged: (value) => ref
                            .read(sessionProvider.notifier)
                            .setDrivingModeEnabled(value),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    border: Border.all(color: AppColors.line),
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Phone number', style: AppTextStyles.h3.copyWith(fontSize: 14)),
                          if (!_editingPhone)
                            TextButton(
                              onPressed: () => setState(() => _editingPhone = true),
                              child: const Text('Edit'),
                            ),
                        ],
                      ),
                      Text(
                        'Used only for in-app masked calling. Never shown to other members.',
                        style: AppTextStyles.tiny,
                      ),
                      const SizedBox(height: 8),
                      if (_editingPhone) ...[
                        TextField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(hintText: 'e.g. +91 98765 43210'),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _savePhoneNumber,
                            child: const Text('Save'),
                          ),
                        ),
                      ] else
                        Text(
                          member.phoneNumber?.isNotEmpty == true
                              ? member.phoneNumber!
                              : 'Not set',
                          style: AppTextStyles.body,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    border: Border.all(color: AppColors.line),
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                  ),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(15, 15, 15, 0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Vehicles', style: AppTextStyles.h3.copyWith(fontSize: 14)),
                            TextButton(
                              onPressed: () => _addVehicleDialog(context),
                              child: const Text('Add vehicle'),
                            ),
                          ],
                        ),
                      ),
                      vehicles.when(
                        loading: () => const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                        error: (error, _) => Padding(
                          padding: const EdgeInsets.all(15),
                          child: Text('Could not load vehicles: $error', style: AppTextStyles.muted),
                        ),
                        data: (vehicleList) {
                          if (vehicleList.isEmpty) {
                            return Padding(
                              padding: const EdgeInsets.all(15),
                              child: Text('No vehicles saved yet.', style: AppTextStyles.muted),
                            );
                          }
                          return Column(
                            children: [
                              for (var i = 0; i < vehicleList.length; i++) ...[
                                if (i > 0) const Divider(height: 1, color: AppColors.line),
                                VehicleListItem(vehicle: vehicleList[i]),
                              ],
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 4),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    border: Border.all(color: AppColors.line),
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                  ),
                  child: Column(
                    children: [
                      if (member.isOrgAdmin)
                        _ProfileMenuRow(
                          label: 'Admin console',
                          trailing: _OrgOwnerChip(),
                          onTap: () => context.push(AppRoutes.admin),
                        ),
                      if (member.isOrgAdmin) const Divider(height: 1, color: AppColors.line),
                      _ProfileMenuRow(
                        label: 'Help & FAQ',
                        onTap: () => context.push(AppRoutes.helpFaq),
                      ),
                      const Divider(height: 1, color: AppColors.line),
                      _ProfileMenuRow(
                        label: 'Privacy & security',
                        onTap: () => context.push(AppRoutes.privacySecurity),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                OutlinedButton(
                  onPressed: () => _confirmSignOut(context),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: const BorderSide(color: AppColors.line),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                    ),
                  ),
                  child: Text('Sign out', style: AppTextStyles.button.copyWith(color: AppColors.ink)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileMenuRow extends StatelessWidget {
  const _ProfileMenuRow({required this.label, required this.onTap, this.trailing});

  final String label;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600, fontSize: 14)),
            trailing ?? const Icon(Icons.chevron_right, color: AppColors.slate2, size: 18),
          ],
        ),
      ),
    );
  }
}

class _OrgOwnerChip extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        'Org owner',
        style: AppTextStyles.tiny.copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }
}
