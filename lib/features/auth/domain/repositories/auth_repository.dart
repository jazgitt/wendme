import '../entities/member.dart';
import '../entities/organization.dart';

/// See docs/specs.md §3. All OTPs are sent by email only.
abstract class AuthRepository {
  Future<Organization?> lookupOrganizationByEmailDomain(String workEmail);

  /// Sends a 6-digit OTP to [workEmail]. If the domain has no matching
  /// [Organization], a new one is created for it on successful verification.
  Future<void> sendOtp({required String workEmail});

  Future<Member> verifyOtp({required String workEmail, required String code});

  Future<Member?> getCurrentMember();

  Future<void> signOut();

  Future<Member> setDrivingModeEnabled({
    required String memberId,
    required bool enabled,
  });

  /// Stores [phoneNumber] for in-app masked calling only (docs/specs.md §3,
  /// §7) — never used for OTP/authentication and never shown to other
  /// members directly.
  Future<Member> updatePhoneNumber({
    required String memberId,
    required String phoneNumber,
  });

  Future<Organization> getOrganization(String organizationId);
}
