import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wendme/features/admin/domain/entities/admin_stats.dart';
import 'package:wendme/features/admin/domain/repositories/admin_repository.dart';
import 'package:wendme/features/admin/presentation/providers/admin_providers.dart';
import 'package:wendme/features/admin/presentation/screens/admin_screen.dart';
import 'package:wendme/features/auth/domain/entities/member.dart';
import 'package:wendme/features/auth/domain/entities/member_domain_status.dart';
import 'package:wendme/features/auth/presentation/providers/auth_providers.dart';

class _FixedSessionNotifier extends SessionNotifier {
  _FixedSessionNotifier(this._member);

  final Member _member;

  @override
  Future<Member?> build() async => _member;
}

class _FakeAdminRepository implements AdminRepository {
  _FakeAdminRepository({required this.stats, required this.members});

  final AdminStats stats;
  List<Member> members;

  @override
  Future<AdminStats> getStats(String organizationId) async => stats;

  @override
  Future<List<Member>> getMembers(String organizationId) async => members;

  @override
  Future<void> setMemberDomainStatus({
    required String memberId,
    required MemberDomainStatus status,
  }) async {
    members = [
      for (final member in members)
        if (member.id == memberId)
          Member(
            id: member.id,
            organizationId: member.organizationId,
            fullName: member.fullName,
            workEmail: member.workEmail,
            phoneNumber: member.phoneNumber,
            photoUrl: member.photoUrl,
            isOrgAdmin: member.isOrgAdmin,
            isDrivingModeEnabled: member.isDrivingModeEnabled,
            domainStatus: status,
            rating: member.rating,
            ridesSharedCount: member.ridesSharedCount,
            co2SavedKg: member.co2SavedKg,
            fuelSavedAmount: member.fuelSavedAmount,
            createdAt: member.createdAt,
          )
        else
          member,
    ];
  }

  @override
  Future<void> setOrgAdmin({
    required String memberId,
    required bool isOrgAdmin,
  }) async {
    members = [
      for (final member in members)
        if (member.id == memberId)
          Member(
            id: member.id,
            organizationId: member.organizationId,
            fullName: member.fullName,
            workEmail: member.workEmail,
            phoneNumber: member.phoneNumber,
            photoUrl: member.photoUrl,
            isOrgAdmin: isOrgAdmin,
            isDrivingModeEnabled: member.isDrivingModeEnabled,
            domainStatus: member.domainStatus,
            rating: member.rating,
            ridesSharedCount: member.ridesSharedCount,
            co2SavedKg: member.co2SavedKg,
            fuelSavedAmount: member.fuelSavedAmount,
            createdAt: member.createdAt,
          )
        else
          member,
    ];
  }
}

void main() {
  const orgId = 'org-northwind';

  Member sampleAdminMember() => Member(
        id: 'member-aanya',
        organizationId: orgId,
        fullName: 'Aanya Rao',
        workEmail: 'aanya@northwind.co',
        isOrgAdmin: true,
        isDrivingModeEnabled: false,
        domainStatus: MemberDomainStatus.verified,
        rating: 4.9,
        ridesSharedCount: 86,
        co2SavedKg: 312,
        fuelSavedAmount: 14000,
        createdAt: DateTime(2024, 3, 1),
      );

  AdminStats sampleStats() => const AdminStats(
        organizationId: orgId,
        verifiedMemberCount: 412,
        memberCountWeeklyDelta: 18,
        ridesThisMonth: 1284,
        ridesMonthlyGrowthPercent: 23,
        activeNowCount: 37,
        activeDriversCount: 11,
        matchRatePercent: 91,
        dailyRideCountsLast7Days: [40, 52, 44, 60, 50, 18, 12],
      );

  List<Member> sampleMembers() => [
        Member(
          id: 'member-karan',
          organizationId: orgId,
          fullName: 'Karan M.',
          workEmail: 'karan@northwind.co',
          isOrgAdmin: false,
          isDrivingModeEnabled: true,
          domainStatus: MemberDomainStatus.verified,
          rating: 4.9,
          ridesSharedCount: 40,
          co2SavedKg: 100,
          fuelSavedAmount: 200,
          createdAt: DateTime(2026, 1, 1),
        ),
        Member(
          id: 'member-rohan',
          organizationId: orgId,
          fullName: 'Rohan S.',
          workEmail: 'rohan@northwind.co',
          isOrgAdmin: false,
          isDrivingModeEnabled: false,
          domainStatus: MemberDomainStatus.pendingReview,
          rating: 4.5,
          ridesSharedCount: 2,
          co2SavedKg: 5,
          fuelSavedAmount: 10,
          createdAt: DateTime(2026, 2, 1),
        ),
      ];

  Future<void> pumpAdminScreen(
    WidgetTester tester, {
    required _FakeAdminRepository fakeAdminRepository,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(
            () => _FixedSessionNotifier(sampleAdminMember()),
          ),
          adminRepositoryProvider.overrideWithValue(fakeAdminRepository),
        ],
        child: const MaterialApp(home: AdminScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows stat card values from AdminStats', (tester) async {
    final fakeAdmin = _FakeAdminRepository(
      stats: sampleStats(),
      members: sampleMembers(),
    );

    await pumpAdminScreen(tester, fakeAdminRepository: fakeAdmin);

    expect(find.text('Admin console'), findsOneWidget);
    expect(find.text('412'), findsOneWidget);
    expect(find.text('1284'), findsOneWidget);
    expect(find.text('37'), findsOneWidget);
    expect(find.text('91%'), findsOneWidget);
  });

  testWidgets('lists members with their domain status', (tester) async {
    final fakeAdmin = _FakeAdminRepository(
      stats: sampleStats(),
      members: sampleMembers(),
    );

    await pumpAdminScreen(tester, fakeAdminRepository: fakeAdmin);

    expect(find.text('Karan M.'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Rohan S.'), findsOneWidget);
    expect(find.text('Pending domain check'), findsOneWidget);
    expect(find.text('Review'), findsOneWidget);
  });

  testWidgets('shows an empty state when there are no members yet', (
    tester,
  ) async {
    final fakeAdmin = _FakeAdminRepository(stats: sampleStats(), members: []);

    await pumpAdminScreen(tester, fakeAdminRepository: fakeAdmin);

    expect(find.text('No members yet.'), findsOneWidget);
  });
}
