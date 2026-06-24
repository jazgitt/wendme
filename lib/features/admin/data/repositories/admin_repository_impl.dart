import '../../../../core/services/api_client.dart';
import '../../../auth/domain/entities/member.dart';
import '../../../auth/domain/entities/member_domain_status.dart';
import '../../domain/entities/admin_stats.dart';
import '../../domain/repositories/admin_repository.dart';

class AdminRepositoryImpl implements AdminRepository {
  AdminRepositoryImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<AdminStats> getStats(String organizationId) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<List<Member>> getMembers(String organizationId) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<void> setMemberDomainStatus({
    required String memberId,
    required MemberDomainStatus status,
  }) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<void> setOrgAdmin({
    required String memberId,
    required bool isOrgAdmin,
  }) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }
}
