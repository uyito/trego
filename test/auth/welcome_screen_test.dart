import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trego/auth/welcome_screen.dart';

import '../helpers/test_app.dart';

void main() {
  initTestEnv();

  Widget build({VoidCallback? onGetStarted, VoidCallback? onSignIn,
          ThemeMode mode = ThemeMode.dark}) =>
      testApp(
        WelcomeScreen(
          onGetStarted: onGetStarted ?? () {},
          onSignIn: onSignIn ?? () {},
        ),
        mode: mode,
      );

  testWidgets('says what Trego does and offers both actions', (tester) async {
    await tester.pumpWidget(build());
    expect(find.text('Trego'), findsOneWidget);
    expect(find.text('Log any workout'), findsOneWidget);
    expect(find.text('Train with your club'), findsOneWidget);
    expect(find.text('Get coached'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);
    expect(find.text('I already have an account'), findsOneWidget);
  });

  testWidgets('Get started and Sign in call their handlers', (tester) async {
    var started = 0, signedIn = 0;
    await tester.pumpWidget(build(
      onGetStarted: () => started++,
      onSignIn: () => signedIn++,
    ));
    await tester.tap(find.byKey(const Key('welcome-get-started')));
    await tester.tap(find.byKey(const Key('welcome-sign-in')));
    expect(started, 1);
    expect(signedIn, 1);
  });

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgets('meets tap-target, label and contrast guidelines ($mode)',
        (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(build(mode: mode));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  }

  testWidgets('fits a small phone with large text without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 568 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(
          size: Size(320, 568), textScaler: TextScaler.linear(1.5)),
      child: build(),
    ));
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
        find.byKey(const Key('welcome-sign-in')), 100,
        scrollable: find.byType(Scrollable).first);
    expect(find.byKey(const Key('welcome-sign-in')), findsOneWidget);
  });
}
