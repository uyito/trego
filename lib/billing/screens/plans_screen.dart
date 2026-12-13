import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../shared/theme/context_tokens.dart';
import '../../shared/theme/trego_tokens.dart';
import '../../widgets/core/trego_app_bar.dart';
import '../../widgets/core/trego_button.dart';
import '../../widgets/core/trego_scaffold.dart';
import '../billing_messages.dart';
import '../billing_models.dart';
import '../billing_provider.dart';
import 'club_screen.dart';

/// Shows the user's plan and lets them buy Individual Premium, set up a
/// club on the Club plan, join a club, or manage billing in Stripe.
class PlansScreen extends StatefulWidget {
  const PlansScreen({super.key});

  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> with WidgetsBindingObserver {
  /// The action whose request is in flight, so only its button spins.
  String? _busy;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<BillingProvider>().refresh();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<BillingProvider>().onAppResumed();
    }
  }

  Future<void> _run(String key, Future<void> Function() action) async {
    if (_busy != null) return;
    setState(() => _busy = key);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(billingErrorMessage(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _createClub(BillingProvider billing) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _TextPromptDialog(
        title: 'Create a club',
        label: 'Club name',
        hint: 'Lakeside Runners',
        action: 'Create',
        minLength: 2,
        maxLength: 80,
      ),
    );
    if (name == null || !mounted) return;
    await _run('create', () async {
      final club = await billing.createClub(name);
      if (!mounted) return;
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => ClubScreen(clubId: club.id)));
    });
  }

  Future<void> _joinClub(BillingProvider billing) async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _TextPromptDialog(
        title: 'Join a club',
        label: 'Club code',
        hint: 'K7QX2MPA',
        action: 'Join',
        minLength: 4,
        maxLength: 16,
        upperCase: true,
      ),
    );
    if (code == null || !mounted) return;
    await _run('join', () async {
      final club = await billing.joinClub(code);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('You joined ${club.name}.')));
    });
  }

  @override
  Widget build(BuildContext context) {
    final billing = context.watch<BillingProvider>();
    return TregoScaffold(
      appBar: const TregoAppBar(title: 'Plans'),
      body: _body(context, billing),
    );
  }

  Widget _body(BuildContext context, BillingProvider billing) {
    if (!billing.loaded) {
      if (billing.loadError != null && !billing.loading) {
        return _LoadError(
          message: billingErrorMessage(billing.loadError!),
          onRetry: billing.refresh,
        );
      }
      return const Center(
          child: CircularProgressIndicator(semanticsLabel: 'Loading plans'));
    }

    final sub = billing.subscription!;
    final individual = billing.plan(PlanIds.individual);
    final clubPlan = billing.plan(PlanIds.club);
    final ownedClubs = billing.clubs.where((c) => c.isOwner).toList();
    final memberClubs = billing.clubs.where((c) => !c.isOwner).toList();

    return RefreshIndicator(
      onRefresh: billing.refresh,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: Space.lg),
        children: [
          _Constrained(
              child: _StatusCard(
                  subscription: sub,
                  onManage: () => _run('portal', billing.openPortal))),
          if (billing.awaitingPayment)
            _Constrained(
              child: _PendingBanner(
                polling: billing.isPolling,
                onCheck: billing.checkPayment,
                onCancel: billing.cancelPending,
              ),
            ),
          if (billing.loadError != null)
            _Constrained(
                child: _InlineError(
                    message: billingErrorMessage(billing.loadError!))),
          _Constrained(
            child: _PlanCard(
              title: 'Premium',
              price: individual?.priceLabel ?? r'$7.99',
              interval: individual?.intervalLabel ?? '/month',
              features: const [
                'AI coach recommendations and progress analysis',
                'Ask the AI coach about training and food',
                'Cancel anytime',
              ],
              footnote: sub.premiumSource == 'CLUB' && !sub.hasActiveIndividual
                  ? 'You already have Premium through your club.'
                  : null,
              action: sub.hasActiveIndividual
                  ? TregoButton(
                      label: 'Manage billing',
                      variant: TregoButtonVariant.secondary,
                      size: TregoButtonSize.lg,
                      fullWidth: true,
                      loading: _busy == 'portal',
                      onPressed: () => _run('portal', billing.openPortal),
                    )
                  : TregoButton(
                      label: individual?.available == false
                          ? 'Not available yet'
                          : 'Subscribe for ${individual?.priceLabel ?? r'$7.99'}${individual?.intervalLabel ?? '/month'}',
                      size: TregoButtonSize.lg,
                      fullWidth: true,
                      loading: _busy == 'individual',
                      onPressed: individual?.available == false ||
                              billing.awaitingPayment
                          ? null
                          : () => _run('individual',
                              () => billing.checkout(PlanIds.individual)),
                    ),
            ),
          ),
          _Constrained(
            child: _PlanCard(
              title: 'Club',
              price: clubPlan?.priceLabel ?? r'$99',
              interval: clubPlan?.intervalLabel ?? '/month',
              features: const [
                'Premium for every member of your club',
                'Members join with a code you share',
                'One bill, paid by the club owner',
              ],
              action: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final club in ownedClubs) ...[
                    _OwnedClubRow(
                      club: club,
                      onOpen: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => ClubScreen(clubId: club.id)),
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                  ],
                  TregoButton(
                    label: ownedClubs.isEmpty
                        ? 'Create a club'
                        : 'Create another club',
                    variant: ownedClubs.isEmpty
                        ? TregoButtonVariant.primary
                        : TregoButtonVariant.secondary,
                    size: TregoButtonSize.lg,
                    fullWidth: true,
                    leadingIcon: Icons.group_add_outlined,
                    loading: _busy == 'create',
                    onPressed: clubPlan?.available == false
                        ? null
                        : () => _createClub(billing),
                  ),
                  if (clubPlan?.available == false) ...[
                    const SizedBox(height: Space.sm),
                    Text("The Club plan isn't available yet.",
                        style: context.typo.bodySmall
                            .copyWith(color: context.tokens.inkMuted)),
                  ],
                ],
              ),
            ),
          ),
          _Constrained(
            child: _JoinSection(
              memberClubs: memberClubs,
              busy: _busy == 'join',
              onJoin: () => _joinClub(billing),
              onOpen: (club) => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => ClubScreen(clubId: club.id)),
              ),
            ),
          ),
          _Constrained(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  Space.lg, Space.lg, Space.lg, Space.xxl),
              child: Text(
                'Payments are handled securely by Stripe. Prices are in US dollars and renew monthly until you cancel.',
                style: context.typo.bodySmall
                    .copyWith(color: context.tokens.inkMuted),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Centers content and caps its width so cards stay readable on tablets
/// and desktop browsers.
class _Constrained extends StatelessWidget {
  final Widget child;
  const _Constrained({required this.child});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600), child: child),
      );
}

