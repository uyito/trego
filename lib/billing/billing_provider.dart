import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
  final DateTime startedAt;
  PendingPurchase(this.plan, this.clubId, [DateTime? startedAt])
      : startedAt = startedAt ?? DateTime.now();

  String encode() =>
      '$plan|${clubId ?? ''}|${startedAt.millisecondsSinceEpoch}';

  static PendingPurchase? decode(String? raw) {
    final parts = raw?.split('|');
    if (parts == null || parts.length != 3) return null;
    final ms = int.tryParse(parts[2]);
    if (ms == null) return null;
    return PendingPurchase(parts[0], parts[1].isEmpty ? null : parts[1],
        DateTime.fromMillisecondsSinceEpoch(ms));
  }
}

/// Keeps the pending purchase across a page load. On web, Stripe Checkout
/// opens in the same tab, so the app restarts when the buyer comes back.
class PendingStore {
  static const _key = 'billing.pendingPurchase';
  const PendingStore();

  Future<PendingPurchase?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return PendingPurchase.decode(prefs.getString(_key));
    } catch (_) {
      return null;
    }
  }

  Future<void> save(PendingPurchase? pending) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (pending == null) {
        await prefs.remove(_key);
      } else {
        await prefs.setString(_key, pending.encode());
      }
    } catch (_) {}
  }
}

/// Holds the signed-in user's plan, clubs and premium access, and runs
/// checkout and the customer portal. Premium access is decided by the
/// server; this only mirrors `GET /billing/subscription` for the UI.
class BillingProvider extends ChangeNotifier {
  final BillingApi _api;
  final UrlOpener _open;
  final PendingStore _store;
  final Duration pollInterval;
  final Duration pollTimeout;

  BillingProvider({
    BillingApi? api,
    UrlOpener? opener,
    PendingStore store = const PendingStore(),
    this.pollInterval = const Duration(seconds: 3),
    this.pollTimeout = const Duration(minutes: 3),
  })  : _api = api ?? BillingApi(),
        _open = opener ?? _defaultOpener,
        _store = store;

  SubscriptionState? _subscription;
  List<BillingPlan> _plans = const [];
  List<Club> _clubs = const [];
  bool _loading = false;
  BillingException? _loadError;
  PendingPurchase? _pending;
  bool _restoreChecked = false;
  Timer? _pollTimer;
  bool _pollBusy = false;
  bool _disposed = false;
  String? _uid;

  /// Bumped by [clear]; replies from requests started before it are dropped
  /// so one account's plan never shows for the next.
  int _generation = 0;
  Future<void>? _inFlight;
  Future<void>? _queued;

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

  /// Tells the provider who is signed in. A different user, or none,
  /// drops everything loaded for the previous one.
  void setUser(String? uid) {
    if (uid == _uid) return;
    final hadUser = _uid != null;
    _uid = uid;
    if (hadUser || loaded || _loading) clear();
  }

  /// Loads subscription, plans and clubs. A call made while a load is
  /// running waits for it and then loads once more, so the caller always
  /// gets data fetched after its call.
  Future<void> refresh() {
    final current = _inFlight;
    if (current != null) {
      return _queued ??= current.then((_) {
        _queued = null;
        return refresh();
      });
    }
    late final Future<void> run;
    run = _load(_generation).whenComplete(() {
      if (identical(_inFlight, run)) _inFlight = null;
    });
    return _inFlight = run;
  }

  Future<void> _load(int generation) async {
    _loading = true;
    _loadError = null;
    _notify();
    try {
      final results = await Future.wait([
        _api.subscription(),
        _api.plans(),
        _api.myClubs(),
      ]);
      if (generation != _generation) return;
      _subscription = results[0] as SubscriptionState;
      _plans = results[1] as List<BillingPlan>;
      _clubs = results[2] as List<Club>;
      await _restorePending(generation);
      _checkPending();
    } catch (e) {
      if (generation != _generation) return;
      _loadError = _asBillingError(e);
    } finally {
      if (generation == _generation) {
        _loading = false;
        _notify();
      }
    }
  }

  /// Loads once; later calls do nothing until [clear].
  Future<void> ensureLoaded() async {
    if (loaded) return;
    await refresh();
  }

