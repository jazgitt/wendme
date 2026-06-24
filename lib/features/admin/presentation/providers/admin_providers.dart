import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/api_client_provider.dart';
import '../../../auth/domain/entities/member.dart';
import '../../../auth/domain/entities/member_domain_status.dart';
import '../../data/repositories/admin_repository_impl.dart';
import '../../domain/entities/admin_stats.dart';
import '../../domain/repositories/admin_repository.dart';

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return AdminRepositoryImpl(ref.read(apiClientProvider));
});

/// Stats for the currently signed-in admin's organisation.
final adminStatsProvider = FutureProvider.autoDispose
    .family<AdminStats, String>((ref, organizationId) {
  return ref.read(adminRepositoryProvider).getStats(organizationId);
});

/// Member list for the currently signed-in admin's organisation, with
/// mutation methods for the member-management actions in docs/specs.md §8.
class AdminMembersNotifier
    extends AutoDisposeFamilyAsyncNotifier<List<Member>, String> {
  @override
  Future<List<Member>> build(String organizationId) {
    return ref.read(adminRepositoryProvider).getMembers(organizationId);
  }

  Future<void> setMemberDomainStatus({
    required String memberId,
    required MemberDomainStatus status,
  }) async {
    await ref.read(adminRepositoryProvider).setMemberDomainStatus(
          memberId: memberId,
          status: status,
        );
    state = await AsyncValue.guard(() => build(arg));
  }

  Future<void> setOrgAdmin({
    required String memberId,
    required bool isOrgAdmin,
  }) async {
    await ref.read(adminRepositoryProvider).setOrgAdmin(
          memberId: memberId,
          isOrgAdmin: isOrgAdmin,
        );
    state = await AsyncValue.guard(() => build(arg));
  }
}

final adminMembersProvider = AsyncNotifierProvider.autoDispose
    .family<AdminMembersNotifier, List<Member>, String>(
  AdminMembersNotifier.new,
);
