import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../shared/theme/context_tokens.dart';
import '../shared/theme/trego_tokens.dart';
import '../widgets/core/trego_button.dart';
import 'billing_messages.dart';
import 'billing_provider.dart';
import 'screens/plans_screen.dart';

/// Shows [child] only to users with Premium; everyone else sees what the
/// feature is and a way to the plans. The server enforces access too
/// (`403 PREMIUM_REQUIRED`); this just avoids a broken screen.
class PremiumGate extends StatefulWidget {
  /// What the user is missing, e.g. "AI recommendations".
  final String feature;
  final Widget child;

  const PremiumGate({super.key, required this.feature, required this.child});

  @override
  State<PremiumGate> createState() => _PremiumGateState();
}

class _PremiumGateState extends State<PremiumGate> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<BillingProvider>().ensureLoaded();
    });
  }

  @override
  Widget build(BuildContext context) {
    final billing = context.watch<BillingProvider>();
    if (billing.isPremium) return widget.child;

    if (!billing.loaded) {
      if (billing.loadError != null && !billing.loading) {
        return _Message(
          icon: Icons.cloud_off,
          title: "Couldn't check your plan",
          body: billingErrorMessage(billing.loadError!),
          action: TregoButton(label: 'Try again', onPressed: billing.refresh),
        );
      }
      return const Center(
          child:
              CircularProgressIndicator(semanticsLabel: 'Checking your plan'));
    }

    return _Message(
      icon: Icons.workspace_premium,
      title: '${widget.feature} is a Premium feature',
      body:
          r'Get Premium for $7.99 a month, or free through a club on the Club plan.',
      action: TregoButton(
        label: 'See plans',
        size: TregoButtonSize.lg,
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const PlansScreen()),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final Widget action;

  const _Message(
      {required this.icon,
      required this.title,
      required this.body,
      required this.action});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                  child: Icon(icon, size: 48, color: tokens.brand)),
              const SizedBox(height: Space.lg),
              Semantics(
                container: true,
                header: true,
                child: Text(title,
                    textAlign: TextAlign.center, style: context.typo.title),
              ),
              const SizedBox(height: Space.sm),
              Text(body,
                  textAlign: TextAlign.center,
                  style: context.typo.body.copyWith(color: tokens.inkMuted)),
              const SizedBox(height: Space.xl),
              action,
            ],
          ),
        ),
      ),
    );
  }
}
