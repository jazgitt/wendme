import '../../domain/entities/member.dart';
import '../../domain/entities/member_domain_status.dart';
import '../../domain/entities/organization.dart';
import '../../domain/repositories/auth_repository.dart';

/// In-memory stand-in for [AuthRepository] until a real backend is wired up.
/// Mirrors the "Aanya Rao @ Northwind Logistics" example used throughout
/// docs/prototype/wendme-prototype.html. The OTP is always "123456".
class FakeAuthRepository implements AuthRepository {
  static const _fakeOtp = '123456';
  static const _networkDelay = Duration(milliseconds: 600);

  final Organization _northwind = Organization(
    id: 'org-northwind',
    name: 'Northwind Logistics',
    domain: 'northwind.co',
    memberCount: 412,
    createdAt: DateTime(2024, 1, 1),
  );

  Member? _currentMember;
  String? _pendingEmail;

  @override
  Future<Organization?> lookupOrganizationByEmailDomain(
    String workEmail,
  ) async {
    await Future<void>.delayed(_networkDelay);
    final parts = workEmail.split('@');
    final domain = parts.length == 2 ? parts.last : null;
    if (domain == _northwind.domain) return _northwind;
    return null;
  }

  @override
  Future<void> sendOtp({required String workEmail}) async {
    await Future<void>.delayed(_networkDelay);
    _pendingEmail = workEmail;
  }

  @override
  Future<Member> verifyOtp({
    required String workEmail,
    required String code,
  }) async {
    await Future<void>.delayed(_networkDelay);
    if (workEmail != _pendingEmail || code != _fakeOtp) {
      throw Exception('Invalid verification code.');
    }
    final member = Member(
      id: 'member-aanya',
      organizationId: _northwind.id,
      fullName: 'Aanya Rao',
      workEmail: workEmail,
      isOrgAdmin: true,
      isDrivingModeEnabled: false,
      domainStatus: MemberDomainStatus.verified,
      rating: 4.9,
      ridesSharedCount: 86,
      co2SavedKg: 312,
      fuelSavedAmount: 14000,
      createdAt: DateTime(2024, 3, 1),
    );
    _currentMember = member;
    return member;
  }

  @override
  Future<Member?> getCurrentMember() async {
    await Future<void>.delayed(_networkDelay);
    return _currentMember;
  }

  @override
  Future<void> signOut() async {
    await Future<void>.delayed(_networkDelay);
    _currentMember = null;
    _pendingEmail = null;
  }

  @override
  Future<Member> setDrivingModeEnabled({
    required String memberId,
    required bool enabled,
  }) async {
    await Future<void>.delayed(_networkDelay);
    final member = _currentMember;
    if (member == null || member.id != memberId) {
      throw Exception('No signed-in member with id $memberId.');
    }
    final updated = member.copyWith(isDrivingModeEnabled: enabled);
    _currentMember = updated;
    return updated;
  }

  @override
  Future<Member> updatePhoneNumber({
    required String memberId,
    required String phoneNumber,
  }) async {
    await Future<void>.delayed(_networkDelay);
    final member = _currentMember;
    if (member == null || member.id != memberId) {
      throw Exception('No signed-in member with id $memberId.');
    }
    final updated = Member(
      id: member.id,
      organizationId: member.organizationId,
      fullName: member.fullName,
      workEmail: member.workEmail,
      phoneNumber: phoneNumber,
      photoUrl: member.photoUrl,
      isOrgAdmin: member.isOrgAdmin,
      isDrivingModeEnabled: member.isDrivingModeEnabled,
      domainStatus: member.domainStatus,
      rating: member.rating,
      ridesSharedCount: member.ridesSharedCount,
      co2SavedKg: member.co2SavedKg,
      fuelSavedAmount: member.fuelSavedAmount,
      createdAt: member.createdAt,
    );
    _currentMember = updated;
    return updated;
  }

  @override
  Future<Organization> getOrganization(String organizationId) async {
    await Future<void>.delayed(_networkDelay);
    if (organizationId != _northwind.id) {
      throw Exception('Unknown organization id $organizationId.');
    }
    return _northwind;
  }
}