class _Card extends StatelessWidget {
  final Widget child;
  final Color? borderColor;

  /// When true, each heading, line and button in the card is its own
  /// screen-reader stop, read top to bottom. The waiting banner sets it
  /// false so its live region is announced as one message.
  final bool separateStops;
  const _Card(
      {required this.child, this.borderColor, this.separateStops = true});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final card = Container(
      margin:
          const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(Radii.standardCard),
        border: Border.all(color: borderColor ?? tokens.border),
      ),
      child: child,
    );
    return Semantics(
        container: true, explicitChildNodes: separateStops, child: card);
  }
}

class _StatusCard extends StatelessWidget {
  final SubscriptionState subscription;
  final VoidCallback onManage;
  const _StatusCard({required this.subscription, required this.onManage});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final sub = subscription;
    final individual = sub.individual;
    final pastDue = individual?.pastDue ?? false;

    final String headline;
    final String? detail;
    if (!sub.premium) {
      headline = "You're on the free plan";
      detail = 'Upgrade to unlock the AI coach.';
    } else {
      headline = 'You have Premium';
      switch (sub.premiumSource) {
        case 'INDIVIDUAL':
          final end = individual?.currentPeriodEnd;
          detail = end == null
              ? 'Through your Premium plan.'
              : individual!.cancelAtPeriodEnd
                  ? 'Your plan ends on ${_date(end)}.'
                  : 'Your plan renews on ${_date(end)}.';
        case 'CLUB':
          final club = sub.clubs
              .where((c) => c.subscription?.active ?? false)
              .firstOrNull;
          detail =
              club == null ? 'Through your club.' : 'Through ${club.name}.';
        case 'TRIAL':
          detail = 'Free trial for new members.';
        case 'ADMIN':
          detail = 'Admin access.';
        default:
          detail = null;
      }
    }

