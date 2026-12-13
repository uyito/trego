import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trego/billing/screens/plans_screen.dart';
import 'package:trego/coach/coach_api.dart';
import 'package:trego/coach/coach_chat_screen.dart';
import 'package:trego/shared/enhanced_api_client.dart';

import '../billing/billing_test_app.dart';
import '../billing/fake_billing.dart';
import '../helpers/test_app.dart';

/// Answers for the coach; each ask takes the next reply, or waits on [hold].
class FakeCoach {
  final asked = <String>[];
  final replies = <RawApiResponse>[];
  Completer<void>? hold;

  CoachApi api() => CoachApi(transport: (method, path, {data}) async {
        asked.add((data as Map)['message'] as String);
        if (hold != null) await hold!.future;
        return replies.isEmpty
            ? const RawApiResponse(
                200, {'success': true, 'data': 'Coach says hi'})
            : replies.removeAt(0);
      });
}

void main() {
  initTestEnv();

  Future<(FakeCoach, FakeBillingBackend)> pumpChat(WidgetTester tester,
      {Map<String, dynamic> subscription = individualJson,
      ThemeMode mode = ThemeMode.dark}) async {
    final coach = FakeCoach();
    final backend = FakeBillingBackend()..standard(subscription: subscription);
    final billing = backend.provider();
    addTearDown(billing.dispose);
    await tester.pumpWidget(
        billingApp(CoachChatScreen(api: coach.api()), billing, mode: mode));
    await tester.pumpAndSettle();
    return (coach, backend);
  }

  Finder field() => find.byType(TextField);
  Finder sendButton() => find.byTooltip('Send');

  testWidgets('free users see the Premium upsell, not the chat',
      (tester) async {
    await pumpChat(tester, subscription: freeJson);
    expect(find.text('Coach chat is a Premium feature'), findsOneWidget);
    expect(field(), findsNothing);
  });

  testWidgets('empty chat explains itself and suggestions fill the box',
      (tester) async {
    final (coach, _) = await pumpChat(tester);
    expect(find.text('Ask about training, food or recovery'), findsOneWidget);
    expect(find.textContaining("aren't medical advice"), findsOneWidget);
    expect(tester.widget<IconButton>(find.byType(IconButton).last).onPressed,
        isNull,
        reason: 'nothing to send yet');

    await tester.tap(find.text(coachSuggestions.first));
    await tester.pump();
    expect(tester.widget<TextField>(field()).controller!.text,
        coachSuggestions.first);
    expect(coach.asked, isEmpty, reason: 'a suggestion only fills the box');
  });

  testWidgets('sending shows the question, a thinking line, then the answer',
      (tester) async {
    final (coach, _) = await pumpChat(tester);
    coach.hold = Completer();
    await tester.enterText(field(), '  How many rest days?  ');
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pump();

    expect(find.text('How many rest days?'), findsOneWidget);
    expect(find.text('Coach is thinking…'), findsOneWidget);
    expect(tester.widget<TextField>(field()).controller!.text, isEmpty);

    // While waiting, a spinner stands where Send was, and Enter sends
    // nothing more.
    expect(sendButton(), findsNothing);
    expect(find.byKey(const ValueKey('coach-sending')), findsOneWidget);
    await tester.enterText(field(), 'again');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(coach.asked, ['How many rest days?']);
    expect(tester.widget<TextField>(field()).controller!.text, 'again');

    coach.hold!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Coach is thinking…'), findsNothing);
    expect(find.text('Coach says hi'), findsOneWidget);
    expect(sendButton(), findsOneWidget, reason: 'Send is back');
    expect(find.byType(SelectableText), findsOneWidget,
        reason: 'answers can be copied');
  });

  testWidgets('the box keeps focus after Send and Try again', (tester) async {
    final (coach, _) = await pumpChat(tester);
    bool boxHasFocus() => tester
        .widget<EditableText>(
            find.descendant(of: field(), matching: find.byType(EditableText)))
        .focusNode
        .hasFocus;

    coach.hold = Completer();
    await tester.enterText(field(), 'First');
    await tester.pump();
    // Put focus on the Send button, as a click or Tab does on the web.
    Focus.of(tester.element(find.byIcon(Icons.send))).requestFocus();
    await tester.pump();
    expect(boxHasFocus(), isFalse);

    await tester.tap(sendButton());
    await tester.pump();
    expect(boxHasFocus(), isTrue, reason: 'Send hands focus back to the box');
    coach.hold!.complete();
    coach.hold = null;
    await tester.pumpAndSettle();
    expect(boxHasFocus(), isTrue);

    coach.replies.add(const RawApiResponse(503, {
      'success': false,
      'error': {'code': 'AI_COACH_CHAT_002', 'message': 'busy'}
    }));
    await tester.enterText(field(), 'Second');
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(boxHasFocus(), isTrue, reason: 'Try again does the same');
  });

  testWidgets('suggestions read as buttons, not checkboxes', (tester) async {
    final handle = tester.ensureSemantics();
    final (coach, _) = await pumpChat(tester);
    final chip = tester.getSemantics(find.byType(ActionChip).first);
    expect(
        chip,
        matchesSemantics(
          label: coachSuggestions.first,
          isButton: true,
          hasTapAction: true,
        ));
    await tester.tap(find.byType(ActionChip).first);
    await tester.pump();
    expect(tester.widget<TextField>(field()).controller!.text,
        coachSuggestions.first);
    expect(coach.asked, isEmpty);
    handle.dispose();
  });

  testWidgets('Enter sends; Shift+Enter does not', (tester) async {
    final (coach, _) = await pumpChat(tester);
    await tester.tap(field());
    await tester.enterText(field(), 'Line one');
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(coach.asked, isEmpty);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(coach.asked, hasLength(1));
    expect(coach.asked.single, startsWith('Line one'));
    expect(find.text('Coach says hi'), findsOneWidget);
  });

  testWidgets('a failed ask keeps the text and Try again resends it',
      (tester) async {
    final (coach, _) = await pumpChat(tester);
    coach.replies.add(const RawApiResponse(400, {
      'success': false,
      'error': {'code': 'AI_COACH_CHAT_001', 'message': 'Failed'}
    }));
    await tester.enterText(field(), 'Squat form tips');
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pumpAndSettle();

    expect(find.textContaining("couldn't answer just now"), findsOneWidget);
    expect(
        tester.widget<TextField>(field()).controller!.text, 'Squat form tips');
    expect(find.text('Squat form tips'), findsOneWidget,
        reason: 'only in the box, not also in the transcript');

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(coach.asked, ['Squat form tips', 'Squat form tips']);
    expect(find.text('Coach says hi'), findsOneWidget);
    expect(find.textContaining("couldn't answer just now"), findsNothing);
  });

  testWidgets('losing Premium on the server switches to the plans',
      (tester) async {
    final (coach, backend) = await pumpChat(tester);
    coach.replies.add(const RawApiResponse(403, {
      'success': false,
      'error': {
        'code': 'PREMIUM_REQUIRED',
        'message': 'Premium subscription required'
      }
    }));
    // The plan lapsed: the refresh after the 403 sees it.
    backend.on('GET /billing/subscription', 200, freeJson);
    await tester.enterText(field(), 'Plan my week');
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pumpAndSettle();

    expect(find.text('Coach chat is a Premium feature'), findsOneWidget);
    await tester.tap(find.text('See plans'));
    await tester.pumpAndSettle();
    expect(find.byType(PlansScreen), findsOneWidget);
  });

  testWidgets('a missing profile says what to do', (tester) async {
    final (coach, _) = await pumpChat(tester);
    coach.replies.add(const RawApiResponse(403, {
      'success': false,
      'error': {'code': 'ACCESS_DENIED', 'message': 'User profile not found'}
    }));
    await tester.enterText(field(), 'hi');
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pumpAndSettle();
    expect(find.textContaining('Set up your fitness profile first'),
        findsOneWidget);
  });

  testWidgets('over the limit: counter, error, and Send is off',
      (tester) async {
    final (coach, _) = await pumpChat(tester);
    await tester.enterText(field(), 'a' * (CoachApi.maxLength + 5));
    await tester.pump();
    expect(
        find.text('${CoachApi.maxLength + 5} / ${CoachApi.maxLength}. '
            'Keep it to ${CoachApi.maxLength} characters or fewer.'),
        findsOneWidget);
    expect(tester.widget<IconButton>(find.byType(IconButton).last).onPressed,
        isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(coach.asked, isEmpty);
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('meets accessibility guidelines ($mode)', (tester) async {
      final handle = tester.ensureSemantics();
      final (coach, _) = await pumpChat(tester, mode: mode);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));

      // With a conversation and an error showing.
      coach.replies.add(const RawApiResponse(500, {'success': false}));
      await tester.enterText(field(), 'Question one');
      await tester.pump();
      await tester.tap(sendButton());
      await tester.pumpAndSettle();
      await tester.tap(sendButton());
      await tester.pumpAndSettle();
      expect(find.text('Coach says hi'), findsOneWidget);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));

      final answer = tester.getSemantics(find
          .ancestor(
              of: find.text('Coach says hi'), matching: find.byType(Semantics))
          .first);
      expect(answer.label, 'Coach said: Coach says hi');
      expect(find.bySemanticsLabel('You said: Question one'), findsOneWidget);
      handle.dispose();
    });
  }

  for (final width in [320.0, 1280.0]) {
    testWidgets('fits at ${width.toInt()}px with large text', (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final (_, _) = await pumpChat(tester);
      expect(tester.takeException(), isNull);
      await tester.enterText(field(), 'A long question ' * 20);
      await tester.pump();
      await tester.tap(sendButton());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('text typed while waiting is kept when the ask fails',
      (tester) async {
    final (coach, _) = await pumpChat(tester);
    coach.hold = Completer();
    coach.replies.add(const RawApiResponse(503, {
      'success': false,
      'error': {'code': 'AI_COACH_CHAT_001', 'message': 'down'}
    }));
    await tester.enterText(field(), 'First question');
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pump();
    await tester.enterText(field(), 'Second thought');
    await tester.pump();
    coach.hold!.complete();
    await tester.pumpAndSettle();
    // What was typed since stays as it was; the failed question waits on
    // the panel instead of being merged into the box.
    expect(
        tester.widget<TextField>(field()).controller!.text, 'Second thought');
    expect(find.textContaining('"First question"'), findsOneWidget);

    // Try again resends exactly the failed question and keeps the box.
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(coach.asked, ['First question', 'First question']);
    expect(find.text('Coach says hi'), findsOneWidget);
    expect(
        tester.widget<TextField>(field()).controller!.text, 'Second thought');
  });

  testWidgets('a failed question can be retried even when the box is full',
      (tester) async {
    final (coach, _) = await pumpChat(tester);
    coach.hold = Completer();
    coach.replies.add(const RawApiResponse(503, {
      'success': false,
      'error': {'code': 'AI_COACH_CHAT_002', 'message': 'down'}
    }));
    await tester.enterText(field(), 'Short question');
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pump();
    final long = 'x' * (CoachApi.maxLength + 5);
    await tester.enterText(field(), long);
    await tester.pump();
    coach.hold!.complete();
    coach.hold = null;
    await tester.pumpAndSettle();
    // Nothing went over the limit by merging, and Try again still works.
    expect(tester.widget<TextField>(field()).controller!.text, long);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(coach.asked.last, 'Short question');
    expect(find.text('Coach says hi'), findsOneWidget);
  });

  testWidgets('sending something new puts the failed question back in the box',
      (tester) async {
    final (coach, _) = await pumpChat(tester);
    coach.hold = Completer();
    coach.replies.add(const RawApiResponse(503, {
      'success': false,
      'error': {'code': 'AI_COACH_CHAT_002', 'message': 'down'}
    }));
    await tester.enterText(field(), 'First question');
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pump();
    await tester.enterText(field(), 'Second question');
    await tester.pump();
    coach.hold!.complete();
    coach.hold = null;
    await tester.pumpAndSettle();
    // Send the new question instead of retrying: the first one returns to
    // the box rather than disappearing.
    await tester.tap(sendButton());
    await tester.pumpAndSettle();
    expect(coach.asked.last, 'Second question');
    expect(
        tester.widget<TextField>(field()).controller!.text, 'First question');
  });

  testWidgets('a question refused for good is named, not dropped',
      (tester) async {
    final (coach, _) = await pumpChat(tester);
    coach.hold = Completer();
    coach.replies.add(const RawApiResponse(401, {
      'success': false,
      'error': {'code': 'AUTH_003', 'message': 'Authentication required'}
    }));
    await tester.enterText(field(), 'First question');
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pump();
    await tester.enterText(field(), 'Second thought');
    await tester.pump();
    coach.hold!.complete();
    await tester.pumpAndSettle();
    expect(
        find.textContaining('"First question" wasn\'t sent'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    expect(
        tester.widget<TextField>(field()).controller!.text, 'Second thought');
  });

  testWidgets('restoring the question leaves an input method mid-word alone',
      (tester) async {
    final (coach, _) = await pumpChat(tester);
    coach.hold = Completer();
    coach.replies.add(const RawApiResponse(503, {
      'success': false,
      'error': {'code': 'AI_COACH_CHAT_002', 'message': 'down'}
    }));
    await tester.enterText(field(), 'Question');
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pump();
    final controller = tester.widget<TextField>(field()).controller!;
    controller.value = const TextEditingValue(
      text: 'にほ',
      selection: TextSelection.collapsed(offset: 2),
      composing: TextRange(start: 0, end: 2),
    );
    await tester.pump();
    coach.hold!.complete();
    await tester.pumpAndSettle();
    expect(controller.value.composing, const TextRange(start: 0, end: 2));
    expect(controller.text, 'にほ');
  });

  testWidgets('a long answer opens at its first line', (tester) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final (coach, _) = await pumpChat(tester);
    final long = List.generate(80, (i) => 'Line $i of the plan.').join('\n');
    coach.replies.add(RawApiResponse(200, {'success': true, 'data': long}));
    await tester.enterText(field(), 'Plan please');
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pumpAndSettle();
    final listTop = tester.getTopLeft(find.byType(ListView)).dy;
    final answerTop = tester.getTopLeft(find.byType(SelectableText)).dy;
    expect(answerTop, greaterThanOrEqualTo(listTop));
    expect(answerTop, lessThan(listTop + 100));
  });

  testWidgets('short screen, big text, keyboard up and an error: no overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final (coach, _) = await pumpChat(tester);
    coach.replies.add(const RawApiResponse(503, {'success': false}));
    await tester.enterText(field(), 'Question');
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining("couldn't answer just now"), findsOneWidget);
    // A conversation too, then another failure.
    await tester.tap(sendButton());
    await tester.pumpAndSettle();
    coach.replies.add(const RawApiResponse(503, {'success': false}));
    await tester.enterText(field(), 'Again');
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
