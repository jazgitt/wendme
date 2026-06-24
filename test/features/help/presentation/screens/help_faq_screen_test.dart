import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wendme/features/help/presentation/screens/help_faq_screen.dart';

void main() {
  testWidgets('HelpFaqScreen renders title, verified-community card and FAQ entries', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: HelpFaqScreen()),
    );

    expect(find.text('Help & trust'), findsOneWidget);
    expect(
      find.text('Answers, privacy and how we keep WendMe safe.'),
      findsOneWidget,
    );
    expect(find.text('Verified-only community'), findsOneWidget);

    expect(find.text('Who can see my rides?'), findsOneWidget);
    expect(find.text('How is the closest driver chosen?'), findsOneWidget);
    expect(find.text('Can I be both a driver and passenger?'), findsOneWidget);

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
  });
}
