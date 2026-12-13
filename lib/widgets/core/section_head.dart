import 'package:flutter/material.dart';
import '../../shared/theme/context_tokens.dart';
import '../../shared/theme/trego_tokens.dart';

class SectionHead extends StatelessWidget {
  final String label;
  final String? trailingLabel;
  final VoidCallback? onTrailingTap;

  const SectionHead({
    super.key,
    required this.label,
    this.trailingLabel,
    this.onTrailingTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    // Each part is its own semantics node, so a screen reader hears the
    // heading and the link separately and neither merges into the card below.
    final title = Semantics(
      container: true,
      header: true,
      child: Text(
        label.toUpperCase(),
        style: context.typo.label.copyWith(color: tokens.inkMuted),
      ),
    );
    if (trailingLabel == null) {
      // Same 48dp row as a head with a link, so sections space evenly.
      return Padding(
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, 0),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(children: [Expanded(child: title)]),
        ),
      );
    }
    // With a link, the row is 48dp tall so the link meets the Material
    // tap-target minimum. The link text is ink (brand red is about 3:1 on the
    // dark canvas, under WCAG AA) and a chevron icon replaces the arrow
    // character, which some fonts render as a box.
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.sm, 0),
      child: Row(
        children: [
          Expanded(child: title),
          Semantics(
            container: true,
            button: true,
            enabled: onTrailingTap != null,
            // "See all" alone is ambiguous when a screen has several.
            label: '$trailingLabel, $label',
            excludeSemantics: true,
            onTap: onTrailingTap,
            child: InkWell(
              onTap: onTrailingTap,
              borderRadius: BorderRadius.circular(Radii.button),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
                child: Padding(
                  padding: const EdgeInsets.only(left: Space.sm),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        trailingLabel!,
                        style: context.typo.bodySmall.copyWith(
                          color: tokens.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      ExcludeSemantics(
                        child: Icon(Icons.chevron_right,
                            size: 20, color: tokens.brandText),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
