import '../shared/enhanced_api_client.dart';

/// Sends one request and returns status + decoded body. Injectable so
/// tests never touch the network.
typedef CoachTransport = Future<RawApiResponse> Function(
  String method,
  String path, {
  Object? data,
});

/// The server gives the AI provider 45 s for the whole call and answers 503
/// if it runs out; the proxy in front of it gives up at 60 s. Waiting a little
/// longer than both means the app hears the server's own answer instead of
/// timing out first on an answer that may still be coming.
const coachReceiveTimeout = Duration(seconds: 70);

Future<RawApiResponse> _defaultTransport(String method, String path,
        {Object? data}) =>
    EnhancedApiClient.instance
        .send(method, path, data: data, receiveTimeout: coachReceiveTimeout);

/// How a question to the coach ended.
enum CoachOutcome {
  /// The coach answered; [CoachResult.text] holds the answer.
  answered,

  /// The account has no Premium (server said 403 PREMIUM_REQUIRED, or the
  /// coach refused for lack of a subscription).
  premiumRequired,

  /// The server has no fitness profile for this user yet (older servers;
  /// current ones answer from an empty profile).
  profileMissing,

  /// The server rejected the message itself (empty or too long).
  invalid,

  /// The sign-in is missing or expired.
  signInAgain,

  /// Anything else: network, server error, unexpected reply.
  failed,
}

class CoachResult {
  final CoachOutcome outcome;

  /// The answer when [outcome] is [CoachOutcome.answered]; otherwise the
  /// server's own explanation, when it sent one.
  final String? text;

  const CoachResult(this.outcome, [this.text]);
}

/// Client for the backend's coach chat (POST /ai-coach/ask).
///
/// The server takes `{"message": "..."}` (trimmed, 1 to [maxLength]
/// characters) and answers `{success, data: "<answer>"}`. Each question is
/// answered on its own, from the user's profile and recent progress; the
/// server keeps no conversation history.
class CoachApi {
  /// Matches the server's limit (AICoachController.MAX_ASK_LENGTH).
  static const int maxLength = 1000;

  final CoachTransport _send;

  CoachApi({CoachTransport? transport})
      : _send = transport ?? debugTransportOverride ?? _defaultTransport;

  /// Lets the QA preview build answer for the server, so a click-through
  /// never spends on the AI provider. Never set in the shipped app.
  static CoachTransport? debugTransportOverride;

  Future<CoachResult> ask(String message) async {
    final trimmed = message.trim();
    if (trimmed.isEmpty || trimmed.length > maxLength) {
      return const CoachResult(CoachOutcome.invalid);
    }
    final RawApiResponse response;
    try {
      response =
          await _send('POST', '/ai-coach/ask', data: {'message': trimmed});
    } catch (_) {
      return const CoachResult(CoachOutcome.failed);
    }
    final body = response.body;
    final envelope = body is Map ? body : null;
    final status = response.statusCode;
    if (status >= 200 && status < 300 && envelope?['success'] != false) {
      final answer = envelope?['data'];
      if (answer is String && answer.trim().isNotEmpty) {
        return CoachResult(CoachOutcome.answered, answer.trim());
      }
      return const CoachResult(CoachOutcome.failed);
    }
    final error = envelope?['error'];
    final code = error is Map ? error['code'] : null;
    final errorMessage = error is Map ? error['message'] : null;
    final topMessage = envelope?['message'];
    final message0 = errorMessage is String
        ? errorMessage
        : (topMessage is String ? topMessage : null);
    if (status == 401) {
      return CoachResult(CoachOutcome.signInAgain, message0);
    }
    if (code == 'PREMIUM_REQUIRED') {
      return CoachResult(CoachOutcome.premiumRequired, message0);
    }
    if (status == 403 && code == 'ACCESS_DENIED') {
      // The service refuses with one code for two reasons.
      final lower = (message0 ?? '').toLowerCase();
      if (lower.contains('profile')) {
        return CoachResult(CoachOutcome.profileMissing, message0);
      }
      if (lower.contains('premium') || lower.contains('subscription')) {
        return CoachResult(CoachOutcome.premiumRequired, message0);
      }
      if (lower.contains('user not found')) {
        // The account behind this sign-in is gone; retrying can't help.
        return CoachResult(CoachOutcome.signInAgain, message0);
      }
    }
    if (status == 400 && (code == 'VAL_001' || code == 'VAL_008')) {
      return CoachResult(CoachOutcome.invalid, message0);
    }
    return CoachResult(CoachOutcome.failed, message0);
  }
}
