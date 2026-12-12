import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trego/auth/forgot_password_screen.dart';
import 'package:trego/auth/login_screen.dart';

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
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
      expect(find.text('ada@example.com'), findsOneWidget);
    } finally {
      FlutterError.onError = previousOnError;
    }
    for (final e in captured) {
      expect(e.toString().contains('No Firebase App'), isTrue, reason: '$e');
    }
  });
}
