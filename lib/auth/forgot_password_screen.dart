import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:trego/auth/auth_form.dart';
import 'package:trego/auth/auth_service.dart';
import '../shared/theme/context_tokens.dart';
import '../shared/theme/trego_tokens.dart';
import '../widgets/core/trego_app_bar.dart';
import '../widgets/core/trego_button.dart';
import '../widgets/core/trego_scaffold.dart';
import '../widgets/core/trego_text_link.dart';

/// Sends a password reset email through Firebase Auth.
///
/// After a send the screen says a link is on its way "if an account exists",
/// whether or not Firebase knows the address, so the screen never tells
/// anyone which emails have accounts.
///
/// Pops with the email that was sent to when the person taps
/// "Back to sign in", so sign-in can prefill it.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail, this.sendReset});

  /// Prefills the email field, e.g. with what was typed on the sign-in screen.
  final String? initialEmail;

  /// Sends the reset email. Defaults to [AuthService.resetPassword].
  /// Tests pass a fake so no Firebase app is needed.
  final Future<void> Function(String email)? sendReset;

  /// The message shown for a failed send, or null when the failure should
  /// look like a success (an unknown account).
  static String? messageFor(Object e) {
    if (e is FirebaseAuthException) {
      switch (e.code) {
        case 'user-not-found':
          return null;
        case 'invalid-email':
          return 'That email address doesn\'t look right.';
        case 'too-many-requests':
          return 'Too many attempts. Please wait a few minutes and try again.';
        case 'network-request-failed':
          return 'No connection. Check your internet and try again.';
      }
    }
    return genericError;
  }

  static const genericError = 'We couldn\'t send the email. Please try again.';

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController =
      TextEditingController(text: widget.initialEmail?.trim() ?? '');
  late final AuthService _authService = AuthService();
  Future<void> Function(String email) get _send =>
      widget.sendReset ?? _authService.resetPassword;
  bool _sending = false;
  String? _sentTo;
  String? _error;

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
    String? error;
    try {
      await _send(email);
    } catch (e) {
      error = ForgotPasswordScreen.messageFor(e);
      if (error == ForgotPasswordScreen.genericError) debugPrint('Password reset failed: $e');
    }
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (error == null) {
        _sentTo = email;
      } else {
        _error = error;
      }
    });
    // Android reads the live regions below; iOS and web don't announce a
    // region that appears already filled, so announce there instead.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) return;
    SemanticsService.sendAnnouncement(
      View.of(context),
      error ?? 'Check your email. If an account exists for $email, we\'ve sent a reset link.',
      Directionality.of(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    return TregoScaffold(
      appBar: const TregoAppBar(title: 'Reset password'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Space.xl),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: _sentTo != null ? _buildSent(context) : _buildForm(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context) {
    final tokens = context.tokens;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Enter the email you signed up with and we\'ll send you a link to set a new password.',
            style: context.typo.body.copyWith(color: tokens.inkMuted),
          ),
          const SizedBox(height: Space.xl),
          TextFormField(
            controller: _emailController,
            style: context.typo.body,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            enableSuggestions: false,
            autofocus: _emailController.text.isEmpty,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.send,
            onFieldSubmitted: (_) => _submit(),
            decoration: authInputDecoration(
              context,
              label: 'Email',
              hint: 'Enter your email',
              icon: Icons.email_outlined,
            ),
            validator: validateEmail,
          ),
          if (_error != null) ...[
            const SizedBox(height: Space.lg),
            _ErrorPanel(message: _error!),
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
        ExcludeSemantics(
          child: Icon(Icons.mark_email_read_outlined, size: 56, color: tokens.brand),
        ),
        const SizedBox(height: Space.xl),
        Semantics(
          container: true,
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text('Check your email', style: context.typo.display, textAlign: TextAlign.center),
              ),
              const SizedBox(height: Space.sm),
              Text(
                'If an account exists for $_sentTo, we\'ve sent a link to reset the password. '
                'It can take a few minutes, and it may land in spam.',
                style: context.typo.body.copyWith(color: tokens.inkMuted),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.xxl),
        TregoButton(
          label: 'Back to sign in',
          fullWidth: true,
          size: TregoButtonSize.lg,
          onPressed: () => Navigator.of(context).maybePop(_sentTo),
        ),
        const SizedBox(height: Space.md),
        Center(
          child: TregoTextLink(
            label: 'Use a different email',
            onPressed: () => setState(() => _sentTo = null),
          ),
        ),
      ],
    );
  }
}

/// An error in an inset panel. The text is ink so it reads in both themes;
/// the danger color is on the icon and border, which only need 3:1.
class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(Radii.button),
          border: Border.all(color: tokens.danger),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: Icon(Icons.error_outline, color: tokens.danger)),
            const SizedBox(width: Space.md),
            Expanded(child: Text(message, style: context.typo.body.copyWith(color: tokens.ink))),
          ],
        ),
      ),
    );
  }
}
