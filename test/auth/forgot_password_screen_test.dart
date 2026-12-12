import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trego/auth/forgot_password_screen.dart';

import '../helpers/test_app.dart';

void main() {
  initTestEnv();

  Future<List<String>> pumpScreen(
    WidgetTester tester, {
    String? initialEmail,
    Future<void> Function(String email)? onSend,
  }) async {
    final sent = <String>[];
    await tester.pumpWidget(testApp(ForgotPasswordScreen(
      initialEmail: initialEmail,
      sendReset: (email) async {
        sent.add(email);
        if (onSend != null) await onSend(email);
      },
    )));
    await tester.pump();
    return sent;
  }

  testWidgets('prefills the email from sign-in', (tester) async {
    await pumpScreen(tester, initialEmail: '  ada@example.com ');
    expect(find.text('ada@example.com'), findsOneWidget);
  });

  testWidgets('blank or invalid email shows an error and sends nothing', (tester) async {
    final sent = await pumpScreen(tester);
    await tester.tap(find.text('Send reset link'));
    await tester.pump();
    expect(find.text('Please enter your email'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'not-an-email');
    await tester.tap(find.text('Send reset link'));
    await tester.pump();
    expect(find.text('Please enter a valid email'), findsOneWidget);
    expect(sent, isEmpty);
  });

  testWidgets('sends a trimmed email and shows the confirmation', (tester) async {
    final sent = await pumpScreen(tester);
    await tester.enterText(find.byType(TextFormField), ' ada@example.com ');
    await tester.tap(find.text('Send reset link'));
    await tester.pumpAndSettle();
    expect(sent, ['ada@example.com']);
    expect(find.text('Check your email'), findsOneWidget);
    expect(find.textContaining('If an account exists for ada@example.com'), findsOneWidget);
  });

  testWidgets('unknown account looks the same as a send', (tester) async {
    await pumpScreen(tester,
        onSend: (_) => throw FirebaseAuthException(code: 'user-not-found'));
    await tester.enterText(find.byType(TextFormField), 'nobody@example.com');
    await tester.tap(find.text('Send reset link'));
    await tester.pumpAndSettle();
    expect(find.text('Check your email'), findsOneWidget);
  });

  testWidgets('rate limit and network errors stay on the form with a message', (tester) async {
    await pumpScreen(tester,
        onSend: (_) => throw FirebaseAuthException(code: 'too-many-requests'));
    await tester.enterText(find.byType(TextFormField), 'ada@example.com');
    await tester.tap(find.text('Send reset link'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Too many attempts'), findsOneWidget);
    expect(find.text('Check your email'), findsNothing);
  });

  testWidgets('"Use a different email" returns to the form', (tester) async {
    await pumpScreen(tester, initialEmail: 'ada@example.com');
    await tester.tap(find.text('Send reset link'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use a different email'));
    await tester.pumpAndSettle();
    expect(find.text('Send reset link'), findsOneWidget);
  });

  testWidgets('Back to sign in returns the email to the caller', (tester) async {
    String? result;
    await tester.pumpWidget(testApp(Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          result = await Navigator.push<String>(
            context,
            MaterialPageRoute(
              builder: (_) => ForgotPasswordScreen(
                initialEmail: 'ada@example.com',
                sendReset: (_) async {},
              ),
            ),
          );
        },
        child: const Text('open'),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send reset link'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back to sign in'));
    await tester.pumpAndSettle();
    expect(result, 'ada@example.com');
  });

  for (final width in [320.0, 1280.0]) {
    testWidgets('lays out without overflow at ${width.toInt()}px, large text', (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpScreen(tester, initialEmail: 'ada@example.com');
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Send reset link'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
