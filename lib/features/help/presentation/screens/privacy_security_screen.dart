import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../widgets/faq_tile.dart';

/// Static Privacy & Security screen. The prototype
/// (docs/prototype/wendme-prototype.html) has a single combined "Help &
/// trust" screen (`data-id="help"`) that the Profile menu links to from both
/// a "Help & FAQ" row and a "Privacy & security" row. This screen surfaces
/// the privacy/security-specific copy from that same screen verbatim
/// (verified-only community card, the "Who can see my rides?" and "What
/// data do you store?" FAQ entries, and the Privacy policy action) so the
/// two menu entries lead somewhere distinct rather than duplicating the
/// full FAQ list.
class PrivacySecurityScreen extends StatelessWidget {
  const PrivacySecurityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy & security')),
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
              question: 'What data do you store?',
              answer:
                  'Your work email (for verification), trip history, and ratings. Live location is shared only during an active ride and deleted afterwards.',
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {},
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
