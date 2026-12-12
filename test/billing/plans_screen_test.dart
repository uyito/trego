import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trego/billing/screens/club_screen.dart';
import 'package:trego/billing/screens/plans_screen.dart';

import '../helpers/test_app.dart';
import 'billing_test_app.dart';
import 'fake_billing.dart';

void main() {
  initTestEnv();

  late FakeBillingBackend backend;

  setUp(() {
    backend = FakeBillingBackend()..standard();
    backend.on('POST /billing/checkout', 200,
        {'url': 'https://checkout.stripe.com/c/pay/cs_test_1'});
    backend.on('POST /billing/portal', 200,
        {'url': 'https://billing.stripe.com/p/session/x'});
  });

  Future<void> pumpPlans(WidgetTester tester,
      {ThemeMode mode = ThemeMode.dark, bool tall = true}) async {
    if (tall) {
      // Tall phone-width view so the whole list is built without scrolling.
      tester.view.physicalSize = const Size(400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    final billing = backend.provider();
    addTearDown(billing.dispose);
    await tester
        .pumpWidget(billingApp(const PlansScreen(), billing, mode: mode));
    await tester.pumpAndSettle();
  }

  testWidgets('free user sees both plans with prices', (tester) async {
    await pumpPlans(tester);
    expect(find.text("You're on the free plan"), findsOneWidget);
    expect(find.text('Premium'), findsOneWidget);
    expect(find.text(r'$7.99'), findsOneWidget);
    expect(find.text('Club'), findsOneWidget);
    expect(find.text(r'$99'), findsOneWidget);
    expect(find.text(r'Subscribe for $7.99/month'), findsOneWidget);
    expect(find.text('Create a club'), findsOneWidget);
    expect(find.text('Join with a code'), findsOneWidget);
  });

  testWidgets('Subscribe opens Stripe Checkout and shows the waiting banner',
      (tester) async {
    await pumpPlans(tester);
    await tester.tap(find.text(r'Subscribe for $7.99/month'));
    await tester.pump();
    await tester.pump();

    expect(
        backend.calls.where((c) => c.path == '/billing/checkout').single.body,
        {'plan': 'INDIVIDUAL_PREMIUM'});
    expect(backend.opened.single.host, 'checkout.stripe.com');
    expect(
        find.text('Waiting for your payment to be confirmed…'), findsOneWidget);

    // The webhook lands; the next poll shows Premium and the banner goes.
    backend.on('GET /billing/subscription', 200, individualJson);
    await tester.pump(const Duration(milliseconds: 30));
    await tester.pumpAndSettle();
    expect(find.text('You have Premium'), findsOneWidget);
    expect(find.text('Your plan renews on Jan 12, 2027.'), findsOneWidget);
    expect(find.text('Manage billing'), findsOneWidget);
    expect(find.textContaining('Waiting for your payment'), findsNothing);
  });

  testWidgets('server refusal shows a plain message', (tester) async {
    backend.on('POST /billing/checkout', 503, null,
        errorCode: 'BILLING_NOT_CONFIGURED');
    await pumpPlans(tester);
    await tester.tap(find.text(r'Subscribe for $7.99/month'));
    await tester.pumpAndSettle();
    expect(find.text("Subscriptions aren't open yet. Please check back soon."),
        findsOneWidget);
    expect(backend.opened, isEmpty);
  });

  testWidgets('premium user manages billing in the Stripe portal',
      (tester) async {
    backend.standard(subscription: individualJson);
    await pumpPlans(tester);
    await tester.tap(find.text('Manage billing'));
    await tester.pumpAndSettle();
    expect(backend.opened.single.host, 'billing.stripe.com');
  });

  testWidgets('plans not configured on the server show as unavailable',
      (tester) async {
    backend.on('GET /billing/plans', 200, [
      for (final p in plansJson) {...p, 'available': false}
    ]);
    await pumpPlans(tester);
    expect(find.text('Not available yet'), findsOneWidget);
    expect(find.text("The Club plan isn't available yet."), findsOneWidget);
    await tester.tap(find.text('Not available yet'));
    await tester.pumpAndSettle();
    expect(backend.calls.where((c) => c.path == '/billing/checkout'), isEmpty);
  });

  testWidgets('creating a club opens its page', (tester) async {
    backend.on('POST /clubs', 201, clubJson());
    await pumpPlans(tester);
    await tester.tap(find.text('Create a club'));
    await tester.pumpAndSettle();
    expect(find.text('Club name'), findsOneWidget);
    // Too short: Create stays disabled.
    await tester.enterText(find.byType(TextField), 'L');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pump();
    expect(find.text('Club name'), findsOneWidget);

    backend.standard(clubs: [clubJson()]);
    await tester.enterText(find.byType(TextField), 'Lakeside Runners');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pumpAndSettle();
    expect(backend.calls.firstWhere((c) => c.path == '/clubs').body,
        {'name': 'Lakeside Runners'});
    expect(find.byType(ClubScreen), findsOneWidget);
    expect(find.text('K7QX2MPA'), findsOneWidget);
  });

  testWidgets('joining with a bad code explains the problem', (tester) async {
    backend.on('POST /clubs/join', 404, null, errorCode: 'INVALID_JOIN_CODE');
    await pumpPlans(tester);
    await tester.tap(find.text('Join with a code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'WRONG123');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Join'));
    await tester.pumpAndSettle();
    expect(find.text("That code doesn't match a club. Check it and try again."),
        findsOneWidget);
  });

  testWidgets('joining a subscribed club shows it as the Premium source',
      (tester) async {
    backend.on('POST /clubs/join', 200, clubJson(role: 'MEMBER', active: true));
    await pumpPlans(tester);
    backend.standard(
      subscription: {
        'premium': true,
        'premiumSource': 'CLUB',
        'clubs': [
          {
            'clubId': 'club1',
            'name': 'Lakeside Runners',
            'role': 'MEMBER',
            'subscription': {
              'plan': 'CLUB',
              'status': 'active',
              'active': true
            },
          }
        ],
      },
      clubs: [clubJson(role: 'MEMBER', active: true)],
    );
    await tester.tap(find.text('Join with a code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'K7QX2MPA');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Join'));
    await tester.pumpAndSettle();
    expect(find.text('You joined Lakeside Runners.'), findsOneWidget);
    expect(find.text('Through Lakeside Runners.'), findsOneWidget);
    expect(find.text('Premium through this club'), findsOneWidget);
    expect(find.text('You already have Premium through your club.'),
        findsOneWidget);
  });

  testWidgets('past due payment asks for a card update', (tester) async {
    backend.standard(subscription: {
      ...individualJson,
      'individual': {
        ...(individualJson['individual'] as Map),
        'status': 'past_due'
      },
    });
    await pumpPlans(tester);
    expect(find.textContaining("Your last payment didn't go through"),
        findsOneWidget);
    await tester.tap(find.text('Update card'));
    await tester.pumpAndSettle();
    expect(backend.opened.single.host, 'billing.stripe.com');
  });

  testWidgets('load failure offers a retry', (tester) async {
    backend.on('GET /billing/subscription', 0, null, errorCode: 'NETWORK');
    await pumpPlans(tester);
    expect(find.text('Try again'), findsOneWidget);
    backend.standard();
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text("You're on the free plan"), findsOneWidget);
  });

  for (final size in const [Size(320, 640), Size(390, 844), Size(1280, 800)]) {
    testWidgets(
        'lays out without overflow at ${size.width.toInt()}px, large text',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      backend.standard(clubs: [
        clubJson(),
        clubJson(id: 'c2', name: 'Campus Crew', role: 'MEMBER')
      ]);
      await pumpPlans(tester, tall: false);
      expect(tester.takeException(), isNull);
      // Cards stay readable on wide screens.
      final card = tester.getSize(find
          .ancestor(
              of: find.text('Premium'), matching: find.byType(ConstrainedBox))
          .first);
      expect(card.width, lessThanOrEqualTo(600));
      await tester.dragUntilVisible(find.text('Join with a code'),
          find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
    // Text contrast is checked on the colour tokens in
    // billing_contrast_test.dart: textContrastGuideline samples the wrong
    // rectangle for text inside this scrolling list.
    testWidgets('meets tap target and label guidelines (${mode.name})',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpPlans(tester, mode: mode);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  }

  testWidgets(
      'screen readers get each plan button as its own button, after its heading',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPlans(tester);
    for (final label in [
      r'Subscribe for $7.99/month',
      'Create a club',
      'Join with a code'
    ]) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(label)),
        matchesSemantics(
          label: label,
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
        reason: label,
      );
    }
    for (final heading in [
      "You're on the free plan",
      'Premium',
      'Club',
      'Part of a club?'
    ]) {
      expect(tester.getSemantics(find.bySemanticsLabel(heading)),
          matchesSemantics(label: heading, isHeader: true),
          reason: heading);
    }
    semantics.dispose();
  });

  testWidgets('outlined buttons stay readable in the dark theme',
      (tester) async {
    backend.on('GET /billing/subscription', 200, individualJson);
    await pumpPlans(tester, mode: ThemeMode.dark);
    final text = tester.widget<Text>(find.text('Manage billing'));
    expect(text.style?.color, const Color(0xFFFFFFFF));
  });

  testWidgets('tap targets hold in the waiting and past-due states',
      (tester) async {
    final handle = tester.ensureSemantics();
    backend.standard(subscription: {
      ...individualJson,
      'individual': {
        ...(individualJson['individual'] as Map),
        'status': 'past_due'
      },
    });
    await pumpPlans(tester);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('tap targets hold while a payment is awaited', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpPlans(tester);
    await tester.tap(find.text(r'Subscribe for $7.99/month'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Check again'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await tester.tap(find.text('Stop waiting'));
    await tester.pumpAndSettle();
    handle.dispose();
  });
}
