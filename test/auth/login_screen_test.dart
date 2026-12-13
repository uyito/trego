import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trego/auth/forgot_password_screen.dart';
import 'package:trego/auth/login_screen.dart';
import 'package:trego/auth/register_screen.dart';

import '../helpers/test_app.dart';

void main() {
  initTestEnv();

  testWidgets('LoginScreen builds and shows key fields', (tester) async {
    // LoginScreen constructs AuthService(), which touches
    // FirebaseAuth.instance — Firebase isn't initialized in this test host.
    // Swallow the expected "No Firebase App" build error the same way
    // test/recipes/recipe_screen_test.dart does.
    final captured = <Object>[];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) => captured.add(details.exception);

    try {
      await tester.pumpWidget(testApp(const LoginScreen()));
      await tester.pump();

      expect(find.text('Welcome Back'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Email'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Password'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);
      expect(find.text('Sign Up'), findsOneWidget);
    } finally {
      FlutterError.onError = previousOnError;
    }

    for (final e in captured) {
      final msg = e.toString();
      expect(
        msg.contains('No Firebase App'),
        isTrue,
        reason: 'Unexpected exception during LoginScreen test: $e',
      );
    }
  });

  testWidgets('Forgot password opens the reset screen with the typed email', (tester) async {
    final captured = <Object>[];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) => captured.add(details.exception);
    try {
      await tester.pumpWidget(testApp(LoginScreen(sendPasswordReset: (_) async {})));
      await tester.pump();
      await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'ada@example.com');
      await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'secret123');
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
      expect(
        find.descendant(of: find.byType(ForgotPasswordScreen), matching: find.text('ada@example.com')),
        findsOneWidget,
      );

      // Change the email on the reset screen; coming back fills it in on sign-in.
      await tester.enterText(
        find.descendant(of: find.byType(ForgotPasswordScreen), matching: find.byType(TextFormField)),
        'grace@example.com',
      );
      await tester.tap(find.text('Send reset link'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Back to sign in'));
      await tester.pumpAndSettle();
      expect(find.byType(ForgotPasswordScreen), findsNothing);
      final fields = tester.widgetList<TextFormField>(find.byType(TextFormField)).toList();
      expect(fields[0].controller!.text, 'grace@example.com');
      expect(fields[1].controller!.text, isEmpty);
    } finally {
      FlutterError.onError = previousOnError;
    }
    for (final e in captured) {
      expect(e.toString().contains('No Firebase App'), isTrue, reason: '$e');
    }
  });

  /// Runs [body] while swallowing the expected "No Firebase App" errors.
  Future<void> withoutFirebase(Future<void> Function() body) async {
    final captured = <Object>[];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) => captured.add(details.exception);
    try {
      await body();
    } finally {
      FlutterError.onError = previousOnError;
    }
    for (final e in captured) {
      expect(e.toString().contains('No Firebase App'), isTrue, reason: '$e');
    }
  }

  testWidgets('password eye buttons have spoken labels that follow the state', (tester) async {
    await withoutFirebase(() async {
      await tester.pumpWidget(testApp(const LoginScreen()));
      await tester.pump();
      expect(find.byTooltip('Show password'), findsOneWidget);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(find.byTooltip('Hide password'), findsOneWidget);

      await tester.pumpWidget(testApp(const RegisterScreen()));
      await tester.pump();
      expect(find.byTooltip('Show password'), findsOneWidget);
      expect(find.byTooltip('Show confirmed password'), findsOneWidget);
    });
  });

  testWidgets('pushed sign in has Back; switching to sign up and back keeps one auth screen', (tester) async {
    await withoutFirebase(() async {
      // The root screen shows no Back.
      await tester.pumpWidget(testApp(const LoginScreen()));
      await tester.pump();
      expect(find.byType(BackButton), findsNothing);

      await tester.pumpWidget(testApp(Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const LoginScreen())),
            child: const Text('Welcome'),
          ),
        ),
      )));
      await tester.tap(find.text('Welcome'));
      await tester.pumpAndSettle();
      expect(find.byType(BackButton), findsOneWidget);

      await tester.ensureVisible(find.text('Sign Up'));
      await tester.tap(find.text('Sign Up'));
      await tester.pumpAndSettle();
      expect(find.byType(RegisterScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
      await tester.ensureVisible(find.text('Sign In').last);
      await tester.tap(find.text('Sign In').last);
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(RegisterScreen), findsNothing);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Welcome'), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
    });
  });
}
