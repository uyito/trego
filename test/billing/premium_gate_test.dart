import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trego/billing/premium_gate.dart';
import 'package:trego/billing/screens/plans_screen.dart';

import '../helpers/test_app.dart';
import 'billing_test_app.dart';
import 'fake_billing.dart';

void main() {
  initTestEnv();

  const gated = PremiumGate(
      feature: 'AI recommendations', child: Text('secret coach content'));

  Future<FakeBillingBackend> pumpGate(
      WidgetTester tester, void Function(FakeBillingBackend) setup) async {
    final backend = FakeBillingBackend();
    setup(backend);
    final billing = backend.provider();
    addTearDown(billing.dispose);
    await tester.pumpWidget(billingApp(const Scaffold(body: gated), billing));
    await tester.pumpAndSettle();
    return backend;
  }

  testWidgets('premium users see the feature', (tester) async {
    await pumpGate(tester, (b) => b.standard(subscription: individualJson));
    expect(find.text('secret coach content'), findsOneWidget);
  });

  testWidgets('trial users see the feature', (tester) async {
    await pumpGate(
        tester,
        (b) => b.standard(subscription: {
              'premium': true,
              'premiumSource': 'TRIAL',
              'clubs': []
            }));
    expect(find.text('secret coach content'), findsOneWidget);
  });

  testWidgets('free users see the paywall and can open the plans',
      (tester) async {
    await pumpGate(tester, (b) => b.standard());
    expect(find.text('secret coach content'), findsNothing);
    expect(
        find.text('AI recommendations is a Premium feature'), findsOneWidget);
    await tester.tap(find.text('See plans'));
    await tester.pumpAndSettle();
    expect(find.byType(PlansScreen), findsOneWidget);
  });

  testWidgets('a failed plan check offers a retry instead of the paywall',
      (tester) async {
    final backend = await pumpGate(tester, (b) {
      b.standard();
      b.on('GET /billing/subscription', 503, null, errorCode: 'FB_003');
    });
    expect(find.text("Couldn't check your plan"), findsOneWidget);
    expect(find.text('secret coach content'), findsNothing);
    backend.standard(subscription: individualJson);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('secret coach content'), findsOneWidget);
  });
}
