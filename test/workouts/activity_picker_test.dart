import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trego/widgets/core/trego_app_bar.dart';
import 'package:trego/workouts/activity/activity_picker_screen.dart';

import '../helpers/test_app.dart';

void main() {
  initTestEnv();

  testWidgets('picker lists categories and activities', (tester) async {
    await tester.pumpWidget(testApp(const ActivityPickerScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Running'), findsOneWidget);
    expect(find.text('Soccer'), findsOneWidget);
    expect(find.text('Weight Training'), findsOneWidget);
  });

  testWidgets('standalone picker shows its own app bar', (tester) async {
    await tester.pumpWidget(testApp(const ActivityPickerScreen()));
    await tester.pumpAndSettle();
    expect(find.byType(TregoAppBar), findsOneWidget);
    expect(find.text('Log Activity'), findsOneWidget);
  });

  testWidgets('search narrows the list and shows an empty message',
      (tester) async {
    await tester.pumpWidget(testApp(const ActivityPickerScreen()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('activity-search')), 'weight');
    await tester.pump();
    expect(find.text('Weight Training'), findsOneWidget);
    expect(find.text('Running'), findsNothing);
    expect(find.text('CARDIO'), findsNothing);

    await tester.enterText(find.byKey(const Key('activity-search')), 'zzz');
    await tester.pump();
    expect(find.byKey(const Key('activity-search-empty')), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump();
    expect(find.text('Running'), findsOneWidget);
  });
}
