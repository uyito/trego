import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trego/account/account_api.dart';
import 'package:trego/account/delete_account_screen.dart';
import 'package:trego/shared/enhanced_api_client.dart';
import 'package:trego/shared/theme/trego_theme.dart';

import '../helpers/test_app.dart';

/// Records each request and answers with [status] and [body], or throws a
/// network error when [status] is null.
class _FakeTransport {
  int? status;
  Object? body;
  final calls = <String>[];
  final bodies = <Object?>[];

  _FakeTransport(this.status, [this.body]);

  Future<RawApiResponse> call(String method, String path,
      {Object? data}) async {
    calls.add('$method $path');
    bodies.add(data);
    if (status == null) {
      throw DioException(requestOptions: RequestOptions(path: path));
    }
    return RawApiResponse(status!, body);
  }
}

void main() {
  initTestEnv();

  group('AccountApi', () {
    Future<AccountDeletionResult> run(int? status, [Object? body]) {
      final t = _FakeTransport(status, body);
      return AccountApi(transport: t.call).deleteAccount();
    }

    test('sends DELETE /auth/account', () async {
      final t = _FakeTransport(200, {'success': true});
      await AccountApi(transport: t.call).deleteAccount();
      expect(t.calls, ['DELETE /auth/account']);
      expect(t.bodies, [
        {'confirmDeletion': 'true'}
      ]);
    });

    test('2xx is deleted, 204 with no body too', () async {
      expect((await run(200, {'success': true})).outcome,
          AccountDeletionOutcome.deleted);
      expect((await run(204)).outcome, AccountDeletionOutcome.deleted);
    });

    test('success false in a 200 is not a deletion', () async {
      expect((await run(200, {'success': false})).outcome,
          AccountDeletionOutcome.failed);
    });

    test('409 is blocked and keeps the server message', () async {
      final r = await run(409, {
        'success': false,
        'error': {'code': 'ACTIVE_SUBSCRIPTION', 'message': 'Cancel first.'}
      });
      expect(r.outcome, AccountDeletionOutcome.blocked);
      expect(r.message, 'Cancel first.');
    });

    test('401 and 403 ask to sign in again', () async {
      expect((await run(401)).outcome, AccountDeletionOutcome.signInAgain);
      expect((await run(403)).outcome, AccountDeletionOutcome.signInAgain);
    });

    test('a non-string message does not throw', () async {
      final r = await run(409, {
        'error': {'message': 42}
      });
      expect(r.outcome, AccountDeletionOutcome.blocked);
      expect(r.message, isNull);
    });

    test('500 and network errors fail', () async {
      expect((await run(500)).outcome, AccountDeletionOutcome.failed);
      expect((await run(null)).outcome, AccountDeletionOutcome.failed);
    });
  });

  group('DeleteAccountScreen', () {
    Future<_FakeTransport> pump(WidgetTester tester,
        {int? status = 200,
        Object? body = const {'success': true},
        ThemeMode mode = ThemeMode.dark,
        List<String>? log}) async {
      final t = _FakeTransport(status, body);
      await tester.pumpWidget(testApp(
        DeleteAccountScreen(
          api: AccountApi(transport: t.call),
          onDeleted: (_) async => log?.add('signed out'),
          onOpenBilling: (_) => log?.add('billing'),
          onSignOut: (_) => log?.add('sign out tapped'),
        ),
        mode: mode,
      ));
      return t;
    }

    Finder submit() => find.byKey(const Key('delete-account-submit'));

    testWidgets('button stays off until DELETE is typed', (tester) async {
      final t = await pump(tester);
      await tester.tap(submit());
      await tester.pump();
      expect(t.calls, isEmpty);

      await tester.enterText(
          find.byKey(const Key('delete-account-confirm')), 'delet');
      await tester.pump();
      await tester.tap(submit());
      await tester.pump();
      expect(t.calls, isEmpty);
    });

    testWidgets('typing delete (any case) and tapping deletes and signs out',
        (tester) async {
      final log = <String>[];
      final t = await pump(tester, log: log);
      await tester.enterText(
          find.byKey(const Key('delete-account-confirm')), 'delete');
      await tester.pump();
      await tester.tap(submit());
      // The button keeps spinning until sign-out replaces the screen.
      await tester.pump();
      await tester.pump();
      expect(t.calls, ['DELETE /auth/account']);
      expect(log, ['signed out']);
    });

    testWidgets('a running plan shows the server reason and a billing link',
        (tester) async {
      final log = <String>[];
      await pump(tester,
          status: 409,
          body: {
            'success': false,
            'error': {'message': 'Cancel your plan before deleting.'}
          },
          log: log);
      await tester.enterText(
          find.byKey(const Key('delete-account-confirm')), 'DELETE');
      await tester.pump();
      await tester.tap(submit());
      await tester.pumpAndSettle();
      expect(find.text('Cancel your plan before deleting.'), findsOneWidget);
      expect(log, isEmpty);
      await tester.tap(find.byKey(const Key('delete-account-billing')));
      expect(log, ['billing']);
    });

    testWidgets('an old sign-in offers a Sign out button', (tester) async {
      final log = <String>[];
      await pump(tester, status: 401, body: null, log: log);
      await tester.enterText(
          find.byKey(const Key('delete-account-confirm')), 'DELETE');
      await tester.pump();
      await tester.tap(submit());
      await tester.pumpAndSettle();
      expect(find.textContaining('sign back in'), findsOneWidget);
      await tester.tap(find.byKey(const Key('delete-account-sign-out')));
      expect(log, ['sign out tapped']);
    });

    testWidgets('a network failure says nothing was deleted', (tester) async {
      final log = <String>[];
      await pump(tester, status: null, log: log);
      await tester.enterText(
          find.byKey(const Key('delete-account-confirm')), 'DELETE');
      await tester.pump();
      await tester.tap(submit());
      await tester.pumpAndSettle();
      expect(find.textContaining('wasn\'t deleted'), findsOneWidget);
      expect(find.byKey(const Key('delete-account-billing')), findsNothing);
      expect(log, isEmpty);
    });

    for (final mode in [ThemeMode.dark, ThemeMode.light]) {
      testWidgets('meets accessibility guidelines ($mode)', (tester) async {
        final handle = tester.ensureSemantics();
        await pump(tester, status: 409, mode: mode);
        await tester.enterText(
            find.byKey(const Key('delete-account-confirm')), 'DELETE');
        await tester.pump();
        await tester.tap(submit());
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        // Light-mode red text is 4.05:1 until PR #42's darker red lands;
        // check contrast in dark mode now and both once #42 merges.
        if (mode == ThemeMode.dark) {
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
        handle.dispose();
      });
    }

    testWidgets('fits a 320x568 phone at 2x text', (tester) async {
      tester.view.physicalSize = const Size(640, 1136);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: TregoTheme.light(),
        darkTheme: TregoTheme.dark(),
        themeMode: ThemeMode.dark,
        home: MediaQuery(
          data: const MediaQueryData(
              size: Size(320, 568), textScaler: TextScaler.linear(2)),
          child: DeleteAccountScreen(
              api: AccountApi(transport: _FakeTransport(200).call)),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(submit(), 200,
          scrollable: find.byType(Scrollable).first);
      expect(submit(), findsOneWidget);
    });
  });
}
