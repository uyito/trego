import 'package:flutter/material.dart';
import '../../shared/theme/context_tokens.dart';
import '../../shared/theme/trego_tokens.dart';

enum TregoButtonVariant { primary, secondary, ghost, destructive }

enum TregoButtonSize { md, lg }

class TregoButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final TregoButtonVariant variant;
  final TregoButtonSize size;
  final bool loading;
  final bool fullWidth;
  final IconData? leadingIcon;

  const TregoButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = TregoButtonVariant.primary,
    this.size = TregoButtonSize.md,
    this.loading = false,
    this.fullWidth = false,
    this.leadingIcon,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final enabled = onPressed != null && !loading;
    final height = size == TregoButtonSize.lg ? 52.0 : 44.0;
    final colors = _colors(tokens);
    final opacity = enabled ? 1.0 : 0.5;

    final content = loading
        ? SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: colors.fg,
              // Keeps the button's name for screen readers while it works.
              semanticsLabel: label,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (leadingIcon != null) ...[
                Icon(leadingIcon, size: 16, color: colors.fg),
                const SizedBox(width: 6),
              ],
              // Flexible so long labels at large text sizes wrap instead
              // of overflowing; the button grows to fit.
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: context.typo.button.copyWith(color: colors.fg),
                ),
              ),
            ],
          );

    // Its own button node, so screen readers announce it as a button and
    // never merge it into a heading or card around it.
    final child = Semantics(
      container: true,
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: opacity,
        child: Material(
          color: colors.bg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.button),
            side: colors.border != null
                ? BorderSide(color: colors.border!, width: 1.5)
                : BorderSide.none,
          ),
          child: InkWell(
            onTap: enabled ? onPressed : null,
            borderRadius: BorderRadius.circular(Radii.button),
            child: Container(
              constraints: BoxConstraints(minHeight: height),
              padding: const EdgeInsets.symmetric(
                  horizontal: Space.xl, vertical: Space.sm),
              // Fills the width it is given, as before, and grows taller
              // than [height] only when the label wraps.
              child: Center(heightFactor: 1, child: content),
            ),
          ),
        ),
      ),
    );

    return fullWidth ? SizedBox(width: double.infinity, child: child) : child;
  }

  _ButtonColors _colors(TregoTokens t) {
    switch (variant) {
      case TregoButtonVariant.primary:
        return _ButtonColors(bg: t.brand, fg: t.onBrand, border: null);
      case TregoButtonVariant.secondary:
        // Brand red text is too faint on the dark theme's backgrounds
        // (under WCAG AA's 4.5:1), so there the label uses ink and the
        // red border carries the brand.
        final readable = _contrast(t.brand, t.surface) >= 4.5 &&
            _contrast(t.brand, t.canvas) >= 4.5;
        final fg = readable ? t.brand : t.ink;
        return _ButtonColors(bg: Colors.transparent, fg: fg, border: t.brand);
      case TregoButtonVariant.ghost:
        return _ButtonColors(bg: Colors.transparent, fg: t.ink, border: null);
      case TregoButtonVariant.destructive:
        return _ButtonColors(bg: t.danger, fg: t.onDanger, border: null);
    }
  }
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

class _ButtonColors {
  final Color bg;
  final Color fg;
  final Color? border;
  _ButtonColors({required this.bg, required this.fg, this.border});
}
