import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wendme/main.dart';

void main() {
  testWidgets(
    'App boots to the splash screen',
    skip: true, // SplashScreen now reads SessionNotifier, which calls
    // SupabaseAuthRepository — needs Supabase.initialize() or a test double,
    // neither of which exist yet. Deferred to the dedicated testing phase
    // (docs/build-plan.md Phase 8) rather than improvised here.
    (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: WendmeApp()));
    await tester.pump();

    expect(find.text('WendMe'), findsOneWidget);

    // Drain the fake repository's simulated network delays (splash's session
    // check, then sign-in's org lookup) before the test ends.
    await tester.pumpAndSettle();

    expect(find.text('Use your work email'), findsOneWidget);
  });
}
