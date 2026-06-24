import 'package:flutter_test/flutter_test.dart';
import 'package:wendme/features/admin/data/repositories/admin_repository_impl.dart';
import 'package:wendme/features/auth/domain/entities/member_domain_status.dart';

/// Covers the pure calculation/mapping logic factored out of
/// [AdminRepositoryImpl] (docs/specs.md §8 stats: rides-this-month
/// growth, match rate, member row mapping). The actual Supabase queries
/// (`getStats`/`getMembers`/`setMemberDomainStatus`/`setOrgAdmin`) call
/// concrete, non-mockable postgrest builder classes the same way
/// SupabaseAuthRepository does -- per CLAUDE.md, full backend-call testing
/// for that class is deferred to the Phase 8 testing effort (mocking
/// ApiClient/AuthRepository or a real test Supabase instance), and the same
/// applies here rather than improvising a brittle mock per-repository.
void main() {
  group('AdminRepositoryImpl.growthPercent', () {
    test('computes positive growth', () {
      final result = AdminRepositoryImpl.growthPercent(
        current: 124,
        previous: 100,
      );
      expect(result, 24.0);
    });

    test('computes negative growth', () {
      final result = AdminRepositoryImpl.growthPercent(
        current: 80,
        previous: 100,
      );
      expect(result, -20.0);
    });

    test('treats zero previous with current activity as +100%', () {
      final result = AdminRepositoryImpl.growthPercent(
        current: 5,
        previous: 0,
      );
      expect(result, 100.0);
    });

    test('treats zero previous and zero current as 0%, not NaN', () {
      final result = AdminRepositoryImpl.growthPercent(
        current: 0,
        previous: 0,
      );
      expect(result, 0.0);
    });
  });

  group('AdminRepositoryImpl.ratePercent', () {
    test('computes the match rate as a percentage', () {
      final result = AdminRepositoryImpl.ratePercent(
        successful: 91,
        total: 100,
      );
      expect(result, 91.0);
    });

    test('returns 0% when there are no matches at all, not NaN', () {
      final result = AdminRepositoryImpl.ratePercent(successful: 0, total: 0);
      expect(result, 0.0);
    });

    test('returns 100% when every match succeeded', () {
      final result = AdminRepositoryImpl.ratePercent(successful: 7, total: 7);
      expect(result, 100.0);
    });
  });

  group('AdminRepositoryImpl.memberFromRow', () {
    Map<String, dynamic> baseRow({
      String domainStatus = 'verified',
      bool isOrgAdmin = false,
    }) {
      return {
        'id': 'member-1',
        'organization_id': 'org-1',
        'full_name': 'Karan M.',
        'work_email': 'karan@northwind.co',
        'phone_number': null,
        'photo_url': null,
        'is_org_admin': isOrgAdmin,
        'is_driving_mode_enabled': true,
        'domain_status': domainStatus,
        'rating': 4.9,
        'rides_shared_count': 12,
        'co2_saved_kg': 3.5,
        'fuel_saved_amount': 7,
        'created_at': '2026-06-01T08:00:00.000Z',
      };
    }

    test('maps a verified, non-admin row', () {
      final member = AdminRepositoryImpl.memberFromRow(baseRow());

      expect(member.id, 'member-1');
      expect(member.organizationId, 'org-1');
      expect(member.fullName, 'Karan M.');
      expect(member.workEmail, 'karan@northwind.co');
      expect(member.isOrgAdmin, false);
      expect(member.domainStatus, MemberDomainStatus.verified);
      expect(member.rating, 4.9);
      expect(member.ridesSharedCount, 12);
      expect(member.co2SavedKg, 3.5);
      expect(member.fuelSavedAmount, 7.0);
      expect(member.createdAt, DateTime.parse('2026-06-01T08:00:00.000Z'));
    });

    test('maps domain_status pending_review to pendingReview', () {
      final member = AdminRepositoryImpl.memberFromRow(
        baseRow(domainStatus: 'pending_review'),
      );

      expect(member.domainStatus, MemberDomainStatus.pendingReview);
    });

    test('maps is_org_admin true through to the entity', () {
      final member = AdminRepositoryImpl.memberFromRow(
        baseRow(isOrgAdmin: true),
      );

      expect(member.isOrgAdmin, true);
    });

    test('coerces integer-typed numeric columns to double', () {
      // Supabase/postgrest can return numeric columns as int when the value
      // happens to be a whole number; the mapper must not assume double.
      final row = baseRow()
        ..['rating'] = 5
        ..['co2_saved_kg'] = 0
        ..['fuel_saved_amount'] = 10;

      final member = AdminRepositoryImpl.memberFromRow(row);

      expect(member.rating, 5.0);
      expect(member.co2SavedKg, 0.0);
      expect(member.fuelSavedAmount, 10.0);
    });
  });
}
