import 'package:flutter/material.dart';
import '../../shared/theme/context_tokens.dart';
import '../../shared/theme/trego_tokens.dart';

/// Text tabs under a [TregoAppBar], shared by the Workouts, For You and
/// Nutrition hubs so they look the same.
///
/// Labels use ink (not brand red, which is about 3:1 on the dark header and
/// fails WCAG AA for text); the selected tab is marked by full-strength ink
/// and the brand-red indicator. Tight label padding keeps three labels
/// whole on a 360dp phone.
class TregoTabBar extends StatelessWidget implements PreferredSizeWidget {
  final List<String> labels;
  final TabController? controller;

  const TregoTabBar({super.key, required this.labels, this.controller});

  @override
  Size get preferredSize => const Size.fromHeight(kTextTabBarHeight);

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final style = context.typo.button;
    const padding = EdgeInsets.symmetric(horizontal: Space.sm);
    return LayoutBuilder(builder: (context, constraints) {
      // Fixed tabs split the width evenly. When a label would not fit its
      // share (narrow phone, or large text), let the bar scroll instead so
      // no label is cut off.
      final scaler = MediaQuery.textScalerOf(context);
      final share = constraints.maxWidth / labels.length;
      final fits = labels.every((l) {
        final painter = TextPainter(
          text: TextSpan(text: l, style: style),
          textDirection: Directionality.of(context),
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        final w = painter.width + padding.horizontal;
        painter.dispose();
        return w <= share;
      });
      return TabBar(
        controller: controller,
        isScrollable: !fits,
        tabAlignment: fits ? TabAlignment.fill : TabAlignment.start,
        labelColor: tokens.ink,
        unselectedLabelColor: tokens.ink.withValues(alpha: 0.7),
        indicatorColor: tokens.brand,
        labelStyle: style,
        unselectedLabelStyle: style,
        labelPadding: padding,
        dividerColor: tokens.border,
        tabs: [for (final l in labels) Tab(text: l)],
      );
    });
  }
}
