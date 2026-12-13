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
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.md, 0),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label.toUpperCase(),
                style: context.typo.label.copyWith(color: tokens.inkMuted),
              ),
            ),
            if (trailingLabel != null)
              // 48dp tall tap area (Material minimum). A chevron icon instead
              // of an arrow character, which some fonts render as a box.
              InkWell(
                onTap: onTrailingTap,
                borderRadius: BorderRadius.circular(Radii.button),
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(minHeight: 48, minWidth: 48),
                  child: Padding(
                    padding: const EdgeInsets.only(left: Space.sm),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          trailingLabel!,
                          style: context.typo.label.copyWith(
                            color: tokens.brand,
                            letterSpacing: 0,
                          ),
                        ),
                        ExcludeSemantics(
                          child: Icon(Icons.chevron_right,
                              size: 18, color: tokens.brand),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
