import 'package:flutter/material.dart';
import '../../shared/theme/context_tokens.dart';
import '../../shared/theme/trego_tokens.dart';

/// An inline text action ("Forgot password?", "Sign Up").
///
/// Uses brand red only where it reads at WCAG AA (4.5:1) on the canvas;
/// on the dark theme the red is too faint, so it falls back to ink with an
/// underline. Like [TregoButton]'s secondary variant, it checks both the
/// canvas and surface backgrounds.
/// The tap target is at least 48x48dp.
class TregoTextLink extends StatelessWidget {
  const TregoTextLink({super.key, required this.label, required this.onPressed, this.bold = false});

  final String label;
  final VoidCallback? onPressed;
  final bool bold;

  static Color colorFor(TregoTokens t) =>
      contrastRatio(t.brand, t.canvas) >= 4.5 && contrastRatio(t.brand, t.surface) >= 4.5
          ? t.brand
          : t.ink;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final color = colorFor(tokens);
    final underline = color != tokens.brand;
    final shown = onPressed == null ? tokens.inkMuted : color;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: color,
        minimumSize: const Size(48, 48),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      child: Text(
        label,
        style: context.typo.body.copyWith(
          color: shown,
          fontWeight: bold ? FontWeight.w600 : null,
          decoration: underline ? TextDecoration.underline : null,
          decorationColor: shown,
        ),
      ),
    );
  }
}

/// WCAG contrast ratio between two colors.
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}
