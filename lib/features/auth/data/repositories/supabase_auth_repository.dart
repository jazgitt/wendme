import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/services/api_client.dart';
import '../../domain/entities/member.dart';
import '../../domain/entities/member_domain_status.dart';
import '../../domain/entities/organization.dart';
import '../../domain/repositories/auth_repository.dart';

/// See supabase/migrations/0001_init_schema.sql for the schema this maps to,
/// and docs/specs.md §3 for the email-only-OTP / self-serve org rules.
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._apiClient);

  final ApiClient _apiClient;
  SupabaseClient get _db => _apiClient.supabase;

  @override
  Future<Organization?> lookupOrganizationByEmailDomain(
    String workEmail,
  ) async {
    final parts = workEmail.split('@');
    if (parts.length != 2 || parts.last.isEmpty) return null;
    final domain = parts.last;

    final row = await _db
        .from('organizations')
        .select()
        .eq('domain', domain)
        .maybeSingle();
    return row == null ? null : _organizationFromRow(row);
  }

  @override
  Future<void> sendOtp({required String workEmail}) async {
    await _db.auth.signInWithOtp(email: workEmail);
  }

  @override
  Future<Member> verifyOtp({
    required String workEmail,
    required String code,
  }) async {
    final response = await _db.auth.verifyOTP(
      email: workEmail,
      token: code,
      type: OtpType.email,
    );
    final userId = response.user?.id;
    if (userId == null) {
      throw Exception('Verification succeeded but no user was returned.');
    }
    // handle_new_user() (see migration) inserts the members row as part of
    // the same auth.users insert, so it should already exist here.
    return _requireMember(userId);
  }

  @override
  Future<Member?> getCurrentMember() async {
    final userId = _db.auth.currentUser?.id;
    if (userId == null) return null;
    final row = await _db
        .from('members')
        .select()
        .eq('id', userId)
        .maybeSingle();
    return row == null ? null : _memberFromRow(row);
  }

  @override
  Future<void> signOut() async {
    await _db.auth.signOut();
  }

  @override
  Future<Member> setDrivingModeEnabled({
    required String memberId,
    required bool enabled,
  }) async {
    final row = await _db
        .from('members')
        .update({'is_driving_mode_enabled': enabled})
        .eq('id', memberId)
        .select()
        .single();
    return _memberFromRow(row);
  }

  @override
  Future<Member> updatePhoneNumber({
    required String memberId,
    required String phoneNumber,
  }) async {
    final row = await _db
        .from('members')
        .update({'phone_number': phoneNumber})
        .eq('id', memberId)
        .select()
        .single();
    return _memberFromRow(row);
  }

  @override
  Future<Organization> getOrganization(String organizationId) async {
    final row = await _db
        .from('organizations')
        .select()
        .eq('id', organizationId)
        .single();
    return _organizationFromRow(row);
  }

  Future<Member> _requireMember(String userId) async {
    final row = await _db
        .from('members')
        .select()
        .eq('id', userId)
        .single();
    return _memberFromRow(row);
  }

  Member _memberFromRow(Map<String, dynamic> row) {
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

  Organization _organizationFromRow(Map<String, dynamic> row) {
    return Organization(
      id: row['id'] as String,
      name: row['name'] as String,
      domain: row['domain'] as String,
      memberCount: row['member_count'] as int,
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }
}
