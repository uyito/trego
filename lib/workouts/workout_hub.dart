import 'package:flutter/material.dart';
import '../shared/theme/context_tokens.dart';
import '../widgets/core/trego_app_bar.dart';
import '../widgets/core/trego_tab_bar.dart';
import '../widgets/core/trego_scaffold.dart';
import 'activity/activity_picker_screen.dart';
import 'activity/history_screen.dart';
import 'activity/prs_screen.dart';
import 'workout_plan_screen.dart';

class WorkoutHub extends StatefulWidget {
  /// 0 = Log Activity, 1 = Workout Plans.
  final int initialIndex;

  const WorkoutHub({super.key, this.initialIndex = 0});

  @override
  State<WorkoutHub> createState() => _WorkoutHubState();
}

class _WorkoutHubState extends State<WorkoutHub> with TickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    assert(widget.initialIndex >= 0 && widget.initialIndex < 2);
    _tabController = TabController(
        length: 2, vsync: this, initialIndex: widget.initialIndex);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    // Same header as Home, Feed, Nutrition and You (TregoAppBar), with
    // text-only tabs, so every screen reads as one app.
    return TregoScaffold(
      appBar: TregoAppBar(
        title: 'Workouts',
        trailing: [
          IconButton(
            icon: Icon(Icons.history, color: tokens.ink),
            tooltip: 'History',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkoutHistoryScreen()),
            ),
          ),
          IconButton(
            icon: Icon(Icons.emoji_events, color: tokens.ink),
            tooltip: 'Personal records',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PRsScreen()),
            ),
          ),
        ],
        bottom: TregoTabBar(
          controller: _tabController,
          labels: const ['Log Activity', 'Workout Plans'],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          ActivityPickerScreen(embedded: true),
          WorkoutPlanScreen(),
        ],
      ),
    );
  }
}
