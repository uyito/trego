import 'dart:async';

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

  group('review fixes', () {
    test('sign-out during a load drops the old account\'s reply', () async {
      backend.standard(subscription: individualJson, clubs: [clubJson()]);
      final release = Completer<void>();
      backend.holds['GET /billing/subscription'] = release.future;
      final p = backend.provider();
      p.setUser('alice');
      final load = p.refresh();
      p.setUser(null); // sign-out while the load is in flight
      release.complete();
      await load;
      expect(p.loaded, isFalse);
      expect(p.isPremium, isFalse);
      expect(p.clubs, isEmpty);
      expect(p.loading, isFalse);
      p.dispose();
    });

    test('a different user clears the previous plan', () async {
      backend.standard(subscription: individualJson);
      final p = backend.provider();
      p.setUser('alice');
      await p.refresh();
      expect(p.isPremium, isTrue);
      p.setUser('bob');
      expect(p.loaded, isFalse);
      expect(p.isPremium, isFalse);
      p.dispose();
    });

    test('a club created during a load is in the list afterwards', () async {
      final release = Completer<void>();
      backend.holds['GET /clubs/mine'] = release.future;
      backend.on('POST /clubs', 201, clubJson(id: 'new', name: 'New Club'));
      final p = backend.provider();
      final first = p.refresh(); // in flight, will return the old list
      backend.standard(clubs: [clubJson(id: 'new', name: 'New Club')]);
      final created = p.createClub('New Club');
      await Future<void>.delayed(Duration.zero);
      // Shown at once, before any reload finishes.
      expect(p.clubs.map((c) => c.id), contains('new'));
      release.complete();
      backend.holds.clear();
      await first;
      await created;
      expect(p.clubs.map((c) => c.id), ['new']);
      p.dispose();
    });

    test('an unreadable reply is an error, not a spinner', () async {
      backend.on('GET /billing/subscription', 200, {'premium': 'yes'});
      final p = backend.provider();
      await p.refresh();
      expect(p.loaded, isFalse);
      expect(p.loadError!.code, 'INVALID_RESPONSE');
      p.dispose();
    });

    test('polling asks only for the subscription until it is active', () async {
      final p = backend.provider();
      await p.refresh();
      await p.checkout(PlanIds.individual);
      final before = backend.count('GET /billing/plans');
      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(backend.count('GET /billing/plans'), before);
      expect(backend.count('GET /billing/subscription'), greaterThan(1));
      backend.on('GET /billing/subscription', 200, individualJson);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(p.awaitingPayment, isFalse);
      expect(p.isPremium, isTrue);
      expect(backend.count('GET /billing/plans'), before + 1);
      p.dispose();
    });

    test('a payment started before a page reload is still awaited', () async {
      final first = backend.provider();
      await first.refresh();
      await first.checkout(PlanIds.individual);
      first.dispose(); // web: Stripe replaced the page

      final second = backend.provider();
      await second.ensureLoaded();
      expect(second.awaitingPayment, isTrue);
      expect(second.isPolling, isTrue);
      backend.on('GET /billing/subscription', 200, individualJson);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(second.awaitingPayment, isFalse);
      expect(backend.store.saved, isNull);
      second.dispose();
    });

    test('a second checkout waits for the first', () async {
      final p = backend.provider();
      await p.refresh();
      await p.checkout(PlanIds.individual);
      await expectLater(
          p.checkout(PlanIds.club, clubId: 'club1'),
          throwsA(isA<BillingException>()
              .having((e) => e.code, 'code', 'CHECKOUT_PENDING')));
      p.dispose();
    });

    test('sign-out forgets a pending payment', () async {
      final p = backend.provider();
      p.setUser('alice');
      await p.refresh();
      await p.checkout(PlanIds.individual);
      p.setUser(null);
      expect(p.awaitingPayment, isFalse);
      expect(p.isPolling, isFalse);
      expect(backend.store.saved, isNull);
      p.dispose();
    });
  });
}
