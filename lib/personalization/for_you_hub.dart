import 'package:flutter/material.dart';
import '../achievements/achievements_screen.dart';
import '../billing/premium_gate.dart';
import 'screens/enhanced_recommendations_screen.dart';
import '../analytics/advanced_analytics_dashboard.dart';
import '../shared/theme/context_tokens.dart';
import '../widgets/core/trego_app_bar.dart';
import '../widgets/core/trego_scaffold.dart';

class ForYouHub extends StatefulWidget {
  const ForYouHub({super.key});

  @override
  State<ForYouHub> createState() => _ForYouHubState();
}

class _ForYouHubState extends State<ForYouHub> with TickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    // Same header as the rest of the app. Short tab names so none is cut
    // off on a phone ("Recommendations" was).
    return TregoScaffold(
      appBar: TregoAppBar(
        title: 'For You',
        bottom: TabBar(
          controller: _tabController,
          labelColor: tokens.brand,
          unselectedLabelColor: tokens.inkMuted,
          indicatorColor: tokens.brand,
          tabs: const [
            Tab(text: 'AI Coach'),
            Tab(text: 'Achievements'),
            Tab(text: 'Insights'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          PremiumGate(
            feature: 'AI recommendations',
            child: EnhancedRecommendationsScreen(),
          ),
          AchievementsScreen(),
          AdvancedAnalyticsDashboard(),
        ],
      ),
    );
  }
}
