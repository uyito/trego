import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trego/screens/appearance_settings_screen.dart';
import 'package:trego/shared/theme/appearance_controller.dart';
import 'package:trego/shared/theme/trego_theme.dart';

void main() {
  testWidgets('screen readers hear which appearance is chosen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final handle = tester.ensureSemantics();
    final controller = AppearanceController();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: controller,
        child: MaterialApp(
          theme: TregoTheme.light(),
          home: const AppearanceSettingsScreen(),
        ),
      ),
    );

    SemanticsNode nodeFor(String title) =>
        tester.getSemantics(find.text(title));

    expect(nodeFor('System'), containsSemantics(isSelected: true, isButton: true));
    expect(nodeFor('Dark'), containsSemantics(isSelected: false));

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    expect(controller.mode, ThemeMode.dark);
    expect(nodeFor('Dark'), containsSemantics(isSelected: true, isButton: true));
    expect(nodeFor('System'), containsSemantics(isSelected: false));
    handle.dispose();
  });
}
