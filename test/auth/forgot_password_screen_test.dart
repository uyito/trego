import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trego/auth/auth_form.dart';
import 'package:trego/auth/forgot_password_screen.dart';
import 'package:trego/widgets/core/trego_button.dart';

import '../helpers/test_app.dart';

void main() {
  initTestEnv();

  Finder inScreen(Finder f) => find.descendant(of: find.byType(ForgotPasswordScreen), matching: f);

  Future<List<String>> pumpScreen(
    WidgetTester tester, {
    String? initialEmail,
    Future<void> Function(String email)? onSend,
    ThemeMode mode = ThemeMode.dark,
  }) async {
    final sent = <String>[];
    await tester.pumpWidget(testApp(
      ForgotPasswordScreen(
        initialEmail: initialEmail,
        sendReset: (email) async {
          sent.add(email);
          if (onSend != null) await onSend(email);
        },
      ),
      mode: mode,
    ));
    await tester.pump();
    return sent;
  }

  testWidgets('prefills the email from sign-in', (tester) async {
    await pumpScreen(tester, initialEmail: '  ada@example.com ');
    expect(inScreen(find.text('ada@example.com')), findsOneWidget);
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
    await tester.enterText(find.byType(TextFormField), ' ada+run@example.museum ');
    await tester.tap(find.text('Send reset link'));
    await tester.pumpAndSettle();
    expect(sent, ['ada+run@example.museum']);
    expect(find.text('Check your email'), findsOneWidget);
    expect(find.textContaining('If an account exists for ada+run@example.museum'), findsOneWidget);
  });

  testWidgets('unknown account looks the same as a send', (tester) async {
    await pumpScreen(tester, onSend: (_) => throw FirebaseAuthException(code: 'user-not-found'));
    await tester.enterText(find.byType(TextFormField), 'nobody@example.com');
    await tester.tap(find.text('Send reset link'));
    await tester.pumpAndSettle();
    expect(find.text('Check your email'), findsOneWidget);
  });

  final errors = <String, Object>{
    'Too many attempts': FirebaseAuthException(code: 'too-many-requests'),
    'No connection': FirebaseAuthException(code: 'network-request-failed'),
    'doesn\'t look right': FirebaseAuthException(code: 'invalid-email'),
    'couldn\'t send the email': FirebaseAuthException(code: 'internal-error'),
    'couldn\'t send the email ': Exception('boom'),
  };
  errors.forEach((expected, error) {
    testWidgets('${error is FirebaseAuthException ? error.code : 'plain exception'} stays on the form',
        (tester) async {
      await pumpScreen(tester, initialEmail: 'ada@example.com', onSend: (_) => throw error);
      await tester.tap(find.text('Send reset link'));
      await tester.pumpAndSettle();
      expect(find.textContaining(expected.trim()), findsOneWidget);
      expect(find.text('Check your email'), findsNothing);
      expect(find.text('Send reset link'), findsOneWidget);
    });
  });

  testWidgets('double tap and keyboard Send while sending make one call', (tester) async {
    final gate = Completer<void>();
    final sent = await pumpScreen(tester, initialEmail: 'ada@example.com', onSend: (_) => gate.future);
    await tester.tap(find.text('Send reset link'));
    await tester.pump();
    await tester.tap(find.byType(TregoButton), warnIfMissed: false);
    await tester.showKeyboard(find.byType(TextFormField));
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(sent, hasLength(1));
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Check your email'), findsOneWidget);
  });

  testWidgets('leaving while the send is pending does not throw', (tester) async {
    final gate = Completer<void>();
    await tester.pumpWidget(testApp(Builder(
      builder: (context) => TextButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ForgotPasswordScreen(initialEmail: 'ada@example.com', sendReset: (_) => gate.future),
          ),
        ),
        child: const Text('open'),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send reset link'));
    await tester.pump();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    gate.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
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
              builder: (_) => ForgotPasswordScreen(initialEmail: 'ada@example.com', sendReset: (_) async {}),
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

  Future<void> expectGuidelines(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('form with a field error meets accessibility guidelines (${mode.name})', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, initialEmail: 'not-an-email', mode: mode);
      await tester.tap(find.text('Send reset link'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter a valid email'), findsOneWidget);
      await expectGuidelines(tester);
      expect(find.bySemanticsLabel('Reset password'), findsOneWidget);
      expect(tester.getSemantics(find.text('Reset password')).flagsCollection.isHeader, isTrue);
      handle.dispose();
    });

    testWidgets('form with a send error meets accessibility guidelines (${mode.name})', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, initialEmail: 'ada@example.com', mode: mode,
          onSend: (_) => throw FirebaseAuthException(code: 'too-many-requests'));
      await tester.tap(find.text('Send reset link'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Too many attempts'), findsOneWidget);
      await expectGuidelines(tester);
      handle.dispose();
    });

    testWidgets('confirmation meets accessibility guidelines (${mode.name})', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, initialEmail: 'ada@example.com', mode: mode);
      await tester.tap(find.text('Send reset link'));
      await tester.pumpAndSettle();
      expect(find.text('Check your email'), findsOneWidget);
      await expectGuidelines(tester);
      final header = tester.getSemantics(find.text('Check your email'));
      expect(header.flagsCollection.isHeader, isTrue);
      expect(header.label, 'Check your email');
      final body = tester.getSemantics(find.textContaining('If an account exists'));
      expect(body.flagsCollection.isLiveRegion, isTrue);
      expect(body.flagsCollection.isHeader, isFalse);
      handle.dispose();
    });
  }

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

  test('validateEmail accepts what Firebase does and rejects junk', () {
    expect(validateEmail('ada+run@example.museum'), isNull);
    expect(validateEmail(' ada@example.com '), isNull);
    expect(validateEmail(''), 'Please enter your email');
    expect(validateEmail('ada@'), 'Please enter a valid email');
    expect(validateEmail('ada example@x.com'), 'Please enter a valid email');
  });
}
