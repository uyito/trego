import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trego/navigation/quick_start_sheet.dart';

import '../helpers/test_app.dart';

void main() {
  initTestEnv();

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgets('quick-start sheet meets a11y guidelines ($mode)',
        (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
          testApp(const Scaffold(body: QuickStartSheet()), mode: mode));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  }

  testWidgets('each option returns its choice', (tester) async {
    QuickStartChoice? picked;
    await tester.pumpWidget(testApp(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async {
            picked = await showModalBottomSheet<QuickStartChoice>(
              context: context,
              builder: (_) => const QuickStartSheet(),
            );
          },
          child: const Text('open'),
        ),
      ),
    )));
    for (final entry in {
      'quick-start-run': QuickStartChoice.recordRun,
      'quick-start-log': QuickStartChoice.logWorkout,
      'quick-start-plans': QuickStartChoice.plans,
    }.entries) {
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key(entry.key)));
      await tester.pumpAndSettle();
      expect(picked, entry.value);
    }
  });

  for (final (size, scale) in [
    (const Size(320, 568), 1.0),
    (const Size(320, 568), 2.0),
    (const Size(375, 667), 1.3),
    (const Size(640, 360), 1.0),
    (const Size(844, 390), 1.3),
  ]) {
    testWidgets(
        'open sheet fits ${size.width}x${size.height} at ${scale}x text',
        (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
        child: testApp(Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showQuickStartSheet(context),
              child: const Text('open'),
            ),
          ),
        )),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
          find.byKey(const Key('quick-start-cancel')), 100,
          scrollable: find.descendant(
              of: find.byType(QuickStartSheet),
              matching: find.byType(Scrollable)));
      await tester.tap(find.byKey(const Key('quick-start-cancel')));
      await tester.pumpAndSettle();
      expect(find.byType(QuickStartSheet), findsNothing);
    });
  }

  testWidgets('a double tap opens only one sheet', (tester) async {
    await tester.pumpWidget(testApp(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => showQuickStartSheet(context),
          child: const Text('open'),
        ),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.tap(find.text('open'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(QuickStartSheet), findsOneWidget);
    await tester.tap(find.byKey(const Key('quick-start-cancel')));
    await tester.pumpAndSettle();
    expect(find.byType(QuickStartSheet), findsNothing);
  });
}
