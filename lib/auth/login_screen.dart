import 'package:flutter/material.dart';
import 'package:trego/auth/auth_form.dart';
import 'package:trego/auth/auth_service.dart';
import 'package:trego/auth/forgot_password_screen.dart';
import 'package:trego/auth/register_screen.dart';
import 'package:trego/auth/social_sign_in_buttons.dart';
import '../shared/theme/context_tokens.dart';
import '../shared/theme/trego_tokens.dart';
import '../widgets/core/trego_button.dart';
import '../widgets/core/trego_scaffold.dart';
import '../widgets/core/trego_text_link.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.sendPasswordReset});

  /// Passed to [ForgotPasswordScreen]; null uses Firebase. For tests.
  final Future<void> Function(String email)? sendPasswordReset;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  // Lazily constructed: touches Firebase on first access, which must not
  // happen synchronously during State construction (it would crash build()
  // before a frame is ever produced, including in test hosts where Firebase
  // isn't initialized). See also _buildSocialSignIn below.
  late final AuthService _authService = AuthService();
  bool _isLoading = false;
  bool _obscurePassword = true;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return TregoScaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Space.xl),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Pushed from Welcome: give web and desktop a way back.
                if (ModalRoute.of(context)?.impliesAppBarDismissal ?? false)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: BackButton(color: tokens.ink),
                  )
                else
                  const SizedBox(height: Space.xxxl),
                // Logo and Brand
                Container(
                  padding: const EdgeInsets.all(Space.xl),
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    borderRadius: BorderRadius.circular(Radii.screenWrapper),
                    border: Border.all(color: tokens.border),
                  ),
                  child: Icon(
                    Icons.fitness_center_rounded,
                    size: 60,
                    color: tokens.brandText,
                  ),
                ),
                const SizedBox(height: Space.xxl),
                Text(
                  'Welcome Back',
                  style: context.typo.display,
                ),
                const SizedBox(height: Space.sm),
                Text(
                  'Sign in to continue your fitness journey',
                  style: context.typo.body.copyWith(color: tokens.inkMuted),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: Space.xxl),

                // Email Field
                TextFormField(
                  controller: _emailController,
                  style: context.typo.body,
                  decoration: authInputDecoration(
                    context,
                    label: 'Email',
                    hint: 'Enter your email',
                    icon: Icons.email_outlined,
                  ),
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: const [AutofillHints.email],
                  validator: validateEmail,
                ),
                const SizedBox(height: Space.lg),

                // Password Field
                TextFormField(
                  controller: _passwordController,
                  style: context.typo.body,
                  decoration: authInputDecoration(
                    context,
                    label: 'Password',
                    hint: 'Enter your password',
                    icon: Icons.lock_outlined,
                    suffixIcon: IconButton(
                      tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                      icon: Icon(
                        _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        color: tokens.inkMuted,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscurePassword = !_obscurePassword;
                        });
                      },
                    ),
                  ),
                  obscureText: _obscurePassword,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter your password';
                    }
                    if (value.length < 6) {
                      return 'Password must be at least 6 characters';
                    }
                    return null;
                  },
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TregoTextLink(
                    label: 'Forgot password?',
                    onPressed: _isLoading ? null : _openForgotPassword,
                  ),
                ),
                const SizedBox(height: Space.lg),

                // Login Button
                TregoButton(
                  label: 'Sign In',
                  fullWidth: true,
                  size: TregoButtonSize.lg,
                  loading: _isLoading,
                  onPressed: _isLoading ? null : _handleLogin,
                ),
                const SizedBox(height: Space.xl),

                // Divider
                Row(
                  children: [
                    Expanded(child: Divider(color: tokens.border)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                      child: Text(
                        'or continue with',
                        style: context.typo.bodySmall.copyWith(color: tokens.inkMuted),
                      ),
                    ),
                    Expanded(child: Divider(color: tokens.border)),
                  ],
                ),
                const SizedBox(height: Space.xl),

                // Social Sign-In Buttons
                _buildSocialSignIn(context),

                const SizedBox(height: Space.xxl),

                // Register Link
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Don\'t have an account? ',
                      style: context.typo.body.copyWith(color: tokens.inkMuted),
                    ),
                    TregoTextLink(
                      label: 'Sign Up',
                      bold: true,
                      // Replace, not push: after sign-up only one auth
                      // screen is left to close, and Back goes to Welcome.
                      onPressed: () {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const RegisterScreen(),
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: Space.lg),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Pops this screen only while it is still the top route. TregoApp also
  /// pops back to home when auth flips; if that ran first, this screen is
  /// already leaving and a second pop would remove home itself.
  void _popIfOnTop() {
    if (!mounted) return;
    if (ModalRoute.of(context)?.isCurrent ?? false) {
      Navigator.maybePop(context);
    }
  }

  Widget _buildSocialSignIn(BuildContext context) {
    return SocialSignInButtons(
      onSuccess: () {
        // AppStateProvider flips to isAuthenticated=true after
        // AuthService.signIn completes; TregoApp's Consumer2
        // then swaps in AppShell. Just pop the auth route.
        _popIfOnTop();
      },
      isLoading: _isLoading,
    );
  }

  Future<void> _openForgotPassword() async {
    final sentTo = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (context) => ForgotPasswordScreen(
          initialEmail: _emailController.text,
          sendReset: widget.sendPasswordReset ??
              (email) => _authService.resetPassword(email),
        ),
      ),
    );
    if (sentTo != null && mounted) {
      _emailController.text = sentTo;
      _passwordController.clear();
    }
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
    });

    try {
      await _authService.signInWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );

      // Auth state change will automatically trigger navigation via AppStateProvider
      _popIfOnTop();
    } catch (e) {
      if (mounted) {
        String errorMessage = 'Login failed';

        if (e.toString().contains('user-not-found')) {
          errorMessage = 'No user found with this email';
        } else if (e.toString().contains('wrong-password')) {
          errorMessage = 'Wrong password';
        } else if (e.toString().contains('invalid-email')) {
          errorMessage = 'Invalid email address';
        } else if (e.toString().contains('user-disabled')) {
          errorMessage = 'This account has been disabled';
        } else if (e.toString().contains('too-many-requests')) {
          errorMessage = 'Too many failed attempts. Please try again later';
        }

        final tokens = context.tokens;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              errorMessage,
              style: TextStyle(color: tokens.onDanger),
            ),
            backgroundColor: tokens.danger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }
}
