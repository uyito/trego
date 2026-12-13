import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../metrics/metrics_provider.dart';
import '../notifications/notifications_provider.dart';
import '../nutrition/nutrition_hub.dart';
import '../screens/home_screen.dart';
import '../screens/you_screen.dart';
import '../social/screens/social_feed_screen.dart';
import '../social/screens/social_hub_screen.dart';
import '../social/social_service.dart';
import '../shared/theme/context_tokens.dart';
import 'quick_start_sheet.dart';
import 'tab_config.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  TregoTab _current = TregoTab.home;

  /// Nutrition (RecipeScreen -> Firestore) is built lazily on first visit so
  /// it does no work at cold start; once built, IndexedStack keeps it alive.
  bool _nutritionVisited = false;

  /// Lets the shell imperatively refresh the (kept-alive) feed on tab select.
  final GlobalKey<SocialFeedScreenState> _feedKey = GlobalKey();
  final GlobalKey<SocialHubScreenState> _socialHubKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The default selected tab is Home — kick off the initial metrics fetch
    // and populate the notifications badge.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<MetricsProvider>().refresh();
      context.read<NotificationsProvider>().refreshUnread();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Refresh the unread badge when the app returns to the foreground.
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<NotificationsProvider>().refreshUnread();
    }
  }

  void _switchTab(TregoTab tab) {
    setState(() {
      _current = tab;
      if (tab == TregoTab.nutrition) _nutritionVisited = true;
    });
    if (tab == TregoTab.home) {
      // No-op within the 5-min freshness window; fresh fetch otherwise.
      context.read<MetricsProvider>().refresh();
      context.read<NotificationsProvider>().refreshUnread();
    } else if (tab == TregoTab.feed) {
      _socialHubKey.currentState?.reloadFeed();
    }
  }

  /// The center button opens a choice (run, any other workout, or a plan)
  /// instead of going straight to GPS, so non-runners aren't stranded.
  void _openRecord() => showQuickStartSheet(context);

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final index = switch (_current) {
      TregoTab.home => 0,
      TregoTab.nutrition => 1,
      TregoTab.feed => 2,
      TregoTab.you => 3,
    };

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: IndexedStack(
        index: index,
        children: [
          HomeScreen(onSwitchTab: _switchTab),
          _nutritionVisited ? const NutritionHub() : const SizedBox.shrink(),
          SocialHubScreen(key: _socialHubKey, service: context.read<SocialService>(), feedKey: _feedKey),
          const YouScreen(),
        ],
      ),
      bottomNavigationBar: _BottomNav(
        current: _current,
        onSelect: _switchTab,
        onRecord: _openRecord,
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  final TregoTab current;
  final ValueChanged<TregoTab> onSelect;
  final VoidCallback onRecord;

  const _BottomNav({required this.current, required this.onSelect, required this.onRecord});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      decoration: BoxDecoration(
        color: tokens.surfaceSunken,
        border: Border(top: BorderSide(color: tokens.border)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 70,
          child: Row(
            children: [
              Expanded(child: _NavItem(label: 'Home', icon: Icons.home_outlined, activeIcon: Icons.home, selected: current == TregoTab.home, onTap: () => onSelect(TregoTab.home))),
              Expanded(child: _NavItem(label: 'Nutrition', icon: Icons.restaurant_menu_outlined, activeIcon: Icons.restaurant_menu, selected: current == TregoTab.nutrition, onTap: () => onSelect(TregoTab.nutrition))),
              _RecordButton(onTap: onRecord),
              Expanded(child: _NavItem(label: 'Feed', icon: Icons.people_outline, activeIcon: Icons.people, selected: current == TregoTab.feed, onTap: () => onSelect(TregoTab.feed))),
              Expanded(child: _NavItem(label: 'You', icon: Icons.person_outline, activeIcon: Icons.person, selected: current == TregoTab.you, onTap: () => onSelect(TregoTab.you))),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final color = selected ? tokens.brandText : tokens.inkMuted;
    return InkWell(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(selected ? activeIcon : icon, color: color, size: 22),
          const SizedBox(height: 4),
          // Scales down instead of wrapping or clipping when a long label
          // ("Nutrition") meets large text on a narrow phone.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: context.typo.label.copyWith(
                color: color,
                letterSpacing: 0,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecordButton extends StatelessWidget {
  final VoidCallback onTap;
  const _RecordButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SizedBox(
      width: 80,
      child: Center(
        child: Semantics(
          label: 'Start a workout',
          button: true,
          child: InkWell(
            key: const Key('shell-record-button'),
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: Container(
              width: 48,
              height: 48,
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: tokens.brand,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: tokens.brand.withValues(alpha: 0.4), blurRadius: 12, offset: const Offset(0, 4)),
                ],
              ),
              child: Icon(Icons.fiber_manual_record, color: tokens.onBrand, size: 22),
            ),
          ),
        ),
      ),
    );
  }
}
