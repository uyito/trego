import 'package:flutter/material.dart';
import '../../shared/theme/context_tokens.dart';
import '../../shared/theme/trego_tokens.dart';

class TregoAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String? title;
  final String? greeting;
  final String? subtitle;
  final List<Widget>? trailing;

  /// Optional widget rendered beneath the header row (e.g. a [TabBar]).
  /// Its height is added to [preferredSize].
  final PreferredSizeWidget? bottom;

  const TregoAppBar({
    super.key,
    this.title,
    this.greeting,
    this.subtitle,
    this.trailing,
    this.bottom,
  }) : assert(
          (title == null) != (greeting == null),
          'Provide exactly one of title OR greeting',
        );

  @override
  Size get preferredSize =>
      Size.fromHeight(_headerHeight + (bottom?.preferredSize.height ?? 0));

  double get _headerHeight => greeting != null ? 72 : 56;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: tokens.surfaceSunken,
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: _headerHeight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                child: Row(
                  children: [
                    // Pushed screens get a back button; on web and desktop
                    // there is no system back gesture to fall back on.
                    if (ModalRoute.of(context)?.impliesAppBarDismissal ?? false)
                      Padding(
                        padding: const EdgeInsets.only(right: Space.xs),
                        child: BackButton(color: tokens.ink),
                      ),
                    Expanded(child: _buildLeading(context)),
                    if (trailing != null)
                      Row(mainAxisSize: MainAxisSize.min, children: trailing!),
                  ],
                ),
              ),
            ),
            if (bottom != null) bottom!,
          ],
        ),
      ),
    );
  }

  Widget _buildLeading(BuildContext context) {
    if (title != null) {
      return Semantics(
        header: true,
        // Same platforms as Material's AppBar: iOS and macOS name routes
        // themselves.
        namesRoute: switch (Theme.of(context).platform) {
          TargetPlatform.android ||
          TargetPlatform.fuchsia ||
          TargetPlatform.linux ||
          TargetPlatform.windows =>
            true,
          TargetPlatform.iOS || TargetPlatform.macOS => null,
        },
        child: Text(title!,
            style: context.typo.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(greeting!, style: context.typo.display.copyWith(fontSize: 22)),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(subtitle!,
              style: context.typo.bodySmall
                  .copyWith(color: context.tokens.inkMuted)),
        ],
      ],
    );
  }
}
