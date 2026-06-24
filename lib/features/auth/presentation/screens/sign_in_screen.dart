import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../domain/entities/organization.dart';
import '../providers/auth_providers.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _emailController = TextEditingController(
    text: 'aanya.rao@northwind.co',
  );
  Organization? _recognizedOrg;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _onEmailChanged(_emailController.text);
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _onEmailChanged(String value) async {
    final org = await ref
        .read(authRepositoryProvider)
        .lookupOrganizationByEmailDomain(value);
    if (!mounted) return;
    setState(() => _recognizedOrg = org);
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) return;
    setState(() => _isSubmitting = true);
    await ref.read(sessionProvider.notifier).sendOtp(email);
    ref.read(pendingSignInEmailProvider.notifier).state = email;
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    context.go(AppRoutes.verify);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 24),
              Text('Step 1 of 2', style: AppTextStyles.eyebrow),
              const SizedBox(height: 10),
              Text('Use your work email', style: AppTextStyles.h1),
              const SizedBox(height: 8),
              Text(
                'We verify your company domain so every member is a real '
                'colleague — never the general public.',
                style: AppTextStyles.muted,
              ),
              const SizedBox(height: 26),
              Text('Work email', style: AppTextStyles.tiny),
              const SizedBox(height: 7),
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                onChanged: _onEmailChanged,
              ),
              const SizedBox(height: 16),
              if (_recognizedOrg != null) _RecognizedOrgCard(org: _recognizedOrg!),
              const Spacer(),
              ElevatedButton(
                onPressed: _isSubmitting ? null : _submit,
                child: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Send verification code'),
              ),
              const SizedBox(height: 22),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecognizedOrgCard extends StatelessWidget {
  const _RecognizedOrgCard({required this.org});

  final Organization org;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.signalTint,
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: Row(
        children: [
          const Icon(Icons.verified, color: AppColors.signalDeep),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${org.name} — recognised',
                  style: AppTextStyles.h3,
                ),
                Text(
                  '${org.memberCount} colleagues already on WendMe',
                  style: AppTextStyles.tiny,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
