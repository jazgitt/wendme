import 'package:flutter/material.dart';

import '../../../../core/theme/app_text_styles.dart';

/// Placeholder destination for flows not yet built (e.g. Offer/Find a ride).
class ComingSoonScreen extends StatelessWidget {
  const ComingSoonScreen({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Text('$title is coming soon.', style: AppTextStyles.muted),
      ),
    );
  }
}
