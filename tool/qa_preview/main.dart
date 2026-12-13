// QA preview build: the real app screens with made-up data, for clicking
// through in a browser without a real account, payment or message.
//
//   flutter build web -t tool/qa_preview/main.dart
//
// Open the site with no query for the signed-in app (stand-in data), or
// with ?mode=signedout to start on Welcome and open the real Sign in and
// Sign up screens. Those talk to the live Firebase project: never submit
// Sign up or Forgot password there, and sign in only with a made-up
// example.com address, which fails and shows the error path. Add
// ?plan=premium for a Premium account (coach chat answers from a stand-in);
// add &open=coach to open Ask your coach directly, or ?open=achievements for
// Achievements with stand-in progress.
//
// Never ship this build: it is for QA only.
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:provider/provider.dart';
import 'package:trego/account/account_api.dart';
import 'package:trego/auth/login_screen.dart';
import 'package:trego/auth/register_screen.dart';
import 'package:trego/auth/welcome_screen.dart';
import 'package:trego/billing/billing_api.dart';
import 'package:trego/achievements/achievement_model.dart';
import 'package:trego/achievements/achievement_service.dart';
import 'package:trego/achievements/achievements_screen.dart';
import 'package:trego/billing/billing_models.dart';
import 'package:trego/billing/billing_provider.dart';
import 'package:trego/coach/coach_api.dart';
import 'package:trego/coach/coach_chat_screen.dart';
import 'package:trego/firebase_options.dart';
import 'package:trego/metrics/metrics_api_client.dart';
import 'package:trego/metrics/metrics_models.dart';
import 'package:trego/metrics/metrics_provider.dart';
import 'package:trego/navigation/app_shell.dart';
import 'package:trego/notifications/notifications_provider.dart';
import 'package:trego/providers/app_state_provider.dart';
import 'package:trego/providers/feed_provider.dart';
import 'package:trego/providers/loading_provider.dart';
import 'package:trego/providers/plan_provider.dart';
import 'package:trego/push/push_service.dart';
import 'package:trego/shared/enhanced_api_client.dart';
import 'package:trego/shared/theme/appearance_controller.dart';
import 'package:trego/shared/theme/trego_theme.dart';
import 'package:trego/social/social_service.dart';
import 'package:trego/tracker/pending_saves_flusher.dart';
import 'package:trego/tracker/record_preferences.dart';
import 'package:trego/tracker/run_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Keep the accessibility tree on, so a browser test can find buttons by
  // their labels (and so QA sees what a screen reader gets).
  SemanticsBinding.instance.ensureSemantics();
  try {
    await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform);
  } catch (_) {}
  // Deleting the made-up account answers as a server would for an old
  // sign-in, so QA sees the sign-in-again path and nothing is deleted.
  AccountApi.debugTransportOverride =
      (method, path, {data}) async => const RawApiResponse(401, {
            'success': false,
            'message': 'Please sign in again before deleting your account.',
          });
  // ?mode=signedout opens on Welcome, whose buttons lead to the real Sign in
  // and Sign up screens (see the note at the top before submitting any).
  _startSignedOut = Uri.base.queryParameters['mode'] == 'signedout';
  _qaPremium = Uri.base.queryParameters['plan'] == 'premium';
  _openCoach = Uri.base.queryParameters['open'] == 'coach';
  _openAchievements = Uri.base.queryParameters['open'] == 'achievements';
  // The coach answers from here, so a click-through never reaches the AI
  // provider. Type "fail" to see the error path.
  CoachApi.debugTransportOverride = (method, path, {data}) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    final message = data is Map ? '${data['message']}' : '';
    if (message.toLowerCase().contains('fail')) {
      return const RawApiResponse(503, {
        'success': false,
        'error': {
          'code': 'AI_COACH_CHAT_002',
          'message': "Your coach couldn't answer just now. Please try again."
        },
      });
    }
    return const RawApiResponse(200, {
      'success': true,
      'data': 'QA stand-in answer: aim for two rest days a week, and keep '
          'easy days easy. (This preview does not call the real coach.)',
    });
  };
  runApp(const _QaApp());
}

/// Signed in as a made-up user; Sign out flips to the Welcome screen.
bool _startSignedOut = false;

/// ?plan=premium: the stand-in account has Premium (a trial).
bool _qaPremium = false;

