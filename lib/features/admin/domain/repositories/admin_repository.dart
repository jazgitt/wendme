import '../../../auth/domain/entities/member.dart';
import '../../../auth/domain/entities/member_domain_status.dart';
import '../entities/admin_stats.dart';

/// See docs/specs.md §8 — admin console is scoped per organisation; there is
/// no platform-wide admin role in v1.
abstract class AdminRepository {
  Future<AdminStats> getStats(String organizationId);

  Future<List<Member>> getMembers(String organizationId);

  Future<void> setMemberDomainStatus({
    required String memberId,
    required MemberDomainStatus status,
  });

  Future<void> setOrgAdmin({
    required String memberId,
    required bool isOrgAdmin,
  });
}
