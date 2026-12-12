import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trego/billing/screens/club_screen.dart';

import '../helpers/test_app.dart';
import 'billing_test_app.dart';
import 'fake_billing.dart';

void main() {
  initTestEnv();

  late FakeBillingBackend backend;

  setUp(() {
    backend = FakeBillingBackend();
    backend.on('POST /billing/checkout', 200,
        {'url': 'https://checkout.stripe.com/c/pay/cs_test_1'});
    backend.on('POST /billing/portal', 200,
        {'url': 'https://billing.stripe.com/p/session/x'});
  });

  Future<void> pumpClub(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final billing = backend.provider();
    addTearDown(billing.dispose);
    await billing.refresh();
    // Push the club page over a root route, as the app does.
    await tester.pumpWidget(billingApp(
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const ClubScreen(clubId: 'club1'))),
              child: const Text('open'),
            ),
          ),
        ),
      ),
      billing,
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('owner subscribes the club and sees its join code',
      (tester) async {
    backend.standard(clubs: [clubJson()]);
    await pumpClub(tester);
    expect(find.text('Lakeside Runners'), findsOneWidget);
    expect(find.text('You own this club · 3 members'), findsOneWidget);
    expect(find.text('K7QX2MPA'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);

    await tester.tap(find.text(r'Subscribe for $99/month'));
    await tester.pump();
    await tester.pump();
    expect(backend.calls.firstWhere((c) => c.path == '/billing/checkout').body,
        {'plan': 'CLUB', 'clubId': 'club1'});
    expect(backend.opened.single.host, 'checkout.stripe.com');
    expect(
        find.text('Waiting for the payment to be confirmed…'), findsOneWidget);
    // Stop the poll timer before the test ends.
    backend.standard(
      subscription: {
        'premium': true,
        'premiumSource': 'CLUB',
        'clubs': [
          {
            'clubId': 'club1',
            'name': 'Lakeside Runners',
            'role': 'OWNER',
            'subscription': {
              'plan': 'CLUB',
              'status': 'active',
              'active': true
            },
          }
        ],
      },
      clubs: [clubJson(active: true)],
    );
    await tester.pump(const Duration(milliseconds: 30));
    await tester.pumpAndSettle();
    expect(find.text('Club plan active. Every member has Premium.'),
        findsOneWidget);
    await tester.tap(find.text('Manage club billing'));
    await tester.pumpAndSettle();
    expect(backend.calls.last.body, {'clubId': 'club1'});
  });

  testWidgets('owner copies and changes the join code', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    backend.standard(clubs: [clubJson()]);
    backend.on('POST /clubs/club1/join-code', 200,
        {...clubJson(), 'joinCode': 'NEWCODE1'});
    await pumpClub(tester);

    await tester.tap(find.byTooltip('Copy join code'));
    await tester.pumpAndSettle();
    expect(copied, 'K7QX2MPA');
    expect(find.text('Join code copied'), findsOneWidget);

    await tester.tap(find.text('Change code'));
    await tester.pumpAndSettle();
    expect(find.text('Change the join code?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Change code'));
    await tester.pumpAndSettle();
    expect(find.text('NEWCODE1'), findsOneWidget);
  });

  testWidgets('member leaves the club after confirming', (tester) async {
    backend.standard(clubs: [clubJson(role: 'MEMBER', active: true)]);
    backend.on('DELETE /clubs/club1/members/me', 200, null);
    await pumpClub(tester);
    expect(find.text('Member · 3 members'), findsOneWidget);
    expect(find.text('K7QX2MPA'), findsNothing);
    expect(find.textContaining('Subscribe'), findsNothing);

    await tester.tap(find.text('Leave club'));
    await tester.pumpAndSettle();
    expect(find.text("You'll lose the Premium this club gives you."),
        findsOneWidget);
    // Cancel does nothing.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(backend.calls.where((c) => c.method == 'DELETE'), isEmpty);

    backend.standard();
    await tester.tap(find.text('Leave club'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Leave'));
    await tester.pumpAndSettle();
    expect(backend.calls.where((c) => c.method == 'DELETE').single.path,
        '/clubs/club1/members/me');
    expect(find.byType(ClubScreen), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('club page meets tap target and label guidelines',
      (tester) async {
    final handle = tester.ensureSemantics();
    backend.standard(clubs: [clubJson()]);
    await pumpClub(tester);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('a double tap on Change code opens one dialog', (tester) async {
    backend.standard(clubs: [clubJson()]);
    await pumpClub(tester);
    await tester.tap(find.text('Change code'));
    await tester.tap(find.text('Change code'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  });
}
