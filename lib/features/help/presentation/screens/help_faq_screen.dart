import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../widgets/faq_tile.dart';

/// Static Help & FAQ screen — copy ported verbatim from the "Help / Privacy"
/// screen (`data-id="help"`) in docs/prototype/wendme-prototype.html.
class HelpFaqScreen extends StatelessWidget {
  const HelpFaqScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Help & FAQ')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(22),
          children: [
            Text('Help & trust', style: AppTextStyles.h1),
            const SizedBox(height: 6),
            Text(
              'Answers, privacy and how we keep WendMe safe.',
              style: AppTextStyles.muted.copyWith(fontSize: 12),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.signalTint,
                border: Border.all(color: const Color(0xFFCDEEDE)),
                borderRadius: BorderRadius.circular(AppRadii.md),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.verified_outlined,
                    color: AppColors.signalDeep,
                    size: 26,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Verified-only community',
                          style: AppTextStyles.body.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Every member is confirmed against a company email domain.',
                          style: AppTextStyles.muted.copyWith(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const FaqTile(
              question: 'Who can see my rides?',
              answer:
                  'Only verified colleagues from your organisation. Your home address is never shown — only the agreed pickup point.',
            ),
            const FaqTile(
              question: 'How is the closest driver chosen?',
              answer:
                  'We compare each active driver’s route, your walking distance to a pickup point, and the timing fit — then suggest the lowest combined effort match.',
            ),
            const FaqTile(
              question: 'Can I be both a driver and passenger?',
              answer:
                  'Yes. Toggle driving mode in your profile any time — most members switch depending on the day.',
            ),
            const FaqTile(
              question: 'What data do you store?',
              answer:
                  'Your work email (for verification), trip history, and ratings. Live location is shared only during an active ride and deleted afterwards.',
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => context.push(AppRoutes.privacySecurity),
                    child: const Text('Privacy policy'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {},
                    child: const Text('Contact support'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
