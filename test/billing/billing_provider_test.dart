import 'package:flutter_test/flutter_test.dart';
import 'package:trego/billing/billing_models.dart';
import 'package:trego/billing/billing_provider.dart';

import 'fake_billing.dart';

void main() {
  late FakeBillingBackend backend;

  setUp(() {
    backend = FakeBillingBackend()..standard();
    backend.on('POST /billing/checkout', 200,
        {'url': 'https://checkout.stripe.com/c/pay/cs_test_1'});
    backend.on('POST /billing/portal', 200,
        {'url': 'https://billing.stripe.com/p/session/x'});
  });

  test('refresh loads subscription, plans and clubs', () async {
    final p = backend.provider();
    await p.refresh();
    expect(p.loaded, isTrue);
    expect(p.isPremium, isFalse);
    expect(p.plan(PlanIds.club)!.unitAmountCents, 9900);
    expect(p.clubs, isEmpty);
    p.dispose();
  });

  test('a failed load keeps the error for a retry', () async {
    backend.on('GET /billing/subscription', 503, null, errorCode: 'FB_003');
    final p = backend.provider();
    await p.refresh();
    expect(p.loaded, isFalse);
    expect(p.loadError!.code, 'FB_003');
    backend.standard();
    await p.refresh();
    expect(p.loaded, isTrue);
    expect(p.loadError, isNull);
    p.dispose();
  });

  test('checkout opens Stripe and waits until the plan is active', () async {
    final p = backend.provider();
    await p.refresh();
    await p.checkout(PlanIds.individual);
    expect(backend.opened.single.host, 'checkout.stripe.com');
    expect(p.awaitingPayment, isTrue);
    expect(p.isPolling, isTrue);

    backend.on('GET /billing/subscription', 200, individualJson);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(p.isPremium, isTrue);
    expect(p.awaitingPayment, isFalse);
    expect(p.isPolling, isFalse);
    p.dispose();
  });

  test('club checkout waits for that club, not for any premium', () async {
    backend.standard(subscription: {
      'premium': true,
      'premiumSource': 'TRIAL',
      'clubs': [
        {'clubId': 'club1', 'name': 'Lakeside', 'role': 'OWNER'}
      ],
    });
    final p = backend.provider();
    await p.refresh();
    await p.checkout(PlanIds.club, clubId: 'club1');
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(p.awaitingPayment, isTrue,
        reason: 'trial premium is not the club paying');

    backend.on('GET /billing/subscription', 200, {
      'premium': true,
      'premiumSource': 'CLUB',
      'clubs': [
        {
          'clubId': 'club1',
          'name': 'Lakeside',
          'role': 'OWNER',
          'subscription': {'plan': 'CLUB', 'status': 'active', 'active': true},
        }
      ],
    });
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(p.awaitingPayment, isFalse);
    p.dispose();
  });

  test('polling stops after the timeout but keeps the pending banner',
      () async {
    final p = BillingProvider(
      api: backend.api(),
      opener: backend.opener,
      pollInterval: const Duration(milliseconds: 20),
      pollTimeout: const Duration(milliseconds: 50),
    );
    await p.refresh();
    await p.checkout(PlanIds.individual);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(p.isPolling, isFalse);
    expect(p.awaitingPayment, isTrue);
    p.cancelPending();
    expect(p.awaitingPayment, isFalse);
    p.dispose();
  });

  test('a checkout page that will not open is an error, not a pending payment',
      () async {
    backend.openSucceeds = false;
    final p = backend.provider();
    await p.refresh();
    await expectLater(
        p.checkout(PlanIds.individual),
        throwsA(isA<BillingException>()
            .having((e) => e.code, 'code', 'OPEN_FAILED')));
    expect(p.awaitingPayment, isFalse);
    p.dispose();
  });

  test('server errors on checkout reach the caller', () async {
    backend.on('POST /billing/checkout', 409, null,
        errorCode: 'ALREADY_SUBSCRIBED');
    final p = backend.provider();
    await p.refresh();
    await expectLater(
        p.checkout(PlanIds.individual),
        throwsA(isA<BillingException>()
            .having((e) => e.code, 'code', 'ALREADY_SUBSCRIBED')));
    expect(backend.opened, isEmpty);
    p.dispose();
  });

  test('portal opens the Stripe billing page', () async {
    final p = backend.provider();
    await p.openPortal(clubId: 'club1');
    expect(backend.opened.single.host, 'billing.stripe.com');
    expect(backend.calls.last.body, {'clubId': 'club1'});
    p.dispose();
  });

  test('clear forgets the account', () async {
    backend.standard(subscription: individualJson, clubs: [clubJson()]);
    final p = backend.provider();
    await p.refresh();
    expect(p.isPremium, isTrue);
    p.clear();
    expect(p.loaded, isFalse);
    expect(p.isPremium, isFalse);
    expect(p.clubs, isEmpty);
    p.dispose();
  });

  test('rotating a join code updates that club in place', () async {
    backend.standard(clubs: [clubJson()]);
    backend.on('POST /clubs/club1/join-code', 200,
        {...clubJson(), 'joinCode': 'NEWCODE1'});
    final p = backend.provider();
    await p.refresh();
    await p.rotateJoinCode('club1');
    expect(p.clubs.single.joinCode, 'NEWCODE1');
    p.dispose();
  });
}
