import 'package:dio/dio.dart';

import '../shared/enhanced_api_client.dart';
import 'billing_models.dart';

/// Sends one request and returns status + decoded body. Injectable so
/// tests never touch the network.
typedef BillingTransport = Future<RawApiResponse> Function(
  String method,
  String path, {
  Object? data,
});

Future<RawApiResponse> _defaultTransport(String method, String path,
        {Object? data}) =>
    EnhancedApiClient.instance.send(method, path, data: data);

/// Client for the backend's billing and club endpoints. Every call either
/// returns the envelope's `data` or throws [BillingException] carrying the
/// HTTP status and the backend's error code.
class BillingApi {
  final BillingTransport _send;

  BillingApi({BillingTransport? transport})
      : _send = transport ?? _defaultTransport;

  Future<List<BillingPlan>> plans() async {
    final data = await _call('GET', '/billing/plans');
    return (data as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((m) => BillingPlan.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<SubscriptionState> subscription() async {
    final data = await _call('GET', '/billing/subscription');
    return data is Map
        ? SubscriptionState.fromJson(Map<String, dynamic>.from(data))
        : SubscriptionState.free;
  }

  /// Returns the Stripe Checkout URL to open.
  Future<Uri> startCheckout(String plan, {String? clubId}) async {
    final data = await _call('POST', '/billing/checkout', data: {
      'plan': plan,
      if (clubId != null) 'clubId': clubId,
    });
    return _url(data);
  }

  /// Returns the Stripe customer portal URL to open.
  Future<Uri> portal({String? clubId}) async {
    final data = await _call('POST', '/billing/portal', data: {
      if (clubId != null) 'clubId': clubId,
    });
    return _url(data);
  }

  Future<List<Club>> myClubs() async {
    final data = await _call('GET', '/clubs/mine');
    return (data as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((m) => Club.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<Club> createClub(String name) async =>
      _club(await _call('POST', '/clubs', data: {'name': name}));

  Future<Club> joinClub(String code) async =>
      _club(await _call('POST', '/clubs/join', data: {'code': code.trim()}));

  Future<Club> rotateJoinCode(String clubId) async =>
      _club(await _call('POST', '/clubs/$clubId/join-code',
          data: const <String, dynamic>{}));

  Future<void> leaveClub(String clubId, String uid) async {
    await _call('DELETE', '/clubs/$clubId/members/$uid');
  }

  Club _club(dynamic data) {
    if (data is Map) return Club.fromJson(Map<String, dynamic>.from(data));
    throw const BillingException(
        500, 'INVALID_RESPONSE', 'Unexpected response from server');
  }

  static const _stripeHosts = {'checkout.stripe.com', 'billing.stripe.com'};

  Uri _url(dynamic data) {
    final raw = data is Map ? data['url'] as String? : null;
    final uri = raw == null ? null : Uri.tryParse(raw);
    // Only Stripe's own hosted pages. A Stripe custom domain, if one is
    // set up later, has to be added here.
    if (uri == null ||
        uri.scheme != 'https' ||
        !_stripeHosts.contains(uri.host)) {
      throw const BillingException(
          500, 'INVALID_RESPONSE', 'Unexpected response from server');
    }
    return uri;
  }

  Future<dynamic> _call(String method, String path, {Object? data}) async {
    final RawApiResponse response;
    try {
      response = await _send(method, path, data: data);
    } on DioException catch (e) {
      throw BillingException(0, 'NETWORK', e.message ?? 'Network error');
    }
    final body = response.body;
    final envelope = body is Map<String, dynamic> ? body : null;
    final ok = response.statusCode >= 200 && response.statusCode < 300;
    if (ok && envelope == null) {
      throw BillingException(response.statusCode, 'INVALID_RESPONSE',
          'Unexpected reply from the server');
    }
    if (ok && envelope?['success'] != false) {
      return envelope?['data'];
    }
    final error = envelope?['error'];
    final code =
        error is Map<String, dynamic> ? error['code'] as String? : null;
    final message =
        (error is Map<String, dynamic> ? error['message'] as String? : null) ??
            envelope?['message'] as String? ??
            'Request failed (${response.statusCode})';
    throw BillingException(response.statusCode, code, message);
  }
}
