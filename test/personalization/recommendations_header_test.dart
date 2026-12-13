import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trego/personalization/screens/enhanced_recommendations_screen.dart';

import '../helpers/test_app.dart';

void main() {
  initTestEnv();

  Future<int> pumpHeader(WidgetTester tester,
      {required double width, double textScale = 1}) async {
    var taps = 0;
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testApp(Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: RecommendationsHeader(
            onAskCoach: () => taps++,
            refresh: IconButton(
                tooltip: 'Refresh recommendations',
                icon: const Icon(Icons.refresh),
                onPressed: () {}),
          ),
        ),
      ),
    )));
    await tester.pumpAndSettle();
    return taps;
  }

  testWidgets('wide header shows the labelled Ask coach button',
      (tester) async {
    await pumpHeader(tester, width: 800);
    expect(find.byKey(const ValueKey('ask-coach-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('ask-coach-icon')), findsNothing);
    expect(find.text('Ask coach'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow header shows the icon with a tooltip', (tester) async {
    await pumpHeader(tester, width: 360);
    expect(find.byKey(const ValueKey('ask-coach-icon')), findsOneWidget);
    expect(find.byTooltip('Ask coach'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('large text on a wide screen falls back to the icon',
      (tester) async {
    await pumpHeader(tester, width: 800, textScale: 2);
    expect(find.byKey(const ValueKey('ask-coach-icon')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('both forms open the coach', (tester) async {
    var taps = 0;
    for (final width in [800.0, 360.0]) {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(testApp(Scaffold(
        body: RecommendationsHeader(
            onAskCoach: () => taps++, refresh: const SizedBox()),
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.byWidgetPredicate((w) =>
          w.key == const ValueKey('ask-coach-button') ||
          w.key == const ValueKey('ask-coach-icon')));
      await tester.pump();
    }
    tester.view.reset();
    expect(taps, 2);
  });
}