    return Semantics(
      container: true,
      child: _Card(
        borderColor: pastDue ? tokens.danger : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              sub.premium ? Icons.workspace_premium : Icons.person_outline,
              color: sub.premium ? tokens.brandText : tokens.inkMuted,
              size: 28,
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                      container: true,
                      header: true,
                      child: Text(headline, style: context.typo.titleSmall)),
                  if (detail != null) ...[
                    const SizedBox(height: Space.xs),
                    Text(detail,
                        style: context.typo.bodySmall
                            .copyWith(color: tokens.inkMuted)),
                  ],
                  if (pastDue) ...[
                    const SizedBox(height: Space.sm),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ExcludeSemantics(
                            child: Icon(Icons.error_outline,
                                size: 18, color: tokens.danger)),
                        const SizedBox(width: Space.xs),
                        Expanded(
                          child: Text(
                            "Your last payment didn't go through. Update your card to keep Premium.",
                            style: context.typo.bodySmall
                                .copyWith(color: tokens.ink),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.sm),
                    TregoButton(
                        label: 'Update card',
                        size: TregoButtonSize.lg,
                        onPressed: onManage,
                        variant: TregoButtonVariant.secondary),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _date(DateTime d) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
  ];
  return '${months[d.month - 1]} ${d.day}, ${d.year}';
}

class _PendingBanner extends StatelessWidget {
  final bool polling;
  final Future<void> Function() onCheck;
  final VoidCallback onCancel;
  const _PendingBanner(
      {required this.polling, required this.onCheck, required this.onCancel});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      liveRegion: true,
      container: true,
      child: _Card(
        separateStops: false,
        borderColor: tokens.brand,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (polling) ...[
                  const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: Space.md),
                ],
                Expanded(
                  child: Text(
                    polling
                        ? 'Waiting for your payment to be confirmed…'
                        : "We haven't seen your payment yet.",
                    style: context.typo.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.xs),
            Text(
              'Finish checkout on the Stripe page. This updates on its own once it goes through.',
              style: context.typo.bodySmall.copyWith(color: tokens.inkMuted),
            ),
            const SizedBox(height: Space.md),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                TregoButton(
                    label: 'Check again',
                    size: TregoButtonSize.lg,
                    onPressed: onCheck,
                    variant: TregoButtonVariant.secondary),
                TregoButton(
                    label: 'Stop waiting',
                    size: TregoButtonSize.lg,
                    onPressed: onCancel,
                    variant: TregoButtonVariant.ghost),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  final String title;
  final String price;
  final String interval;
  final List<String> features;
  final String? footnote;
  final Widget action;

  const _PlanCard({
    required this.title,
    required this.price,
    required this.interval,
    required this.features,
    required this.action,
    this.footnote,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
              container: true,
              header: true,
              child: Text(title, style: context.typo.title)),
          const SizedBox(height: Space.xs),
          MergeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(price, style: context.typo.stat),
                const SizedBox(width: Space.xs),
                Text(interval,
                    style: context.typo.bodySmall
                        .copyWith(color: tokens.inkMuted)),
              ],
            ),
          ),
          const SizedBox(height: Space.md),
          for (final f in features)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                      child:
                          Icon(Icons.check, size: 18, color: tokens.success)),
                  const SizedBox(width: Space.sm),
                  Expanded(child: Text(f, style: context.typo.body)),
                ],
              ),
            ),
          if (footnote != null) ...[
            Text(footnote!,
                style: context.typo.bodySmall.copyWith(color: tokens.inkMuted)),
            const SizedBox(height: Space.sm),
          ],
          const SizedBox(height: Space.sm),
          action,
        ],
      ),
    );
  }
}

