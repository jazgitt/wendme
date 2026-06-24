import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wendme/features/help/presentation/screens/privacy_security_screen.dart';

void main() {
  testWidgets(
    'PrivacySecurityScreen renders app bar title, verified-community card and privacy FAQ entries',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: PrivacySecurityScreen()),
      );

      expect(find.text('Privacy & security'), findsOneWidget);
      expect(find.text('Verified-only community'), findsOneWidget);

      expect(find.text('Who can see my rides?'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('What data do you store?'),
        200,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text('What data do you store?'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Privacy policy'),
        200,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text('Privacy policy'), findsOneWidget);
      expect(find.text('Contact support'), findsOneWidget);
    },
  );
}
