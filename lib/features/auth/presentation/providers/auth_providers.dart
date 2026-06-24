import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/api_client_provider.dart';
import '../../data/repositories/supabase_auth_repository.dart';
import '../../domain/entities/member.dart';
import '../../domain/repositories/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return SupabaseAuthRepository(ref.read(apiClientProvider));
});

/// Holds the work email between the sign-in and OTP-verification screens.
final pendingSignInEmailProvider = StateProvider<String?>((ref) => null);

/// Current session. `null` means signed out.
class SessionNotifier extends AsyncNotifier<Member?> {
  @override
  Future<Member?> build() {
    return ref.read(authRepositoryProvider).getCurrentMember();
  }

  Future<void> sendOtp(String workEmail) async {
    await ref.read(authRepositoryProvider).sendOtp(workEmail: workEmail);
  }

  Future<void> verifyOtp({required String workEmail, required String code}) async {
    final repository = ref.read(authRepositoryProvider);
    final member = await repository.verifyOtp(workEmail: workEmail, code: code);
    state = AsyncData(member);
  }

  Future<void> setDrivingModeEnabled(bool enabled) async {
    final current = state.value;
    if (current == null) return;
    final repository = ref.read(authRepositoryProvider);
    final updated = await repository.setDrivingModeEnabled(
      memberId: current.id,
      enabled: enabled,
    );
    state = AsyncData(updated);
  }

  Future<void> updatePhoneNumber(String phoneNumber) async {
    final current = state.value;
    if (current == null) return;
    final repository = ref.read(authRepositoryProvider);
    final updated = await repository.updatePhoneNumber(
      memberId: current.id,
      phoneNumber: phoneNumber,
    );
    state = AsyncData(updated);
  }

  Future<void> signOut() async {
    await ref.read(authRepositoryProvider).signOut();
    state = const AsyncData(null);
  }
}

final sessionProvider = AsyncNotifierProvider<SessionNotifier, Member?>(
  SessionNotifier.new,
);
