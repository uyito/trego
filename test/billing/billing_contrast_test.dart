import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trego/shared/theme/trego_tokens.dart';

/// WCAG 2.1 contrast ratio.
double contrast(Color a, Color b) {
  double lum(Color c) {
    double ch(double v) => v <= 0.03928
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  final l1 = lum(a), l2 = lum(b);
  return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
}

void main() {
  // The text/background pairs the plan, club and paywall screens use.
  for (final (name, t) in const [
    ('light', TregoTokens.light),
    ('dark', TregoTokens.dark)
  ]) {
    test('billing text meets WCAG AA 4.5:1 ($name)', () {
      for (final bg in [t.surface, t.canvas]) {
        expect(contrast(t.ink, bg), greaterThanOrEqualTo(4.5));
        expect(contrast(t.inkMuted, bg), greaterThanOrEqualTo(4.5));
      }
      // The join code box: ink only.
      expect(contrast(t.ink, t.surfaceSunken), greaterThanOrEqualTo(4.5));
      expect(contrast(t.onBrand, t.brand), greaterThanOrEqualTo(4.5));
      // Outlined (secondary) button label: brand red where it is readable,
      // otherwise ink, as TregoButton picks.
      final secondaryFg = contrast(t.brand, t.surface) >= 4.5 &&
              contrast(t.brand, t.canvas) >= 4.5
          ? t.brand
          : t.ink;
      for (final bg in [t.surface, t.canvas]) {
        expect(contrast(secondaryFg, bg), greaterThanOrEqualTo(4.5),
            reason: 'secondary button on $bg');
      }
      expect(contrast(t.onDanger, t.danger), greaterThanOrEqualTo(3.0),
          reason: 'large bold button text');
    });
  }
}
