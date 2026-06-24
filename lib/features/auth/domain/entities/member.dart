import 'member_domain_status.dart';

class Member {
  const Member({
    required this.id,
    required this.organizationId,
    required this.fullName,
    required this.workEmail,
    required this.isOrgAdmin,
    required this.isDrivingModeEnabled,
    required this.domainStatus,
    required this.rating,
    required this.ridesSharedCount,
    required this.co2SavedKg,
    required this.fuelSavedAmount,
    required this.createdAt,
    this.phoneNumber,
    this.photoUrl,
  });

  final String id;
  final String organizationId;
  final String fullName;
  final String workEmail;

  /// Used only for in-app masked calling (docs/specs.md §3, §7) — never for
  /// OTP/authentication.
  final String? phoneNumber;
  final String? photoUrl;

  final bool isOrgAdmin;

  /// Per-session driver/passenger toggle, not a permanent role.
  final bool isDrivingModeEnabled;
  final MemberDomainStatus domainStatus;

  final double rating;
  final int ridesSharedCount;
  final double co2SavedKg;
  final double fuelSavedAmount;

  final DateTime createdAt;

  Member copyWith({bool? isDrivingModeEnabled}) {
    return Member(
      id: id,
      organizationId: organizationId,
      fullName: fullName,
      workEmail: workEmail,
      phoneNumber: phoneNumber,
      photoUrl: photoUrl,
      isOrgAdmin: isOrgAdmin,
      isDrivingModeEnabled: isDrivingModeEnabled ?? this.isDrivingModeEnabled,
      domainStatus: domainStatus,
      rating: rating,
      ridesSharedCount: ridesSharedCount,
      co2SavedKg: co2SavedKg,
      fuelSavedAmount: fuelSavedAmount,
      createdAt: createdAt,
    );
  }
}
