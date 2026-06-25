import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/services/api_client.dart';
import '../../../auth/domain/entities/member.dart';
import '../../../auth/domain/entities/member_domain_status.dart';
import '../../domain/entities/admin_stats.dart';
import '../../domain/repositories/admin_repository.dart';

/// See supabase/migrations/0001_init_schema.sql for the schema this maps to,
/// and docs/specs.md §8 for the admin-console stats this repository serves.
///
/// There is no dedicated stats view/RPC yet (build-plan Phase 5 doesn't call
/// for one), so stats are computed here from `members`/`rides`/`ride_matches`
/// via count queries scoped by organisation. If these queries become a
/// bottleneck, a Postgres view or RPC is the natural next step — nothing here
/// is a long-term design commitment.
class AdminRepositoryImpl implements AdminRepository {
  AdminRepositoryImpl(this._apiClient);

  final ApiClient _apiClient;
  SupabaseClient get _db => _apiClient.supabase;

  @override
  Future<AdminStats> getStats(String organizationId) async {
    final now = DateTime.now().toUtc();
    final startOfThisMonth = DateTime.utc(now.year, now.month, 1);
    final startOfLastMonth = DateTime.utc(now.year, now.month - 1, 1);
    final sevenDaysAgo = now.subtract(const Duration(days: 7));
    final thirtyDaysAgo = now.subtract(const Duration(days: 30));

    final verifiedMemberCount = await _count(
      'members',
      (q) => q
          .eq('organization_id', organizationId)
          .eq('domain_status', 'verified'),
    );

    final memberCountWeeklyDelta = await _count(
      'members',
      (q) => q
          .eq('organization_id', organizationId)
          .gte('created_at', sevenDaysAgo.toIso8601String()),
    );

    final ridesThisMonth = await _count(
      'rides',
      (q) => q
          .eq('organization_id', organizationId)
          .gte('created_at', startOfThisMonth.toIso8601String()),
    );

    final ridesLastMonth = await _count(
      'rides',
      (q) => q
          .eq('organization_id', organizationId)
          .gte('created_at', startOfLastMonth.toIso8601String())
          .lt('created_at', startOfThisMonth.toIso8601String()),
    );

    final ridesMonthlyGrowthPercent = AdminRepositoryImpl.growthPercent(
      current: ridesThisMonth,
      previous: ridesLastMonth,
    );

    // "Active now" (docs/specs.md §8) is approximated as drivers with a Live
    // ride right now, since ride_matches has no organization_id column and
    // PostgREST can't express the join needed to also count currently
    // matched passengers without a dedicated RPC/view. Judgment call, noted
    // for whoever builds the dedicated stats RPC later.
    final activeDriversCount = await _count(
      'rides',
      (q) => q.eq('organization_id', organizationId).eq('status', 'live'),
    );
    final activeNowCount = activeDriversCount;

    final totalMatchesLast30Days = await _count(
      'ride_matches',
      (q) => q.gte('requested_at', thirtyDaysAgo.toIso8601String()),
    );

    final successfulMatchesLast30Days = await _count(
      'ride_matches',
      (q) => q
          .gte('requested_at', thirtyDaysAgo.toIso8601String())
          .inFilter('status', ['confirmed', 'completed']),
    );

    final matchRatePercent = AdminRepositoryImpl.ratePercent(
      successful: successfulMatchesLast30Days,
      total: totalMatchesLast30Days,
    );

    final dailyRideCountsLast7Days = await _dailyRideCounts(
      organizationId,
      now,
    );

    return AdminStats(
      organizationId: organizationId,
      verifiedMemberCount: verifiedMemberCount,
      memberCountWeeklyDelta: memberCountWeeklyDelta,
      ridesThisMonth: ridesThisMonth,
      ridesMonthlyGrowthPercent: ridesMonthlyGrowthPercent,
      activeNowCount: activeNowCount,
      activeDriversCount: activeDriversCount,
      matchRatePercent: matchRatePercent,
      dailyRideCountsLast7Days: dailyRideCountsLast7Days,
    );
  }

  @override
  Future<List<Member>> getMembers(String organizationId) async {
    final rows = await _db
        .from('members')
        .select()
        .eq('organization_id', organizationId)
        .order('created_at');
    return (rows as List)
        .map((row) => AdminRepositoryImpl.memberFromRow(row as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<void> setMemberDomainStatus({
    required String memberId,
    required MemberDomainStatus status,
  }) async {
    await _db
        .from('members')
        .update({
          'domain_status': status == MemberDomainStatus.verified
              ? 'verified'
              : 'pending_review',
        })
        .eq('id', memberId);
  }

  @override
  Future<void> setOrgAdmin({
    required String memberId,
    required bool isOrgAdmin,
  }) async {
    await _db
        .from('members')
        .update({'is_org_admin': isOrgAdmin})
        .eq('id', memberId);
  }

  Future<int> _count(
    String table,
    PostgrestFilterBuilder Function(PostgrestFilterBuilder query) filter,
  ) async {
    final query = filter(_db.from(table).select());
    final response = await query.count(CountOption.exact);
    return response.count;
  }

  Future<List<int>> _dailyRideCounts(
    String organizationId,
    DateTime now,
  ) async {
    // 7 independent count queries — run concurrently rather than awaiting
    // one day at a time, since each is a separate round trip to Supabase
    // and none depends on another's result.
    return Future.wait(
      List.generate(7, (i) => 6 - i).map((daysAgo) {
        final dayStart = DateTime.utc(now.year, now.month, now.day - daysAgo);
        final dayEnd = dayStart.add(const Duration(days: 1));
        return _count(
          'rides',
          (q) => q
              .eq('organization_id', organizationId)
              .gte('created_at', dayStart.toIso8601String())
              .lt('created_at', dayEnd.toIso8601String()),
        );
      }),
    );
  }

  /// Visible for testing: the percentage change from [previous] to
  /// [current], with the same edge-case handling used by [getStats] (no
  /// previous-period data is treated as +100% if there's current activity,
  /// 0% otherwise, rather than dividing by zero).
  @visibleForTesting
  static double growthPercent({required int current, required int previous}) {
    if (previous == 0) return current == 0 ? 0.0 : 100.0;
    return ((current - previous) / previous) * 100.0;
  }

  /// Visible for testing: [successful] as a percentage of [total], treating
  /// zero total matches as a 0% rate rather than dividing by zero.
  @visibleForTesting
  static double ratePercent({required int successful, required int total}) {
    if (total == 0) return 0.0;
    return (successful / total) * 100.0;
  }

  /// Visible for testing: maps a raw `members` row (as returned by
  /// supabase_flutter) to the `auth`-owned [Member] entity.
  @visibleForTesting
  static Member memberFromRow(Map<String, dynamic> row) {
    return Member(
      id: row['id'] as String,
      organizationId: row['organization_id'] as String,
      fullName: row['full_name'] as String,
      workEmail: row['work_email'] as String,
      phoneNumber: row['phone_number'] as String?,
      photoUrl: row['photo_url'] as String?,
      isOrgAdmin: row['is_org_admin'] as bool,
      isDrivingModeEnabled: row['is_driving_mode_enabled'] as bool,
      domainStatus: row['domain_status'] == 'verified'
          ? MemberDomainStatus.verified
          : MemberDomainStatus.pendingReview,
      rating: (row['rating'] as num).toDouble(),
      ridesSharedCount: row['rides_shared_count'] as int,
      co2SavedKg: (row['co2_saved_kg'] as num).toDouble(),
      fuelSavedAmount: (row['fuel_saved_amount'] as num).toDouble(),
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }
}
