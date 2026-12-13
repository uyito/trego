import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trego/shared/theme/trego_tokens.dart';
import 'package:trego/widgets/core/trego_tab_bar.dart';

import '../../helpers/test_app.dart';

/// WCAG 2.x contrast ratio. Flutter's textContrastGuideline uses a looser
/// large-text rule, so hub tab labels are also checked against 4.5:1 here.
double _contrast(Color fg, Color bg) {
  final a = Color.alphaBlend(fg, bg).computeLuminance();
  final b = bg.computeLuminance();
  final hi = a > b ? a : b, lo = a > b ? b : a;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  initTestEnv();

  for (final (name, t) in [
    ('dark', TregoTokens.dark),
    ('light', TregoTokens.light)
  ]) {
    test('tab labels meet WCAG AA 4.5:1 on the header ($name)', () {
      expect(_contrast(t.ink, t.surfaceSunken), greaterThanOrEqualTo(4.5));
      expect(_contrast(t.ink.withValues(alpha: 0.7), t.surfaceSunken),
          greaterThanOrEqualTo(4.5));
    });
    test('See all link text meets WCAG AA on the canvas ($name)', () {
      expect(_contrast(t.ink, t.canvas), greaterThanOrEqualTo(4.5));
    });
  }

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('labels stay whole on a 360dp phone at ${scale}x text',
        (tester) async {
      tester.view.physicalSize = const Size(360 * 3, 800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      const labels = ['AI Coach', 'Achievements', 'Insights'];
      await tester.pumpWidget(testApp(MediaQuery(
        data: MediaQueryData(
            size: const Size(360, 800),
            textScaler: TextScaler.linear(scale)),
        child: const DefaultTabController(
          length: 3,
          child: Scaffold(
            appBar: TregoTabBar(labels: labels),
            body: SizedBox(),
          ),
        ),
      )));
      for (final label in labels) {
        final text = tester.renderObject<RenderParagraph>(find.text(label));
        expect(text.didExceedMaxLines, isFalse, reason: label);
        final full = text.getMaxIntrinsicWidth(double.infinity);
        expect(text.size.width, greaterThanOrEqualTo(full - 0.5),
            reason: '$label is cut off');
        final tab = tester.getSize(
            find.ancestor(of: find.text(label), matching: find.byType(Tab)));
        expect(text.size.width, lessThanOrEqualTo(tab.width), reason: label);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
