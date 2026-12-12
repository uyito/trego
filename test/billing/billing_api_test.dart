import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trego/billing/billing_api.dart';
import 'package:trego/billing/billing_models.dart';

import 'fake_billing.dart';

void main() {
  late FakeBillingBackend backend;
  late BillingApi api;

  setUp(() {
    backend = FakeBillingBackend();
    api = backend.api();
  });

  test('plans parse with price labels', () async {
    backend.on('GET /billing/plans', 200, plansJson);
    final plans = await api.plans();
    expect(plans.map((p) => p.plan), [PlanIds.individual, PlanIds.club]);
    expect(plans[0].priceLabel, r'$7.99');
    expect(plans[1].priceLabel, r'$99');
    expect(plans[0].intervalLabel, '/month');
  });

  test('subscription parses individual and club entries', () async {
    backend.on('GET /billing/subscription', 200, {
      'premium': true,
      'premiumSource': 'CLUB',
      'clubs': [
        {
          'clubId': 'c1',
          'name': 'Lakeside',
          'role': 'MEMBER',
          'subscription': {'plan': 'CLUB', 'status': 'active', 'active': true},
        }
      ],
    });
    final s = await api.subscription();
    expect(s.premium, isTrue);
    expect(s.premiumSource, 'CLUB');
    expect(s.hasActiveIndividual, isFalse);
    expect(s.clubs.single.subscription!.active, isTrue);
    expect(s.clubs.single.isOwner, isFalse);
  });

  test('checkout sends plan and clubId and returns the Stripe url', () async {
    backend.on('POST /billing/checkout', 200, {
      'sessionId': 'cs_test_1',
      'url': 'https://checkout.stripe.com/c/pay/cs_test_1'
    });
    final url = await api.startCheckout(PlanIds.club, clubId: 'c1');
    expect(url.host, 'checkout.stripe.com');
    expect(backend.calls.single.body, {'plan': 'CLUB', 'clubId': 'c1'});
  });

  test('individual checkout omits clubId', () async {
    backend.on('POST /billing/checkout', 200,
        {'url': 'https://checkout.stripe.com/x'});
    await api.startCheckout(PlanIds.individual);
    expect(backend.calls.single.body, {'plan': 'INDIVIDUAL_PREMIUM'});
  });

  test('a non-https url is refused', () async {
    backend.on('POST /billing/portal', 200, {'url': 'javascript:alert(1)'});
    expect(
        api.portal(),
        throwsA(isA<BillingException>()
            .having((e) => e.code, 'code', 'INVALID_RESPONSE')));
  });

  test('errors keep status and backend code', () async {
    backend.on('POST /billing/checkout', 409, null,
        errorCode: 'ALREADY_SUBSCRIBED');
    await expectLater(
      api.startCheckout(PlanIds.individual),
      throwsA(isA<BillingException>()
          .having((e) => e.statusCode, 'status', 409)
          .having((e) => e.code, 'code', 'ALREADY_SUBSCRIBED')),
    );
  });

  test('no response at all is a network error', () async {
    final api = BillingApi(
        transport: (m, p, {data}) async =>
            throw DioException(requestOptions: RequestOptions(path: p)));
    await expectLater(
      api.plans(),
      throwsA(isA<BillingException>()
          .having((e) => e.isNetwork, 'isNetwork', isTrue)),
    );
  });

  test('club endpoints hit the right paths', () async {
    backend.on('POST /clubs', 201, clubJson());
    backend.on('POST /clubs/join', 200, clubJson(role: 'MEMBER'));
    backend.on('POST /clubs/club1/join-code', 200, clubJson());
    backend.on('DELETE /clubs/club1/members/me', 200, null);
    expect((await api.createClub('Lakeside Runners')).joinCode, 'K7QX2MPA');
    expect((await api.joinClub('  k7qx2mpa ')).isOwner, isFalse);
    expect(backend.calls[1].body, {'code': 'k7qx2mpa'});
    await api.rotateJoinCode('club1');
    await api.leaveClub('club1', 'me');
    expect(backend.calls.map((c) => '${c.method} ${c.path}'), [
      'POST /clubs',
      'POST /clubs/join',
      'POST /clubs/club1/join-code',
      'DELETE /clubs/club1/members/me',
    ]);
  });

  test('a 2xx reply that is not the JSON envelope is rejected', () async {
    final backend = FakeBillingBackend()
      ..onRaw('GET /billing/subscription', 200, '{premium: true}');
    await expectLater(
        backend.api().subscription(),
        throwsA(isA<BillingException>()
            .having((e) => e.code, 'code', 'INVALID_RESPONSE')));
  });

  test('only Stripe pages are opened', () async {
    final backend = FakeBillingBackend()
      ..on('POST /billing/checkout', 200,
          {'url': 'https://checkout.example.com/pay'});
    await expectLater(
        backend.api().startCheckout('INDIVIDUAL_PREMIUM'),
        throwsA(isA<BillingException>()
            .having((e) => e.code, 'code', 'INVALID_RESPONSE')));
  });
}
