import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'auth/login_screen.dart';
import 'auth/register_screen.dart';
import 'auth/welcome_screen.dart';
import 'billing/billing_provider.dart';
import 'metrics/metrics_api_client.dart';
import 'metrics/metrics_provider.dart';
import 'notifications/notifications_provider.dart';
import 'push/push_service.dart';
import 'social/social_service.dart';
import 'navigation/app_shell.dart';
import 'providers/app_state_provider.dart';
import 'providers/feed_provider.dart';
import 'providers/loading_provider.dart';
import 'providers/plan_provider.dart';
import 'shared/alert_service.dart';
import 'shared/api_client.dart';
import 'shared/connectivity_status_widget.dart';
import 'shared/realtime_notification_manager.dart';
import 'shared/theme/appearance_controller.dart';
import 'shared/theme/trego_theme.dart';
import 'tracker/pending_saves_flusher.dart';
import 'tracker/record_preferences.dart';
import 'widgets/error_handler_widget.dart';

class TregoApp extends StatefulWidget {
  const TregoApp({super.key});

  @override
  State<TregoApp> createState() => _TregoAppState();
}

class _TregoAppState extends State<TregoApp> {
  final _appearance = AppearanceController();

  /// Last auth state seen, to spot sign-in / sign-out.
  bool? _wasAuthenticated;

  @override
  void initState() {
    super.initState();
    _appearance.load();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppStateProvider()),
        ChangeNotifierProvider(create: (_) => LoadingProvider()),
        ChangeNotifierProvider(create: (_) => PlanProvider()),
        ChangeNotifierProvider(create: (_) => FeedProvider()),
        ChangeNotifierProvider<AppearanceController>.value(value: _appearance),
        // Record flow providers
        ChangeNotifierProvider(create: (_) => RecordPreferences()..load()),
        Provider<PendingSavesFlusher>(
          create: (_) => PendingSavesFlusher(saver: FirestoreRunSaver())..start(),
          dispose: (_, __) {},
        ),
        Provider<MetricsApiClient>(
          create: (_) => MetricsApiClient(http: ApiClient.instance),
        ),
        ChangeNotifierProvider<MetricsProvider>(
          create: (ctx) => MetricsProvider(client: ctx.read<MetricsApiClient>()),
        ),
        ChangeNotifierProvider<NotificationsProvider>(
          create: (_) => NotificationsProvider(),
        ),
        Provider<SocialService>(create: (_) => SocialService()),
        ChangeNotifierProvider<BillingProvider>(create: (_) => BillingProvider()),
      ],
      child: Consumer2<AppStateProvider, AppearanceController>(
        builder: (context, appState, appearance, _) {
          // Drop cached metrics + notifications on sign-out.
          if (!appState.isAuthenticated &&
              context.read<MetricsProvider>().hasData) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!context.mounted) return;
              context.read<MetricsProvider>().clear();
              context.read<NotificationsProvider>().clear();
            });
          }
          // The plan belongs to one account: a sign-out or a different
          // user drops it, including any load still in flight.
          final billingUid = appState.isAuthenticated
              ? (appState.user?['uid'] as String?)
              : null;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!context.mounted) return;
            context.read<BillingProvider>().setUser(billingUid);
          });
          // Register/unregister this device for push as auth flips.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (appState.isAuthenticated) {
              PushService.instance.onLogin();
            } else {
              PushService.instance.onLogout();
            }
          });
          // When auth flips, drop routes pushed on top of the home route
          // (Sign in, Sign up, Forgot password) so the user lands on the app
          // after signing in, or on Welcome after signing out.
          final authed = appState.isAuthenticated;
          if (_wasAuthenticated != null && _wasAuthenticated != authed) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              PushService.navigatorKey.currentState
                  ?.popUntil((route) => route.isFirst);
            });
          }
          if (!appState.isInitializing) _wasAuthenticated = authed;
          if (appState.isInitializing) {
            return MaterialApp(
              home: Scaffold(
                body: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(Icons.fitness_center, size: 100),
                      SizedBox(height: 24),
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('Initializing Trego...'),
                    ],
                  ),
                ),
              ),
            );
          }

          return MaterialApp(
            title: 'Trego',
            navigatorKey: PushService.navigatorKey,
            theme: TregoTheme.light(),
            darkTheme: TregoTheme.dark(),
            themeMode: appearance.mode,
            home: ErrorHandlerWidget(child: _buildHome(context, appState)),
            routes: {
              '/login': (context) => const LoginScreen(),
              '/register': (context) => const RegisterScreen(),
            },
          );
        },
      ),
    );
  }

  Widget _buildHome(BuildContext context, AppStateProvider appState) {
    if (!appState.isAuthenticated) return _buildAuthScreen(context);
    final uid = appState.user?['uid'] as String? ?? '';
    return _MainShell(key: ValueKey(uid), uid: uid);
  }

  Widget _buildAuthScreen(BuildContext context) {
    return Builder(
      // Builder gives a context under MaterialApp's Navigator.
      builder: (context) => WelcomeScreen(
        onGetStarted: () => Navigator.pushNamed(context, '/register'),
        onSignIn: () => Navigator.pushNamed(context, '/login'),
      ),
    );
  }
}

class _MainShell extends StatefulWidget {
  const _MainShell({super.key, required this.uid});

  /// The signed-in user. The shell is keyed by it, so another account
  /// signing in builds a fresh shell for that user.
  final String uid;

  @override
  State<_MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<_MainShell> {
  @override
  void initState() {
    super.initState();
    // Listen for the signed-in user's achievements, social notifications and
    // challenges.
    if (widget.uid.isEmpty) return;
    RealtimeNotificationManager.instance.initialize(widget.uid).catchError((Object e) {
      debugPrint('Realtime notifications failed to start: $e');
    });
  }

  @override
  void dispose() {
    // Signed out (or another account): stop listening to this user's data,
    // unless a newer session already took over.
    RealtimeNotificationManager.instance.releaseFor(widget.uid);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return InAppAlertWidget(
      child: ConnectivityStatusWidget(
        child: const AppShell(),
      ),
    );
  }
}