/// ?open=coach: opens Ask your coach over Home, as the For You header's
/// Ask coach button does. For You itself needs a real Firebase sign-in,
/// which this preview doesn't have, so it can't be reached from there.
bool _openCoach = false;

/// ?open=achievements: opens Achievements with stand-in progress (a few
/// earned, Speed Demon at a 30-minute best 5K, distance and streak part way).
bool _openAchievements = false;

class _QaAchievements implements AchievementService {
  @override
  Future<List<Achievement>> getUserAchievements(String userId) async {
    final now = DateTime.now();
    return [
      for (final a in predefinedAchievements)
        switch (a.id) {
          'first_run' || 'first_workout' || '5k_runner' =>
            a.copyWith(isEarned: true, earnedAt: now.subtract(const Duration(days: 2))),
          'speed_demon' => a.copyWith(progress: '83%', currentValue: 30),
          '10k_runner' => a.copyWith(progress: '72%', currentValue: 7),
          '3_day_streak' => a.copyWith(progress: '66%', currentValue: 2),
          _ => a.copyWith(progress: '0%', currentValue: 0),
        },
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _QaAppState extends ChangeNotifier implements AppStateProvider {
  bool _authed = !_startSignedOut;

  @override
  bool get isAuthenticated => _authed;
  @override
  Map<String, dynamic>? get user => _authed
      ? const {
          'uid': 'qa-user',
          'displayName': 'Quinn Tester',
          'email': 'quinn@example.com',
          'username': 'quinn_qa',
        }
      : null;
  @override
  bool get isInitializing => false;
  @override
  bool get isOnline => true;
  @override
  bool get isServerHealthy => true;
  @override
  String? get lastError => null;
  @override
  DateTime? get lastErrorTime => null;
  @override
  Future<void> signOut() async {
    _authed = false;
    notifyListeners();
  }

  void signInAgain() {
    _authed = true;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _QaMetrics implements MetricsApiClient {
  @override
  Future<MetricsSnapshot> fetchSnapshot() async => MetricsSnapshot(
        computedAt: DateTime.now(),
        thisWeek: WeeklyMetrics(
          isoYearWeek: '2026-W50',
          weekStart: DateTime(2026, 12, 7),
          weekEnd: DateTime(2026, 12, 13, 23, 59),
          totalKm: 18.4,
          totalRuns: 3,
          totalTime: const Duration(hours: 1, minutes: 42),
          avgPacePerKm: const Duration(minutes: 5, seconds: 32),
          longestKm: 8.1,
          streakDays: 2,
        ),
        prs: const Prs(
          fastest1k: null,
          fastest5k: null,
          fastest10k: null,
          longestDistance: null,
          longestDuration: null,
        ),
        totals: const LifetimeTotals(
          totalKm: 212.0,
          totalRuns: 37,
          totalTime: Duration(hours: 19, minutes: 5),
        ),
        history: const [],
      );
  @override
  Future<DateTime> recompute() async => DateTime.now();
  @override
  Future<WeeklyGoal> fetchGoal() async => const WeeklyGoal();
  @override
  Future<WeeklyGoal> updateGoal({double? targetKm, int? targetRuns}) async =>
      const WeeklyGoal();
}

class _QaSocial implements SocialService {
  @override
  Future<({List<Map<String, dynamic>> items, int unreadCount})>
      fetchNotifications({int limit = 50}) async =>
          (items: const <Map<String, dynamic>>[], unreadCount: 0);
  @override
  Future<int> getUnreadNotificationCount() async => 0;
  @override
  Future<List<Map<String, dynamic>>> getFeed(
          {int limit = 20, int? offset}) async =>
      const [];
  @override
  Future<List<Map<String, dynamic>>> getFriends() async => const [];
  @override
  Future<List<Map<String, dynamic>>> getFriendRequests() async => const [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _NoSave implements RunSaver {
  @override
  Future<void> save(Run run) async {}
}

/// Stand-in billing server: the real plans, a free account, no clubs.
/// Checkout and portal answer with an error, so nothing opens Stripe.
Future<RawApiResponse> _qaBilling(String method, String path,
    {Object? data}) async {
  RawApiResponse ok(Object? d) =>
      RawApiResponse(200, {'success': true, 'message': 'ok', 'data': d});
  switch ('$method $path') {
    case 'GET /billing/plans':
      return ok([
        {
          'plan': PlanIds.individual,
          'name': 'Trego Premium',
          'unitAmountCents': 799,
          'currency': 'usd',
          'interval': 'month',
          'ownerType': 'USER',
          'available': true,
        },
        {
          'plan': PlanIds.club,
          'name': 'Trego Club',
          'unitAmountCents': 9900,
          'currency': 'usd',
          'interval': 'month',
          'ownerType': 'CLUB',
          'available': true,
        },
      ]);
    case 'GET /billing/subscription':
      // ?plan=premium shows the Premium screens (coach chat, AI tab).
      return ok(_qaPremium
          ? {'premium': true, 'premiumSource': 'TRIAL', 'clubs': []}
          : {'premium': false, 'clubs': []});
    case 'GET /clubs/mine':
      return ok([]);
  }
  return const RawApiResponse(503, {
    'success': false,
    'error': {
      'code': 'QA_PREVIEW',
      'message': 'Not available in the QA preview'
    }
  });
}

class _MemoryStore extends PendingStore {
  String? saved;
  @override
  Future<PendingPurchase?> load() async => PendingPurchase.decode(saved);
  @override
  Future<void> save(PendingPurchase? pending) async =>
      saved = pending?.encode();
}

class _QaApp extends StatefulWidget {
  const _QaApp();
  @override
  State<_QaApp> createState() => _QaAppStateWidget();
}

class _QaAppStateWidget extends State<_QaApp> {
  final _appState = _QaAppState();
  final _appearance = AppearanceController();
  bool? _was;

  @override
  void initState() {
    super.initState();
    _appearance.load();
    if (_openAchievements && !_startSignedOut) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        PushService.navigatorKey.currentState?.push(
          MaterialPageRoute(
            builder: (_) => AchievementsScreen(service: _QaAchievements(), userId: 'qa-user'),
          ),
        );
      });
    }
    if (_openCoach && !_startSignedOut) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        PushService.navigatorKey.currentState?.push(
          MaterialPageRoute(builder: (_) => const CoachChatScreen()),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AppStateProvider>.value(value: _appState),
        ChangeNotifierProvider(create: (_) => LoadingProvider()),
        ChangeNotifierProvider(create: (_) => PlanProvider()),
        ChangeNotifierProvider(create: (_) => FeedProvider()),
        ChangeNotifierProvider<AppearanceController>.value(value: _appearance),
        ChangeNotifierProvider(create: (_) => RecordPreferences()..load()),
        Provider<PendingSavesFlusher>(
            create: (_) => PendingSavesFlusher(saver: _NoSave())),
        ChangeNotifierProvider<MetricsProvider>(
            create: (_) => MetricsProvider(client: _QaMetrics())),
        ChangeNotifierProvider<NotificationsProvider>(
            create: (_) => NotificationsProvider(service: _QaSocial())),
        Provider<SocialService>(create: (_) => _QaSocial()),
        ChangeNotifierProvider<BillingProvider>(
          create: (_) => BillingProvider(
            api: BillingApi(transport: _qaBilling),
            opener: (_) async => false,
            store: _MemoryStore(),
          )..setUser('qa-user'),
        ),
      ],
      child: Consumer2<AppStateProvider, AppearanceController>(
        builder: (context, appState, appearance, _) {
          final authed = appState.isAuthenticated;
          if (_was != null && _was != authed) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              PushService.navigatorKey.currentState?.popUntil((r) => r.isFirst);
            });
          }
          _was = authed;
          return MaterialApp(
            title: 'Trego QA preview',
            navigatorKey: PushService.navigatorKey,
            theme: TregoTheme.light(),
            darkTheme: TregoTheme.dark(),
            themeMode: appearance.mode,
            home: authed
                ? const AppShell()
                : Builder(
                    builder: (context) => WelcomeScreen(
                      onGetStarted: _startSignedOut
                          ? () => Navigator.pushNamed(context, '/register')
                          : _appState.signInAgain,
                      onSignIn: _startSignedOut
                          ? () => Navigator.pushNamed(context, '/login')
                          : _appState.signInAgain,
                    ),
                  ),
            routes: {
              '/login': (context) => const LoginScreen(),
              '/register': (context) => const RegisterScreen(),
            },
          );
        },
      ),
    );
  }
}
