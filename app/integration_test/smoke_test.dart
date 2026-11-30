import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:park_n_charge/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Configured Android app starts and opens account flows in both themes',
    (tester) async {
      const url = String.fromEnvironment('SUPABASE_URL');
      const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
      expect(
        url,
        isNotEmpty,
        reason: 'Use the staging Supabase build configuration.',
      );
      expect(key, isNotEmpty);
      await app.main();
      await tester.pumpAndSettle();
      expect(find.byType(app.ParkNCharge), findsOneWidget);
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Email'), findsOneWidget);

      final controller = tester
          .widget<app.ParkNCharge>(find.byType(app.ParkNCharge))
          .controller;
      for (final mode in ['light', 'dark']) {
        await controller.selectTheme(mode);
        await tester.pumpAndSettle();
        expect(
          Theme.of(tester.element(find.text('Welcome back'))).brightness,
          mode == 'dark' ? Brightness.dark : Brightness.light,
        );
        await tester.ensureVisible(find.text('Sign in'));
        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();
        expect(find.text('Enter a valid email.'), findsOneWidget);
        expect(find.text('Enter your password.'), findsOneWidget);

        await tester.ensureVisible(find.text('Create an account'));
        await tester.tap(find.text('Create an account'));
        await tester.pumpAndSettle();
        expect(find.text('Create your account'), findsOneWidget);
        expect(find.text('Your name'), findsOneWidget);
        expect(find.text('At least 12 characters'), findsOneWidget);
        expect(find.text('Enter your password.'), findsNothing);
        expect(find.text('Enter a valid email.'), findsNothing);
        expect(
          Theme.of(tester.element(find.text('Create your account'))).brightness,
          mode == 'dark' ? Brightness.dark : Brightness.light,
        );

        await tester.ensureVisible(find.text('Forgot password?'));
        await tester.tap(find.text('Forgot password?'));
        await tester.pumpAndSettle();
        expect(find.text('Reset your password'), findsOneWidget);
        expect(find.text('Send reset link'), findsOneWidget);
        expect(find.text('Password'), findsNothing);
        expect(
          Theme.of(tester.element(find.text('Reset your password'))).brightness,
          mode == 'dark' ? Brightness.dark : Brightness.light,
        );
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Return to sign in'));
        await tester.tap(find.text('Return to sign in'));
        await tester.pumpAndSettle();
        expect(find.text('Welcome back'), findsOneWidget);
        expect(find.text('Enter a valid email.'), findsNothing);
        expect(tester.takeException(), isNull);
      }
      await controller.selectTheme('light');
    },
  );
}
