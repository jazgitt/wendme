import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../providers/auth_providers.dart';

class OtpVerificationScreen extends ConsumerStatefulWidget {
  const OtpVerificationScreen({super.key});

  @override
  ConsumerState<OtpVerificationScreen> createState() =>
      _OtpVerificationScreenState();
}

class _OtpVerificationScreenState
    extends ConsumerState<OtpVerificationScreen> {
  static const _resendCooldown = Duration(seconds: 24);

  final _codeController = TextEditingController();
  Timer? _resendTimer;
  int _secondsRemaining = _resendCooldown.inSeconds;
  String? _errorText;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _startResendCountdown();
  }

  void _startResendCountdown() {
    setState(() => _secondsRemaining = _resendCooldown.inSeconds);
    _resendTimer?.cancel();
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsRemaining <= 1) {
        timer.cancel();
        setState(() => _secondsRemaining = 0);
        return;
      }
      setState(() => _secondsRemaining -= 1);
    });
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _resend(String email) async {
    await ref.read(sessionProvider.notifier).sendOtp(email);
    _startResendCountdown();
  }

  Future<void> _verify(String email) async {
    setState(() {
      _isSubmitting = true;
      _errorText = null;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .verifyOtp(workEmail: email, code: _codeController.text.trim());
      if (!mounted) return;
      context.go(AppRoutes.roleSelect);
    } catch (_) {
      setState(() => _errorText = 'Incorrect code. Please try again.');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(pendingSignInEmailProvider) ?? '';

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 24),
              Text('Step 2 of 2', style: AppTextStyles.eyebrow),
              const SizedBox(height: 10),
              Text('Enter the code', style: AppTextStyles.h1),
              const SizedBox(height: 8),
              Text.rich(
                TextSpan(
                  style: AppTextStyles.muted,
                  children: [
                    const TextSpan(text: 'We sent a 6-digit code to\n'),
                    TextSpan(
                      text: email,
                      style: AppTextStyles.body.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _codeController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                style: AppTextStyles.data.copyWith(fontSize: 20),
                decoration: const InputDecoration(counterText: ''),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorText!,
                  style: AppTextStyles.tiny.copyWith(color: Colors.red),
                ),
              ],
              const SizedBox(height: 14),
              GestureDetector(
                onTap: _secondsRemaining == 0 ? () => _resend(email) : null,
                child: Text(
                  _secondsRemaining > 0
                      ? "Didn't get it? Resend in 0:${_secondsRemaining.toString().padLeft(2, '0')}"
                      : "Didn't get it? Resend",
                  style: AppTextStyles.tiny.copyWith(
                    color: _secondsRemaining == 0
                        ? AppColors.signalDeep
                        : AppColors.slate2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Spacer(),
              ElevatedButton(
                onPressed: _isSubmitting ? null : () => _verify(email),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Verify & continue'),
              ),
              const SizedBox(height: 22),
            ],
          ),
        ),
      ),
    );
  }
}
