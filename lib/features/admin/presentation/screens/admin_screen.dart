import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../auth/domain/entities/member.dart';
import '../../../auth/domain/entities/member_domain_status.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/entities/admin_stats.dart';
import '../providers/admin_providers.dart';

/// Per-organisation admin console (docs/specs.md section 8): verified member
/// count + trend, rides-this-month + trend, active-now, match rate, a 7-day
/// rides bar chart, and a member-management list with domain status/role
/// actions. Layout/visuals follow the prototype's admin screen.
class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key});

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
          return _AdminBody(organizationId: member.organizationId);
        },
      ),
    );
  }
}

class _AdminBody extends ConsumerWidget {
  const _AdminBody({required this.organizationId});

  final String organizationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(adminStatsProvider(organizationId));
    final members = ref.watch(adminMembersProvider(organizationId));

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(22),
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back, color: AppColors.ink),
              ),
              const SizedBox(width: 4),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Admin console', style: AppTextStyles.h2),
                  Text('Organisation overview', style: AppTextStyles.tiny),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          stats.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, _) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text('Could not load stats: $error', style: AppTextStyles.muted),
            ),
            data: (data) => _StatsSection(stats: data),
          ),
          const SizedBox(height: 22),
          Text('Member management', style: AppTextStyles.h3),
          const SizedBox(height: 10),
          members.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, _) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text('Could not load members: $error', style: AppTextStyles.muted),
            ),
            data: (memberList) => _MemberList(
              members: memberList,
              organizationId: organizationId,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatsSection extends StatelessWidget {
  const _StatsSection({required this.stats});

  final AdminStats stats;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _StatCard(
                label: 'Verified members',
                value: '${stats.verifiedMemberCount}',
                delta: '▲ ${stats.memberCountWeeklyDelta} this week',
                deltaPositive: stats.memberCountWeeklyDelta >= 0,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                label: 'Rides this month',
                value: '${stats.ridesThisMonth}',
                delta:
                    '${stats.ridesMonthlyGrowthPercent >= 0 ? '▲' : '▼'} '
                    '${stats.ridesMonthlyGrowthPercent.abs().toStringAsFixed(0)}%',
                deltaPositive: stats.ridesMonthlyGrowthPercent >= 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _StatCard(
                label: 'Active now',
                value: '${stats.activeNowCount}',
                delta: '${stats.activeDriversCount} drivers',
                deltaPositive: null,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                label: 'Match rate',
                value: '${stats.matchRatePercent.toStringAsFixed(0)}%',
                delta: 'last 30 days',
                deltaPositive: null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text('Rides — last 7 days', style: AppTextStyles.h3),
        const SizedBox(height: 10),
        _RidesBarChart(counts: stats.dailyRideCountsLast7Days),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.delta,
    required this.deltaPositive,
  });

  final String label;
  final String value;
  final String delta;

  /// true = green up styling, false = red-ish down, null = neutral muted
  /// styling (matches the prototype's .d.up / .d.muted variants).
  final bool? deltaPositive;

  @override
  Widget build(BuildContext context) {
    final deltaColor = deltaPositive == null
        ? AppColors.slate2
        : (deltaPositive! ? AppColors.signalDeep : Colors.redAccent);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        border: Border.all(color: AppColors.line),
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: AppTextStyles.data.copyWith(
              fontSize: 26,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: AppTextStyles.tiny.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Text(
            delta,
            style: AppTextStyles.data.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: deltaColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _RidesBarChart extends StatelessWidget {
  const _RidesBarChart({required this.counts});

  /// Oldest to newest, length 7.
  final List<int> counts;

  static const _dayLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    final maxCount = counts.isEmpty
        ? 1
        : counts.reduce((a, b) => a > b ? a : b).clamp(1, double.infinity).toInt();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        border: Border.all(color: AppColors.line),
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 90,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(counts.length, (i) {
                final heightFraction = counts[i] / maxCount;
                final isRecent = i >= counts.length - 2;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FractionallySizedBox(
                      heightFactor: heightFraction.clamp(0.05, 1.0),
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        decoration: BoxDecoration(
                          color: isRecent ? AppColors.line : AppColors.signal,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(_dayLabels[0], style: AppTextStyles.tiny),
              Text(_dayLabels[2], style: AppTextStyles.tiny),
              Text(_dayLabels[4], style: AppTextStyles.tiny),
              Text(_dayLabels[6], style: AppTextStyles.tiny),
            ],
          ),
        ],
      ),
    );
  }
}

class _MemberList extends ConsumerWidget {
  const _MemberList({required this.members, required this.organizationId});

  final List<Member> members;
  final String organizationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (members.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Text('No members yet.', style: AppTextStyles.muted),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        border: Border.all(color: AppColors.line),
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: Column(
        children: [
          for (var i = 0; i < members.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.line),
            _MemberRow(
              member: members[i],
              onSetDomainStatus: (status) => ref
                  .read(adminMembersProvider(organizationId).notifier)
                  .setMemberDomainStatus(
                    memberId: members[i].id,
                    status: status,
                  ),
              onSetOrgAdmin: (isOrgAdmin) => ref
                  .read(adminMembersProvider(organizationId).notifier)
                  .setOrgAdmin(
                    memberId: members[i].id,
                    isOrgAdmin: isOrgAdmin,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.onSetDomainStatus,
    required this.onSetOrgAdmin,
  });

  final Member member;
  final void Function(MemberDomainStatus status) onSetDomainStatus;
  final void Function(bool isOrgAdmin) onSetOrgAdmin;

  @override
  Widget build(BuildContext context) {
    final isPending = member.domainStatus == MemberDomainStatus.pendingReview;
    final initials = member.fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .map((p) => p[0])
        .take(2)
        .join()
        .toUpperCase();

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFDDE6F1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              initials.isEmpty ? '?' : initials,
              style: AppTextStyles.h3.copyWith(fontSize: 13),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(member.fullName, style: AppTextStyles.h3.copyWith(fontSize: 13.5)),
                Text(
                  isPending
                      ? 'Pending domain check'
                      : '${member.isOrgAdmin ? 'Org Admin' : 'Member'} • ★ ${member.rating.toStringAsFixed(1)}',
                  style: AppTextStyles.tiny,
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              switch (value) {
                case 'verify':
                  onSetDomainStatus(MemberDomainStatus.verified);
                case 'review':
                  onSetDomainStatus(MemberDomainStatus.pendingReview);
                case 'promote':
                  onSetOrgAdmin(true);
                case 'demote':
                  onSetOrgAdmin(false);
              }
            },
            itemBuilder: (context) => [
              if (isPending)
                const PopupMenuItem(value: 'verify', child: Text('Mark verified'))
              else
                const PopupMenuItem(value: 'review', child: Text('Flag for review')),
              if (member.isOrgAdmin)
                const PopupMenuItem(value: 'demote', child: Text('Remove Org Admin'))
              else
                const PopupMenuItem(value: 'promote', child: Text('Make Org Admin')),
            ],
            child: _StatusChip(isPending: isPending),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.isPending});

  final bool isPending;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: isPending ? const Color(0xFFFDF1DD) : AppColors.signalTint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        isPending ? 'Review' : 'Active',
        style: AppTextStyles.tiny.copyWith(
          fontWeight: FontWeight.w700,
          color: isPending ? const Color(0xFFA86A12) : AppColors.signalDeep,
        ),
      ),
    );
  }
}
