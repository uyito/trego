import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:trego/auth/auth_service.dart';
import '../shared/theme/context_tokens.dart';
import '../shared/theme/trego_tokens.dart';
import '../widgets/core/trego_button.dart';
import '../widgets/core/trego_scaffold.dart';

/// Sends a password reset email through Firebase Auth.
///
/// After a send the screen says a link is on its way "if an account exists",
/// whether or not Firebase knows the address, so the screen never tells
/// anyone which emails have accounts.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail, this.sendReset});

  /// Prefills the email field, e.g. with what was typed on the sign-in screen.
  final String? initialEmail;

  /// Sends the reset email. Defaults to [AuthService.resetPassword].
  /// Tests pass a fake so no Firebase app is needed.
  final Future<void> Function(String email)? sendReset;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController =
      TextEditingController(text: widget.initialEmail?.trim() ?? '');
  bool _sending = false;
  String? _sentTo;
  String? _error;

  Future<void> Function(String email) get _send =>
      widget.sendReset ?? AuthService().resetPassword;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_sending) return;
    if (!_formKey.currentState!.validate()) return;
    final email = _emailController.text.trim();
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await _send(email);
      if (mounted) setState(() => _sentTo = email);
    } catch (e) {
      final message = _messageFor(e);
      if (!mounted) return;
      if (message == null) {
        // Unknown account: answer as if it were sent.
        setState(() => _sentTo = email);
      } else {
        setState(() => _error = message);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// A message to show, or null when the error should look like a success.
  static String? _messageFor(Object e) {
    final code = e is FirebaseAuthException ? e.code : e.toString();
    if (code.contains('user-not-found')) return null;
    if (code.contains('invalid-email')) return 'That email address doesn\'t look right.';
    if (code.contains('too-many-requests')) {
      return 'Too many attempts. Please wait a few minutes and try again.';
    }
    if (code.contains('network-request-failed')) {
      return 'No connection. Check your internet and try again.';
    }
    return 'We couldn\'t send the email. Please try again.';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return TregoScaffold(
      appBar: AppBar(
        title: const Text('Reset password'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Space.xl),
              child: _sentTo != null ? _buildSent(context) : _buildForm(context, tokens),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context, TregoTokens tokens) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Forgot your password?', style: context.typo.display),
          const SizedBox(height: Space.sm),
          Text(
            'Enter the email you signed up with and we\'ll send you a link to set a new password.',
            style: context.typo.body.copyWith(color: tokens.inkMuted),
          ),
          const SizedBox(height: Space.xxl),
          TextFormField(
            controller: _emailController,
            style: context.typo.body,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.send,
            onFieldSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Email',
              hintText: 'Enter your email',
              prefixIcon: Icon(Icons.email_outlined, color: tokens.inkMuted),
              filled: true,
              fillColor: tokens.surface,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.button)),
            ),
            validator: (value) {
              final v = value?.trim() ?? '';
              if (v.isEmpty) return 'Please enter your email';
              if (!_emailPattern.hasMatch(v)) return 'Please enter a valid email';
              return null;
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: Space.lg),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: context.typo.body.copyWith(color: tokens.danger),
              ),
            ),
          ],
          const SizedBox(height: Space.xxl),
          TregoButton(
            label: 'Send reset link',
            fullWidth: true,
            size: TregoButtonSize.lg,
            loading: _sending,
            onPressed: _sending ? null : _submit,
          ),
        ],
      ),
    );
  }

  Widget _buildSent(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(Icons.mark_email_read_outlined, size: 56, color: tokens.brand),
        const SizedBox(height: Space.xl),
        Semantics(
          liveRegion: true,
          child: Text('Check your email', style: context.typo.display, textAlign: TextAlign.center),
        ),
        const SizedBox(height: Space.sm),
        Text(
          'If an account exists for $_sentTo, we\'ve sent a link to reset the password. '
          'It can take a few minutes, and it may land in spam.',
          style: context.typo.body.copyWith(color: tokens.inkMuted),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: Space.xxl),
        TregoButton(
          label: 'Back to sign in',
          fullWidth: true,
          size: TregoButtonSize.lg,
          onPressed: () => Navigator.of(context).maybePop(_sentTo),
        ),
        const SizedBox(height: Space.md),
        TextButton(
          onPressed: _sending ? null : () => setState(() => _sentTo = null),
          child: const Text('Use a different email'),
        ),
      ],
    );
  }
}
