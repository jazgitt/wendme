import '../../../../core/services/api_client.dart';
import '../../domain/entities/member.dart';
import '../../domain/entities/organization.dart';
import '../../domain/repositories/auth_repository.dart';

class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<Organization?> lookupOrganizationByEmailDomain(String workEmail) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<void> sendOtp({required String workEmail}) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<Member> verifyOtp({
    required String workEmail,
    required String code,
  }) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<Member?> getCurrentMember() {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<void> signOut() {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<Member> setDrivingModeEnabled({
    required String memberId,
    required bool enabled,
  }) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<Member> updatePhoneNumber({
    required String memberId,
    required String phoneNumber,
  }) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<Organization> getOrganization(String organizationId) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }
}
