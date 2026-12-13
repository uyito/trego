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
    return TabBar(
      controller: controller,
      labelColor: tokens.ink,
      unselectedLabelColor: tokens.ink.withValues(alpha: 0.7),
      indicatorColor: tokens.brand,
      labelStyle: style,
      unselectedLabelStyle: style,
      labelPadding: const EdgeInsets.symmetric(horizontal: Space.sm),
      dividerColor: tokens.border,
      tabs: [for (final l in labels) Tab(text: l)],
    );
  }
}
