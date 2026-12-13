import 'package:flutter_test/flutter_test.dart';
import 'package:trego/coach/coach_api.dart';
import 'package:trego/shared/enhanced_api_client.dart';

void main() {
  late List<({String method, String path, Object? data})> calls;

  CoachApi apiReplying(RawApiResponse Function() reply) {
    calls = [];
    return CoachApi(transport: (method, path, {data}) async {
      calls.add((method: method, path: path, data: data));
      return reply();
    });
  }

  Map<String, Object> error(String code, String message) => {
        'success': false,
        'message': message,
        'error': {'code': code, 'message': message},
      };

  test('sends the trimmed text as "message" and returns the answer', () async {
    final api = apiReplying(() => const RawApiResponse(200, {
          'success': true,
          'message': 'AI coach response generated',
          'data': '  Rest a day, then go again.  ',
        }));
    final result = await api.ask('  How hard should I push?  ');
    expect(calls.single.method, 'POST');
    expect(calls.single.path, '/ai-coach/ask');
    expect(calls.single.data, {'message': 'How hard should I push?'});
    expect(result.outcome, CoachOutcome.answered);
    expect(result.text, 'Rest a day, then go again.');
  });

  test('empty and too-long messages never reach the server', () async {
    final api = apiReplying(() => const RawApiResponse(200, {}));
    expect((await api.ask('   ')).outcome, CoachOutcome.invalid);
    expect((await api.ask('a' * (CoachApi.maxLength + 1))).outcome,
        CoachOutcome.invalid);
    expect(calls, isEmpty);
    // Exactly at the limit is allowed.
    await api.ask('a' * CoachApi.maxLength);
    expect(calls, hasLength(1));
  });

  final cases = <String, (RawApiResponse, CoachOutcome)>{
    'gate 403 PREMIUM_REQUIRED': (
      RawApiResponse(
          403, error('PREMIUM_REQUIRED', 'Premium subscription required')),
      CoachOutcome.premiumRequired
    ),
    'service refuses for no subscription': (
      RawApiResponse(
          403,
          error(
              'ACCESS_DENIED', 'AI Coach chat requires premium subscription')),
      CoachOutcome.premiumRequired
    ),
    'no fitness profile': (
      RawApiResponse(403, error('ACCESS_DENIED', 'User profile not found')),
      CoachOutcome.profileMissing
    ),
    'unknown user': (
      RawApiResponse(403, error('ACCESS_DENIED', 'User not found')),
      CoachOutcome.signInAgain
    ),
    'too long (server)': (
      RawApiResponse(400,
          error('VAL_008', 'Keep your message to 1000 characters or fewer')),
      CoachOutcome.invalid
    ),
    'signed out': (
      RawApiResponse(401, error('AUTH_003', 'Authentication required')),
      CoachOutcome.signInAgain
    ),
    'server error': (
      RawApiResponse(
          500, error('AI_COACH_CHAT_001', 'Failed to get AI coach response')),
      CoachOutcome.failed
    ),
    'model unavailable': (
      RawApiResponse(503,
          error('AI_COACH_CHAT_002', "Your coach couldn't answer just now.")),
      CoachOutcome.failed
    ),
    'proxy timeout': (RawApiResponse(504, '<html>'), CoachOutcome.failed),
    'empty answer': (
      RawApiResponse(200, {'success': true, 'data': '  '}),
      CoachOutcome.failed
    ),
    'not JSON': (RawApiResponse(502, '<html>'), CoachOutcome.failed),
  };
  for (final entry in cases.entries) {
    test('maps ${entry.key}', () async {
      final api = apiReplying(() => entry.value.$1);
      final result = await api.ask('hi');
      expect(result.outcome, entry.value.$2);
    });
  }

  test('a network failure is a failed ask', () async {
    final api = CoachApi(
        transport: (method, path, {data}) async => throw Exception('offline'));
    expect((await api.ask('hi')).outcome, CoachOutcome.failed);
  });
}
