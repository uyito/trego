import 'package:flutter/material.dart';
import 'package:trego/auth/auth_form.dart';
import 'package:trego/auth/auth_service.dart';
import 'package:trego/auth/login_screen.dart';
import 'package:trego/auth/social_sign_in_buttons.dart';
import '../shared/theme/context_tokens.dart';
import '../shared/theme/trego_tokens.dart';
import '../widgets/core/trego_button.dart';
import '../widgets/core/trego_scaffold.dart';
import '../widgets/core/trego_text_link.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  // Lazily constructed: touches Firebase on first access, which must not
  // happen synchronously during State construction (it would crash build()
  // before a frame is ever produced, including in test hosts where Firebase
  // isn't initialized). See also _buildSocialSignIn below.
  late final AuthService _authService = AuthService();
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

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
                  'Create Account',
                  style: context.typo.display,
                ),
                const SizedBox(height: Space.sm),
                Text(
                  'Join us on your fitness journey',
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
                const SizedBox(height: Space.lg),

                // Confirm Password Field
                TextFormField(
                  controller: _confirmPasswordController,
                  style: context.typo.body,
                  decoration: authInputDecoration(
                    context,
                    label: 'Confirm Password',
                    hint: 'Confirm your password',
                    icon: Icons.lock_outlined,
                    suffixIcon: IconButton(
                      tooltip: _obscureConfirmPassword ? 'Show confirmed password' : 'Hide confirmed password',
                      icon: Icon(
                        _obscureConfirmPassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        color: tokens.inkMuted,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscureConfirmPassword = !_obscureConfirmPassword;
                        });
                      },
                    ),
                  ),
                  obscureText: _obscureConfirmPassword,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please confirm your password';
                    }
                    if (value != _passwordController.text) {
                      return 'Passwords do not match';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: Space.xxl),

                // Register Button
                TregoButton(
                  label: 'Create Account',
                  fullWidth: true,
                  size: TregoButtonSize.lg,
                  loading: _isLoading,
                  onPressed: _isLoading ? null : _handleRegister,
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

                // Login Link
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Already have an account? ',
                      style: context.typo.body.copyWith(color: tokens.inkMuted),
                    ),
                    TregoTextLink(
                      label: 'Sign In',
                      bold: true,
                      onPressed: () {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const LoginScreen(),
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
        // AuthService.signUp completes; TregoApp's Consumer2
        // then swaps in AppShell. Just pop the auth route.
        _popIfOnTop();
      },
      isLoading: _isLoading,
    );
  }

  Future<void> _handleRegister() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
    });

    try {
      await _authService.signUpWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text,
        name: _emailController.text.trim().split('@')[0], // Use email prefix as name
      );

      // Auth state change will automatically trigger navigation via AppStateProvider
      _popIfOnTop();
    } catch (e) {
      if (mounted) {
        String errorMessage = 'Registration failed';

        if (e.toString().contains('email-already-in-use')) {
          errorMessage = 'An account with this email already exists';
        } else if (e.toString().contains('invalid-email')) {
          errorMessage = 'Invalid email address';
        } else if (e.toString().contains('weak-password')) {
          errorMessage = 'Password is too weak';
        } else if (e.toString().contains('operation-not-allowed')) {
          errorMessage = 'Email/password accounts are not enabled';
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
    _confirmPasswordController.dispose();
    super.dispose();
  }
}
