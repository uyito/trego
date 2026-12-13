import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../billing/screens/plans_screen.dart';
import '../providers/app_state_provider.dart';
import '../shared/theme/context_tokens.dart';
import '../shared/theme/trego_tokens.dart';
import '../widgets/core/trego_app_bar.dart';
import '../widgets/core/trego_button.dart';
import '../widgets/core/trego_scaffold.dart';
import 'account_api.dart';

/// Deletes the signed-in account for good, as the App Store and Google Play
/// require apps with sign-up to offer. The user types DELETE to confirm.
class DeleteAccountScreen extends StatefulWidget {
  /// Injectable for tests; defaults to a real [AccountApi].
  final AccountApi? api;

  /// Runs after the server deletes the account. Defaults to signing out,
  /// which returns the app to the welcome screen.
  final Future<void> Function(BuildContext context)? onDeleted;

  /// Opens Plan & billing when a running plan blocks deletion.
  final void Function(BuildContext context)? onOpenBilling;

  /// Signs out when the server wants a fresh sign-in first.
  final void Function(BuildContext context)? onSignOut;

  const DeleteAccountScreen(
      {super.key,
      this.api,
      this.onDeleted,
      this.onOpenBilling,
      this.onSignOut});

  static const confirmWord = 'DELETE';

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  late final AccountApi _api = widget.api ?? AccountApi();
  final _confirm = TextEditingController();
  bool _deleting = false;
  AccountDeletionResult? _result;

  bool get _confirmed =>
      _confirm.text.trim().toUpperCase() == DeleteAccountScreen.confirmWord;

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (!_confirmed || _deleting) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _deleting = true;
      _result = null;
    });
    final result = await _api.deleteAccount();
    if (!mounted) return;
    if (result.outcome == AccountDeletionOutcome.deleted) {
      final onDeleted = widget.onDeleted ??
          (ctx) => ctx.read<AppStateProvider>().signOut();
      await onDeleted(context);
      // The account is gone either way; if sign-out didn't replace this
      // screen, go back to the first route rather than spin forever.
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
      return;
    }
    setState(() {
      _deleting = false;
      _result = result;
    });
  }

  String _errorText(AccountDeletionResult r) {
    switch (r.outcome) {
      case AccountDeletionOutcome.blocked:
        return r.message ??
            'Your account can\'t be deleted yet. Cancel your paid plan in '
                'Plan & billing first, then try again.';
      case AccountDeletionOutcome.signInAgain:
        return 'For your security, sign out and sign back in, then delete '
            'your account.';
      case AccountDeletionOutcome.failed:
      case AccountDeletionOutcome.deleted:
        return 'Your account wasn\'t deleted. Check your connection and '
            'try again.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final typo = context.typo;
    final result = _result;
    return TregoScaffold(
      appBar: const TregoAppBar(title: 'Delete account'),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.all(Space.lg),
              children: [
                Semantics(
                  header: true,
                  child: Text('This can\'t be undone', style: typo.title),
                ),
                const SizedBox(height: Space.sm),
                Text(
                  'Deleting your account removes your profile, workouts, '
                  'runs and routes, meals and pantry, posts, friends, and '
                  'any clubs you own. Members of clubs you own will lose '
                  'those clubs too. You\'ll be signed out on every device.',
                  style: typo.body.copyWith(color: tokens.ink),
                ),
                const SizedBox(height: Space.md),
                Text(
                  'If you pay for Trego, cancel your plan in Plan & billing '
                  'first so you aren\'t charged again.',
                  style: typo.body.copyWith(color: tokens.inkMuted),
                ),
                const SizedBox(height: Space.xl),
                TextField(
                  key: const Key('delete-account-confirm'),
                  controller: _confirm,
                  enabled: !_deleting,
                  autocorrect: false,
                  enableSuggestions: false,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _delete(),
                  decoration: InputDecoration(
                    labelText:
                        'Type ${DeleteAccountScreen.confirmWord} to confirm',
                    // The theme's label color is too dark to read on the dark
                    // background once the field has focus.
                    floatingLabelStyle: TextStyle(color: tokens.ink),
                    filled: true,
                    fillColor: tokens.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(Radii.button),
                      borderSide: BorderSide(color: tokens.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(Radii.button),
                      borderSide: BorderSide(color: tokens.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(Radii.button),
                      borderSide: BorderSide(color: tokens.danger, width: 2),
                    ),
                  ),
                ),
                if (result != null) ...[
                  const SizedBox(height: Space.md),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _errorText(result),
                      key: const Key('delete-account-error'),
                      style: typo.body.copyWith(color: tokens.danger),
                    ),
                  ),
                  if (result.outcome == AccountDeletionOutcome.signInAgain) ...[
                    const SizedBox(height: Space.sm),
                    TregoButton(
                      key: const Key('delete-account-sign-out'),
                      label: 'Sign out',
                      variant: TregoButtonVariant.secondary,
                      size: TregoButtonSize.lg,
                      fullWidth: true,
                      onPressed: () {
                        final signOut = widget.onSignOut ??
                            (ctx) => ctx.read<AppStateProvider>().signOut();
                        signOut(context);
                      },
                    ),
                  ],
                  if (result.outcome == AccountDeletionOutcome.blocked) ...[
                    const SizedBox(height: Space.sm),
                    TregoButton(
                      key: const Key('delete-account-billing'),
                      label: 'Open Plan & billing',
                      variant: TregoButtonVariant.secondary,
                      // lg: the md size is 44dp, under Android's 48dp.
                      size: TregoButtonSize.lg,
                      fullWidth: true,
                      onPressed: () {
                        final open = widget.onOpenBilling ??
                            (ctx) => Navigator.of(ctx).push(MaterialPageRoute(
                                builder: (_) => const PlansScreen()));
                        open(context);
                      },
                    ),
                  ],
                ],
                const SizedBox(height: Space.xl),
                TregoButton(
                  key: const Key('delete-account-submit'),
                  label: 'Delete my account',
                  variant: TregoButtonVariant.destructive,
                  size: TregoButtonSize.lg,
                  fullWidth: true,
                  loading: _deleting,
                  onPressed: _confirmed ? _delete : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
