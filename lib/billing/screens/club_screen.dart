import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../providers/app_state_provider.dart';
import '../../shared/theme/context_tokens.dart';
import '../../shared/theme/trego_tokens.dart';
import '../../widgets/core/trego_app_bar.dart';
import '../../widgets/core/trego_button.dart';
import '../../widgets/core/trego_scaffold.dart';
import '../billing_messages.dart';
import '../billing_models.dart';
import '../billing_provider.dart';

/// One club: its plan, its join code (owner only), and leaving (members).
class ClubScreen extends StatefulWidget {
  final String clubId;
  const ClubScreen({super.key, required this.clubId});

  @override
  State<ClubScreen> createState() => _ClubScreenState();
}

class _ClubScreenState extends State<ClubScreen> {
  String? _busy;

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

  bool _dialogOpen = false;

  /// Asks before a step that can't be taken back. A second tap while the
  /// dialog is up, or while a step runs, does nothing.
  Future<bool> _confirm(String title, String body, String action) async {
    if (_busy != null || _dialogOpen) return false;
    _dialogOpen = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(action)),
        ],
      ),
    );
    _dialogOpen = false;
    return (ok ?? false) && mounted;
  }

  @override
  Widget build(BuildContext context) {
    final billing = context.watch<BillingProvider>();
    final club = billing.clubs.where((c) => c.id == widget.clubId).firstOrNull;
    return TregoScaffold(
      appBar: TregoAppBar(title: club?.name ?? 'Club'),
      body: club == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(Space.xl),
                child: Text("You're no longer in this club.",
                    style: context.typo.body),
              ),
            )
          : _body(context, billing, club),
    );
  }

  Widget _body(BuildContext context, BillingProvider billing, Club club) {
    final tokens = context.tokens;
    final membership = billing.subscription?.clubs
        .where((c) => c.clubId == club.id)
        .firstOrNull;
    final sub = membership?.subscription;
    final active = sub?.active ?? club.subscriptionActive;
    final price = billing.plan(PlanIds.club);
    final members =
        '${club.memberCount} ${club.memberCount == 1 ? 'member' : 'members'}';
    final waitingForThisClub = billing.pending?.clubId == club.id;

    String planLine;
    if (!active) {
      planLine = club.isOwner
          ? 'Not on the Club plan yet. Subscribe to give every member Premium.'
          : "This club isn't on the Club plan, so it doesn't include Premium.";
    } else if (sub?.pastDue ?? false) {
      planLine = "The club's last payment didn't go through.";
    } else if (sub?.cancelAtPeriodEnd ?? false) {
      planLine =
          'Club plan active until it ends at the close of this billing period.';
    } else {
      planLine = 'Club plan active. Every member has Premium.';
    }

    return ListView(
      padding: const EdgeInsets.all(Space.lg),
      children: [
        Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            // Each line is its own screen-reader stop, read top to bottom.
            child: Semantics(
              explicitChildNodes: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                      club.isOwner
                          ? 'You own this club · $members'
                          : 'Member · $members',
                      style: context.typo.bodySmall
                          .copyWith(color: tokens.inkMuted)),
                  const SizedBox(height: Space.lg),
                  Semantics(
                      container: true,
                      header: true,
                      child: Text('Plan', style: context.typo.titleSmall)),
                  const SizedBox(height: Space.xs),
                  Text(planLine,
                      style: context.typo.body.copyWith(
                          color: active ? tokens.ink : tokens.inkMuted)),
                  if (club.isOwner) ...[
                    const SizedBox(height: Space.md),
                    if (active)
                      TregoButton(
                        label: 'Manage club billing',
                        variant: TregoButtonVariant.secondary,
                        size: TregoButtonSize.lg,
                        fullWidth: true,
                        loading: _busy == 'portal',
                        onPressed: () => _run('portal',
                            () => billing.openPortal(clubId: club.id)),
                      )
                    else
                      TregoButton(
                        label: price?.available == false
                            ? 'Club plan not available yet'
                            : 'Subscribe for ${price?.priceLabel ?? r'$99'}${price?.intervalLabel ?? '/month'}',
                        size: TregoButtonSize.lg,
                        fullWidth: true,
                        loading: _busy == 'checkout',
                        onPressed:
                            price?.available == false || billing.awaitingPayment
                                ? null
                                : () => _run(
                                    'checkout',
                                    () => billing.checkout(PlanIds.club,
                                        clubId: club.id)),
                      ),
                    if (waitingForThisClub) ...[
                      const SizedBox(height: Space.sm),
                      Semantics(
                        liveRegion: true,
                        child: Text('Waiting for the payment to be confirmed…',
                            style: context.typo.bodySmall
                                .copyWith(color: tokens.inkMuted)),
                      ),
                    ],
                    const SizedBox(height: Space.xl),
                    Semantics(
                        container: true,
                        header: true,
                        child:
                            Text('Join code', style: context.typo.titleSmall)),
                    const SizedBox(height: Space.xs),
                    Text(
                        'Share this code so members can join from Plans → Join with a code.',
                        style: context.typo.bodySmall
                            .copyWith(color: tokens.inkMuted)),
                    const SizedBox(height: Space.sm),
                    _JoinCode(
                      code: club.joinCode ?? '—',
                      onCopy: club.joinCode == null
                          ? null
                          : () async {
                              await Clipboard.setData(
                                  ClipboardData(text: club.joinCode!));
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('Join code copied')));
                            },
                    ),
                    const SizedBox(height: Space.sm),
                    TregoButton(
                      label: 'Change code',
                      size: TregoButtonSize.lg,
                      variant: TregoButtonVariant.ghost,
                      loading: _busy == 'rotate',
                      onPressed: () async {
                        final ok = await _confirm(
                          'Change the join code?',
                          'The current code will stop working. People already in the club stay in.',
                          'Change code',
                        );
                        if (ok) {
                          await _run(
                              'rotate', () => billing.rotateJoinCode(club.id));
                        }
                      },
                    ),
                  ] else ...[
                    const SizedBox(height: Space.xl),
                    TregoButton(
                      label: 'Leave club',
                      variant: TregoButtonVariant.destructive,
                      size: TregoButtonSize.lg,
                      fullWidth: true,
                      loading: _busy == 'leave',
                      onPressed: () async {
                        final uid = context
                            .read<AppStateProvider>()
                            .user?['uid'] as String?;
                        final ok = await _confirm(
                          'Leave ${club.name}?',
                          active
                              ? "You'll lose the Premium this club gives you."
                              : 'You can rejoin with a new code.',
                          'Leave',
                        );
                        if (!ok || !context.mounted) return;
                        if (uid == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Please sign in again.')));
                          return;
                        }
                        final navigator = Navigator.of(context);
                        await _run('leave', () async {
                          await billing.leaveClub(club.id, uid);
                          if (mounted) navigator.pop();
                        });
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _JoinCode extends StatelessWidget {
  final String code;
  final VoidCallback? onCopy;
  const _JoinCode({required this.code, required this.onCopy});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
      decoration: BoxDecoration(
        color: tokens.surfaceSunken,
        borderRadius: BorderRadius.circular(Radii.button),
        border: Border.all(color: tokens.border),
      ),
      child: Row(
        children: [
          Expanded(
            // 48 high: the text can be long-pressed to select it.
            child: MergeSemantics(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SelectableText(
                    code,
                    style: context.typo.title.copyWith(
                        letterSpacing: 3,
                        fontFeatures: const [FontFeature.tabularFigures()]),
                    semanticsLabel: 'Join code ${code.split('').join(' ')}',
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: onCopy,
            tooltip: 'Copy join code',
            icon: const Icon(Icons.copy),
          ),
        ],
      ),
    );
  }
}
