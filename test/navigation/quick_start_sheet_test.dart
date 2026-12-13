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
}
