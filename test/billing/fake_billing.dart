import 'package:trego/billing/billing_api.dart';
import 'package:trego/billing/billing_provider.dart';
import 'package:trego/shared/enhanced_api_client.dart';

/// In-memory backend for billing tests. Routes are "METHOD /path".
class FakeBillingBackend {
  final Map<String, RawApiResponse Function(Object? body)> routes = {};
  final List<({String method, String path, Object? body})> calls = [];
  final List<Uri> opened = [];
  bool openSucceeds = true;

  /// Routes whose reply waits until the future completes.
  final Map<String, Future<void>> holds = {};

  /// Survives across providers made by [provider], like SharedPreferences
  /// across a page load.
  final MemoryPendingStore store = MemoryPendingStore();

  /// Replies to [route] with a raw body (not wrapped in the envelope).
  void onRaw(String route, int status, Object? body) {
    routes[route] = (_) => RawApiResponse(status, body);
  }

  void on(String route, int status, Object? data, {String? errorCode}) {
    routes[route] = (_) => RawApiResponse(
          status,
          errorCode == null
              ? {'success': true, 'message': 'ok', 'data': data}
              : {
                  'success': false,
                  'message': 'failed',
                  'error': {'code': errorCode, 'message': 'failed: $errorCode'},
                },
        );
  }

  Future<RawApiResponse> transport(String method, String path,
      {Object? data}) async {
    calls.add((method: method, path: path, body: data));
    final hold = holds['$method $path'];
    if (hold != null) await hold;
    final handler = routes['$method $path'];
    if (handler == null) {
      return const RawApiResponse(404, {
        'success': false,
        'error': {'code': 'NOT_FOUND', 'message': 'no route'}
      });
    }
    return handler(data);
  }

  Future<bool> opener(Uri url) async {
    opened.add(url);
    return openSucceeds;
  }

  BillingApi api() => BillingApi(transport: transport);

  BillingProvider provider(
          {Duration poll = const Duration(milliseconds: 20)}) =>
      BillingProvider(
          api: api(), opener: opener, store: store, pollInterval: poll);

  int count(String route) =>
      calls.where((c) => '${c.method} ${c.path}' == route).length;

  /// Plans, an empty club list and the given subscription.
  void standard(
      {Map<String, dynamic>? subscription,
      List<Map<String, dynamic>> clubs = const []}) {
    on('GET /billing/plans', 200, plansJson);
    on('GET /billing/subscription', 200, subscription ?? freeJson);
    on('GET /clubs/mine', 200, clubs);
  }
}

const plansJson = [
  {
    'plan': 'INDIVIDUAL_PREMIUM',
    'name': 'Trego Premium',
    'unitAmountCents': 799,
    'currency': 'usd',
    'interval': 'month',
    'ownerType': 'USER',
    'available': true,
  },
  {
    'plan': 'CLUB',
    'name': 'Trego Club',
    'unitAmountCents': 9900,
    'currency': 'usd',
    'interval': 'month',
    'ownerType': 'CLUB',
    'available': true,
  },
];

const freeJson = {'premium': false, 'clubs': []};

const individualJson = {
  'premium': true,
  'premiumSource': 'INDIVIDUAL',
  'individual': {
    'plan': 'INDIVIDUAL_PREMIUM',
    'status': 'active',
    'active': true,
    'currentPeriodEnd': '2027-01-12T04:00:00Z',
    'cancelAtPeriodEnd': false,
  },
  'clubs': [],
};

Map<String, dynamic> clubJson({
  String id = 'club1',
  String name = 'Lakeside Runners',
  String role = 'OWNER',
  bool active = false,
  int members = 3,
}) =>
    {
      'id': id,
      'name': name,
      'ownerId': role == 'OWNER' ? 'me' : 'someone',
      'role': role,
      'memberCount': members,
      if (role == 'OWNER') 'joinCode': 'K7QX2MPA',
      'subscriptionActive': active,
    };

class MemoryPendingStore extends PendingStore {
  String? saved;

  @override
  Future<PendingPurchase?> load() async => PendingPurchase.decode(saved);

  @override
  Future<void> save(PendingPurchase? pending) async =>
      saved = pending?.encode();
}