  /// Opens Stripe Checkout for [plan]. Throws [BillingException] with the
  /// server's code (`ALREADY_SUBSCRIBED`, `BILLING_NOT_CONFIGURED`, ...).
  Future<void> checkout(String plan, {String? clubId}) async {
    if (_pending != null) {
      throw const BillingException(0, 'CHECKOUT_PENDING',
          'Finish or stop the payment you started first.');
    }
    final generation = _generation;
    final url = await _api.startCheckout(plan, clubId: clubId);
    if (generation != _generation) return;
    _pending = PendingPurchase(plan, clubId);
    // Saved before opening: on web the page is replaced by Stripe's.
    await _store.save(_pending);
    final opened = await _open(url);
    if (!opened) {
      _pending = null;
      await _store.save(null);
      throw const BillingException(
          0, 'OPEN_FAILED', "Couldn't open the payment page");
    }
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
    _setPending(null);
    _notify();
  }

  /// Checks the payment now, e.g. from the "Check again" button.
  Future<void> checkPayment() async {
    if (_pending == null) return refresh();
    if (!isPolling) _startPolling();
    await _pollOnce();
  }

  /// Called when the app comes back to the foreground, e.g. from Stripe.
  void onAppResumed() {
    if (awaitingPayment) checkPayment();
  }

  Future<Club> createClub(String name) async {
    final club = await _api.createClub(name.trim());
    _clubs = [..._clubs.where((c) => c.id != club.id), club];
    _notify();
    await refresh();
    return club;
  }

  Future<Club> joinClub(String code) async {
    final club = await _api.joinClub(code);
    _clubs = [..._clubs.where((c) => c.id != club.id), club];
    _notify();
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
    _clubs = [..._clubs.where((c) => c.id != clubId)];
    _notify();
    await refresh();
  }

  /// Forget everything, e.g. on sign-out.
  void clear() {
    _generation++;
    _stopPolling();
    _subscription = null;
    _plans = const [];
    _clubs = const [];
    _loadError = null;
    _loading = false;
    _inFlight = null;
    _queued = null;
    _restoreChecked = false;
    _setPending(null);
    _notify();
  }

  Future<void> _restorePending(int generation) async {
    if (_restoreChecked) return;
    _restoreChecked = true;
    if (_pending != null) return;
    final saved = await _store.load();
    if (saved == null || generation != _generation) return;
    if (DateTime.now().difference(saved.startedAt) > pollTimeout) {
      await _store.save(null);
      return;
    }
    _pending = saved;
    _startPolling(since: saved.startedAt);
  }

  void _setPending(PendingPurchase? value) {
    _pending = value;
    _store.save(value);
  }

  void _startPolling({DateTime? since}) {
    _stopPolling();
    final started = since ?? DateTime.now();
    _pollTimer = Timer.periodic(pollInterval, (_) {
      if (DateTime.now().difference(started) > pollTimeout) {
        // Keep the pending banner so the user can check again by hand.
        _stopPolling();
        _notify();
        return;
      }
      _pollOnce();
    });
  }

  /// One light check: only the subscription, then a full reload once the
  /// purchase shows as active.
  Future<void> _pollOnce() async {
    if (_pollBusy || _pending == null) return;
    _pollBusy = true;
    final generation = _generation;
    try {
      final sub = await _api.subscription();
      if (generation != _generation) return;
      _subscription = sub;
      _loadError = null;
      if (_checkPending()) {
        await refresh();
      } else {
        _notify();
      }
    } catch (e) {
      // A failed check keeps waiting; the next tick tries again.
      if (generation == _generation) {
        _loadError = _asBillingError(e);
        _notify();
      }
    } finally {
      _pollBusy = false;
    }
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  bool get isPolling => _pollTimer != null;

  /// Clears the pending purchase once the server shows it active.
  /// Returns true when it did.
  bool _checkPending() {
    final pending = _pending;
    final sub = _subscription;
    if (pending == null || sub == null) return false;
    final done = pending.plan == PlanIds.club
        ? sub.clubs.any((c) =>
            c.clubId == pending.clubId && (c.subscription?.active ?? false))
        : sub.hasActiveIndividual;
    if (done) {
      _stopPolling();
      _setPending(null);
    }
    return done;
  }

  static BillingException _asBillingError(Object e) => e is BillingException
      ? e
      : const BillingException(
          0, 'INVALID_RESPONSE', 'Unexpected reply from the server');

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _stopPolling();
    super.dispose();
  }
}
