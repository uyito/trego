import 'package:flutter/material.dart';
import '../shared/theme/context_tokens.dart';
import '../shared/theme/trego_tokens.dart';
import '../widgets/core/trego_button.dart';

/// First screen a signed-out person sees. Says what Trego does in three
/// lines, then offers Get started (sign up) and Sign in, the pattern Strava,
/// Hevy and Strong use: value first, one primary action.
class WelcomeScreen extends StatelessWidget {
  final VoidCallback onGetStarted;
  final VoidCallback onSignIn;

  const WelcomeScreen({
    super.key,
    required this.onGetStarted,
    required this.onSignIn,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final typo = context.typo;
    return Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            // Keeps the column phone-width on tablets and the web.
            constraints: const BoxConstraints(maxWidth: 480),
            child: CustomScrollView(
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.all(Space.xl),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Spacer(),
                        Center(
                          child: Container(
                            padding: const EdgeInsets.all(Space.lg),
                            decoration: BoxDecoration(
                              color: tokens.surface,
                              borderRadius:
                                  BorderRadius.circular(Radii.screenWrapper),
                              border: Border.all(color: tokens.border),
                            ),
                            child: ExcludeSemantics(
                              child: Icon(Icons.fitness_center_rounded,
                                  size: 48, color: tokens.brandText),
                            ),
                          ),
                        ),
                        const SizedBox(height: Space.xl),
                        Semantics(
                          header: true,
                          child: Text('Trego',
                              textAlign: TextAlign.center, style: typo.display),
                        ),
                        const SizedBox(height: Space.sm),
                        Text(
                          'Track every workout and train with your crew.',
                          textAlign: TextAlign.center,
                          style: typo.body.copyWith(color: tokens.inkMuted),
                        ),
                        const SizedBox(height: Space.xxl),
                        const _Benefit(
                          icon: Icons.directions_run,
                          title: 'Log any workout',
                          text: 'Runs with GPS, lifting, sports and classes.',
                        ),
                        const _Benefit(
                          icon: Icons.groups_outlined,
                          title: 'Train with your club',
                          text:
                              'Join with a code and see everyone\'s progress.',
                        ),
                        const _Benefit(
                          icon: Icons.auto_awesome,
                          title: 'Get coached',
                          text: 'An AI coach that learns from your training.',
                        ),
                        const Spacer(),
                        const SizedBox(height: Space.xl),
                        TregoButton(
                          key: const Key('welcome-get-started'),
                          label: 'Get started',
                          size: TregoButtonSize.lg,
                          fullWidth: true,
                          onPressed: onGetStarted,
                        ),
                        const SizedBox(height: Space.sm),
                        TextButton(
                          key: const Key('welcome-sign-in'),
                          style: TextButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            foregroundColor: tokens.ink,
                          ),
                          onPressed: onSignIn,
                          child: Text('I already have an account',
                              style: typo.button.copyWith(color: tokens.ink)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Benefit extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;

  const _Benefit({required this.icon, required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.lg),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: tokens.brand.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(Radii.statTile),
              ),
              child: ExcludeSemantics(
                child: Icon(icon, color: tokens.brandText, size: 22),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style:
                          context.typo.titleSmall.copyWith(color: tokens.ink)),
                  const SizedBox(height: 2),
                  Text(text,
                      style: context.typo.bodySmall
                          .copyWith(color: tokens.inkMuted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
