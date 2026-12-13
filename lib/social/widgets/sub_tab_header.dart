import 'package:flutter/material.dart';
import '../../shared/theme/context_tokens.dart';
import '../../widgets/core/trego_tab_bar.dart';

/// Header for a screen shown inside the Social tabs: its own sub-tabs and
/// one action, with no second title (the Social header already names it).
class SubTabHeader extends StatelessWidget implements PreferredSizeWidget {
  final TabController controller;
  final List<String> labels;
  final IconData actionIcon;
  final String actionLabel;
  final VoidCallback onAction;

  const SubTabHeader({
    super.key,
    required this.controller,
    required this.labels,
    required this.actionIcon,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kTextTabBarHeight);

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: tokens.surfaceSunken,
      child: Row(
        children: [
          Expanded(child: TregoTabBar(controller: controller, labels: labels)),
          IconButton(
            icon: Icon(actionIcon, color: tokens.ink),
            tooltip: actionLabel,
            onPressed: onAction,
          ),
        ],
      ),
    );
  }
}
