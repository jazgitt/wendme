class AdminStats {
  const AdminStats({
    required this.organizationId,
    required this.verifiedMemberCount,
    required this.memberCountWeeklyDelta,
    required this.ridesThisMonth,
    required this.ridesMonthlyGrowthPercent,
    required this.activeNowCount,
    required this.activeDriversCount,
    required this.matchRatePercent,
    required this.dailyRideCountsLast7Days,
  });

  final String organizationId;
  final int verifiedMemberCount;
  final int memberCountWeeklyDelta;
  final int ridesThisMonth;
  final double ridesMonthlyGrowthPercent;
  final int activeNowCount;
  final int activeDriversCount;
  final double matchRatePercent;

  /// Oldest to newest, length 7.
  final List<int> dailyRideCountsLast7Days;
}
