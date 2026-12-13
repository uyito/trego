import 'package:flutter/material.dart';
import '../shared/theme/context_tokens.dart';
import '../widgets/core/trego_app_bar.dart';
import '../widgets/core/trego_scaffold.dart';
import 'activity/activity_picker_screen.dart';
import 'activity/history_screen.dart';
import 'activity/prs_screen.dart';
import 'workout_plan_screen.dart';

class WorkoutHub extends StatefulWidget {
  const WorkoutHub({super.key});

  @override
  State<WorkoutHub> createState() => _WorkoutHubState();
}

class _WorkoutHubState extends State<WorkoutHub> with TickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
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
        bottom: TabBar(
          controller: _tabController,
          labelColor: tokens.brand,
          unselectedLabelColor: tokens.inkMuted,
          indicatorColor: tokens.brand,
          tabs: const [
            Tab(text: 'Log Activity'),
            Tab(text: 'Workout Plans'),
          ],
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