class _OwnedClubRow extends StatelessWidget {
  final Club club;
  final VoidCallback onOpen;
  const _OwnedClubRow({required this.club, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final members =
        '${club.memberCount} ${club.memberCount == 1 ? 'member' : 'members'}';
    return Material(
      color: tokens.canvas,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.button),
        side: BorderSide(color: tokens.border),
      ),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(Radii.button),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: Space.md, vertical: Space.sm),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(club.name, style: context.typo.titleSmall),
                      Text(
                        club.subscriptionActive
                            ? '$members · Club plan active'
                            : '$members · Not subscribed',
                        style: context.typo.bodySmall.copyWith(
                          color: club.subscriptionActive
                              ? tokens.ink
                              : tokens.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: tokens.inkMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _JoinSection extends StatelessWidget {
  final List<Club> memberClubs;
  final bool busy;
  final VoidCallback onJoin;
  final void Function(Club) onOpen;

  const _JoinSection({
    required this.memberClubs,
    required this.busy,
    required this.onJoin,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
              container: true,
              header: true,
              child: Text('Part of a club?', style: context.typo.titleSmall)),
          const SizedBox(height: Space.xs),
          Text(
            'If your club has the Club plan, join with the code your organizer shared and get Premium at no cost.',
            style: context.typo.bodySmall.copyWith(color: tokens.inkMuted),
          ),
          for (final club in memberClubs) ...[
            const SizedBox(height: Space.sm),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(club.name, style: context.typo.titleSmall),
              subtitle: Text(
                club.subscriptionActive
                    ? 'Premium through this club'
                    : "This club isn't on the Club plan",
                style: context.typo.bodySmall.copyWith(color: tokens.inkMuted),
              ),
              trailing: Icon(Icons.chevron_right, color: tokens.inkMuted),
              onTap: () => onOpen(club),
            ),
          ],
          const SizedBox(height: Space.md),
          TregoButton(
            label: 'Join with a code',
            variant: TregoButtonVariant.secondary,
            size: TregoButtonSize.lg,
            fullWidth: true,
            loading: busy,
            onPressed: onJoin,
          ),
        ],
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  final String message;
  final Future<void> Function() onRetry;
  const _LoadError({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(Space.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message,
                  textAlign: TextAlign.center, style: context.typo.body),
              const SizedBox(height: Space.lg),
              TregoButton(
                  label: 'Try again',
                  size: TregoButtonSize.lg,
                  onPressed: onRetry),
            ],
          ),
        ),
      );
}

class _InlineError extends StatelessWidget {
  final String message;
  const _InlineError({required this.message});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: Space.lg, vertical: Space.xs),
        // Announced when it appears; the icon marks it as an error without
        // relying on colour alone (danger text is under 4.5:1 in light).
        child: Semantics(
          liveRegion: true,
          container: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                  child: Icon(Icons.error_outline,
                      size: 18, color: context.tokens.danger)),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Text(message,
                    style: context.typo.bodySmall
                        .copyWith(color: context.tokens.ink)),
              ),
            ],
          ),
        ),
      );
}

/// One-field dialog that returns the trimmed text, or null on cancel.
class _TextPromptDialog extends StatefulWidget {
  final String title;
  final String label;
  final String hint;
  final String action;
  final int minLength;
  final int maxLength;
  final bool upperCase;

  const _TextPromptDialog({
    required this.title,
    required this.label,
    required this.hint,
    required this.action,
    required this.minLength,
    required this.maxLength,
    this.upperCase = false,
  });

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _valid => _controller.text.trim().length >= widget.minLength;

  void _submit() {
    if (_valid) Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _controller,
          autofocus: true,
          maxLength: widget.maxLength,
          textCapitalization: widget.upperCase
              ? TextCapitalization.characters
              : TextCapitalization.words,
          // "e.g." and muted text so the example doesn't read as a value
          // already filled in.
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: 'e.g. ${widget.hint}',
            hintStyle: TextStyle(color: context.tokens.inkMuted),
          ),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: _valid ? _submit : null, child: Text(widget.action)),
        ],
      );
}
