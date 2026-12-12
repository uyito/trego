import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import 'billing_api.dart';
import 'billing_models.dart';

/// Opens a Stripe-hosted page. Returns false when nothing could be opened.
typedef UrlOpener = Future<bool> Function(Uri url);

Future<bool> _defaultOpener(Uri url) => launchUrl(
      url,
      // Same tab on web: a new tab opened after an await is blocked by
      // Safari's popup blocker. Stripe sends the buyer back afterwards.
      mode:
          kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
      webOnlyWindowName: kIsWeb ? '_self' : null,
    );

/// What the user is paying for while [BillingProvider.awaitingPayment].
class PendingPurchase {
  final String plan;
  final String? clubId;
  const PendingPurchase(this.plan, this.clubId);
}

/// Holds the signed-in user's plan, clubs and premium access, and runs
/// checkout and the customer portal. Premium access is decided by the
/// server; this only mirrors `GET /billing/subscription` for the UI.
class BillingProvider extends ChangeNotifier {
  final BillingApi _api;
  final UrlOpener _open;
  final Duration pollInterval;
  final Duration pollTimeout;

  BillingProvider({
    BillingApi? api,
    UrlOpener? opener,
    this.pollInterval = const Duration(seconds: 3),
    this.pollTimeout = const Duration(minutes: 3),
  })  : _api = api ?? BillingApi(),
        _open = opener ?? _defaultOpener;

  SubscriptionState? _subscription;
  List<BillingPlan> _plans = const [];
  List<Club> _clubs = const [];
  bool _loading = false;
  BillingException? _loadError;
  PendingPurchase? _pending;
  Timer? _pollTimer;
  DateTime? _pollStarted;
  bool _disposed = false;

  SubscriptionState? get subscription => _subscription;
  List<BillingPlan> get plans => _plans;
  List<Club> get clubs => _clubs;
  bool get loading => _loading;
  bool get loaded => _subscription != null;

  /// Set when the last [refresh] failed; the UI shows it with a retry.
  BillingException? get loadError => _loadError;

  /// True while a checkout was opened and the server has not yet shown
  /// the purchase as active.
  bool get awaitingPayment => _pending != null;
  PendingPurchase? get pending => _pending;

  bool get isPremium => _subscription?.premium ?? false;

  BillingPlan? plan(String id) {
    for (final p in _plans) {
      if (p.plan == id) return p;
    }
    return null;
  }

  /// Loads subscription, plans and clubs. Safe to call repeatedly.
  Future<void> refresh() async {
    if (_loading) return;
    _loading = true;
    _loadError = null;
    _notify();
    try {
      final results = await Future.wait([
        _api.subscription(),
        _api.plans(),
        _api.myClubs(),
      ]);
      _subscription = results[0] as SubscriptionState;
      _plans = results[1] as List<BillingPlan>;
      _clubs = results[2] as List<Club>;
      _checkPending();
    } on BillingException catch (e) {
      _loadError = e;
    } finally {
      _loading = false;
      _notify();
    }
  }

  /// Loads once; later calls do nothing until [clear].
  Future<void> ensureLoaded() async {
    if (loaded || _loading) return;
    await refresh();
  }

  /// Opens Stripe Checkout for [plan]. Throws [BillingException] with the
  /// server's code (`ALREADY_SUBSCRIBED`, `BILLING_NOT_CONFIGURED`, ...).
  Future<void> checkout(String plan, {String? clubId}) async {
    final url = await _api.startCheckout(plan, clubId: clubId);
    final opened = await _open(url);
    if (!opened) {
      throw const BillingException(
          0, 'OPEN_FAILED', "Couldn't open the payment page");
    }
    _pending = PendingPurchase(plan, clubId);
    _startPolling();
    _notify();
  }

  /// Opens Stripe's customer portal for the user's own plan, or for
  /// [clubId] when the user owns that club.
  Future<void> openPortal({String? clubId}) async {
    final url = await _api.portal(clubId: clubId);
    final opened = await _open(url);
    if (!opened) {
      throw const BillingException(
          0, 'OPEN_FAILED', "Couldn't open the billing page");
    }
  }

  /// Stops waiting for a payment the user abandoned.
  void cancelPending() {
    _stopPolling();
    _pending = null;
    _notify();
  }

  /// Called when the app comes back to the foreground, e.g. from Stripe.
  void onAppResumed() {
    if (awaitingPayment) refresh();
  }

  Future<Club> createClub(String name) async {
    final club = await _api.createClub(name.trim());
    await refresh();
    return club;
  }

  Future<Club> joinClub(String code) async {
    final club = await _api.joinClub(code);
    await refresh();
    return club;
  }

  Future<Club> rotateJoinCode(String clubId) async {
    final club = await _api.rotateJoinCode(clubId);
    _clubs = [for (final c in _clubs) c.id == clubId ? club : c];
    _notify();
    return club;
  }

  Future<void> leaveClub(String clubId, String uid) async {
    await _api.leaveClub(clubId, uid);
    await refresh();
  }

  /// Forget everything, e.g. on sign-out.
  void clear() {
    _stopPolling();
    _subscription = null;
    _plans = const [];
    _clubs = const [];
    _loadError = null;
    _pending = null;
    _notify();
  }

  void _startPolling() {
    _stopPolling();
    _pollStarted = DateTime.now();
    _pollTimer = Timer.periodic(pollInterval, (_) {
      if (DateTime.now().difference(_pollStarted!) > pollTimeout) {
        // Keep the pending banner so the user can check again by hand.
        _stopPolling();
        _notify();
        return;
      }
      refresh();
    });
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  bool get isPolling => _pollTimer != null;

  void _checkPending() {
    final pending = _pending;
    final sub = _subscription;
    if (pending == null || sub == null) return;
    final done = pending.plan == PlanIds.club
        ? sub.clubs.any((c) =>
            c.clubId == pending.clubId && (c.subscription?.active ?? false))
        : sub.hasActiveIndividual;
    if (done) {
      _stopPolling();
      _pending = null;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopPolling();
    super.dispose();
  }
}
