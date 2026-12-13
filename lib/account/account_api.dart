import '../shared/enhanced_api_client.dart';

/// Sends one request and returns status + decoded body. Injectable so
/// tests never touch the network.
typedef AccountTransport = Future<RawApiResponse> Function(
  String method,
  String path, {
  Object? data,
});

Future<RawApiResponse> _defaultTransport(String method, String path,
        {Object? data}) =>
    EnhancedApiClient.instance.send(method, path, data: data);

/// How an account deletion request ended.
enum AccountDeletionOutcome {
  /// The server deleted the account and its data.
  deleted,

  /// The server refused because something must be closed first, such as a
  /// paid plan that is still running.
  blocked,

  /// The sign-in is too old or missing; signing in again fixes it.
  signInAgain,

  /// Anything else: network, server error, unexpected reply.
  failed,
}

class AccountDeletionResult {
  final AccountDeletionOutcome outcome;

  /// The server's own explanation, when it sent one.
  final String? message;

  const AccountDeletionResult(this.outcome, [this.message]);
}

/// Client for the backend's account endpoint (DELETE /auth/account).
///
/// On 200 the server has already removed the user's data and their Firebase
/// account; the app only signs out locally. 409 means a live subscription
/// or open checkout (theirs or a club they own) must be cancelled first.
class AccountApi {
  final AccountTransport _send;

  AccountApi({AccountTransport? transport})
      : _send = transport ?? debugTransportOverride ?? _defaultTransport;

  /// Lets the QA preview build answer for the server, so a click-through
  /// never reaches a real account. Never set in the shipped app.
  static AccountTransport? debugTransportOverride;

  Future<AccountDeletionResult> deleteAccount() async {
    final RawApiResponse response;
    try {
      // The server refuses (400) without an explicit confirmation.
      response = await _send('DELETE', '/auth/account',
          data: const {'confirmDeletion': 'true'});
    } catch (_) {
      // Network failure (DioException) or anything unexpected.
      return const AccountDeletionResult(AccountDeletionOutcome.failed);
    }
    final body = response.body;
    final envelope = body is Map<String, dynamic> ? body : null;
    final status = response.statusCode;
    if (status >= 200 && status < 300 && envelope?['success'] != false) {
      return const AccountDeletionResult(AccountDeletionOutcome.deleted);
    }
    final error = envelope?['error'];
    final errorMessage = error is Map ? error['message'] : null;
    final topMessage = envelope?['message'];
    final message = errorMessage is String
        ? errorMessage
        : (topMessage is String ? topMessage : null);
    if (status == 401 || status == 403) {
      return AccountDeletionResult(AccountDeletionOutcome.signInAgain, message);
    }
    if (status == 409) {
      return AccountDeletionResult(AccountDeletionOutcome.blocked, message);
    }
    return AccountDeletionResult(AccountDeletionOutcome.failed, message);
  }
}
