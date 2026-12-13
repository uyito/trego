import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trego/shared/notification_settings_screen.dart';
import 'package:trego/shared/theme/context_tokens.dart';
import '../helpers/test_app.dart';

void main() {
  initTestEnv();

  setUp(() => SharedPreferences.setMockInitialValues({'notifications_social': false}));

  testWidgets('matches the other settings screens: one title, brand switches', (tester) async {
    await tester.pumpWidget(testApp(const NotificationSettingsScreen(), mode: ThemeMode.light));
    await tester.pumpAndSettle();

    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Notification Settings'), findsNothing);
    expect(find.text('Stay Connected'), findsNothing);
    expect(find.byType(Switch), findsNWidgets(5));

    final context = tester.element(find.byType(NotificationSettingsScreen));
    final brand = context.tokens.brand;
    for (final s in tester.widgetList<Switch>(find.byType(Switch))) {
      expect(s.activeTrackColor, brand);
    }
  });

  testWidgets('turning a switch on saves it without a pop-up message', (tester) async {
    await tester.pumpWidget(testApp(const NotificationSettingsScreen(), mode: ThemeMode.light));
    await tester.pumpAndSettle();

    final social = find.widgetWithText(SwitchListTile, 'Social Notifications');
    expect(tester.widget<SwitchListTile>(social).value, isFalse);

    await tester.tap(social);
    await tester.pumpAndSettle();

    expect(tester.widget<SwitchListTile>(social).value, isTrue);
    expect(find.byType(SnackBar), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('notifications_social'), isTrue);
  });
}
