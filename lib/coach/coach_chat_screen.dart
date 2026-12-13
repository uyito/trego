import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../billing/billing_provider.dart';
import '../billing/premium_gate.dart';
import '../billing/screens/plans_screen.dart';
import '../shared/theme/context_tokens.dart';
import '../shared/theme/trego_tokens.dart';
import '../widgets/core/trego_app_bar.dart';
import '../widgets/core/trego_button.dart';
import '../widgets/core/trego_scaffold.dart';
import 'coach_api.dart';

/// One-on-one chat with the AI coach (Premium).
///
/// The server answers each question on its own, from the user's profile and
/// recent progress, and keeps no history; the transcript here lives only
/// while the screen is open.
class CoachChatScreen extends StatelessWidget {
  const CoachChatScreen({super.key, this.api});

  /// Defaults to a [CoachApi] on the app's API client. Tests pass a fake.
  final CoachApi? api;

  @override
  Widget build(BuildContext context) {
    return TregoScaffold(
      appBar: const TregoAppBar(title: 'Ask your coach'),
      body: PremiumGate(
        feature: 'Coach chat',
        child: CoachChat(api: api ?? CoachApi()),
      ),
    );
  }
}

/// Questions people can start from; tapping one fills the field.
const coachSuggestions = [
  'Plan 3 strength days for this week',
  'What should I eat after a long run?',
  'How do I recover faster between workouts?',
];

enum _Role { you, coach }

class _Message {
  final _Role role;
  final String text;
  const _Message(this.role, this.text);
}

/// The chat itself, without the app bar or Premium check.
class CoachChat extends StatefulWidget {
  const CoachChat({super.key, required this.api});

  final CoachApi api;

  @override
  State<CoachChat> createState() => _CoachChatState();
}

class _CoachChatState extends State<CoachChat> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final _scrollController = ScrollController();
  final _messages = <_Message>[];
  bool _sending = false;
  CoachResult? _problem;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onTextChanged() => setState(() {});

  bool get _canSend {
    final text = _controller.text.trim();
    return !_sending && text.isNotEmpty && text.length <= CoachApi.maxLength;
  }

  Future<void> _send() async {
    if (!_canSend) return;
    final text = _controller.text.trim();
    setState(() {
      _messages.add(_Message(_Role.you, text));
      _sending = true;
      _problem = null;
    });
    _controller.clear();
    _scrollToEnd();

    final result = await widget.api.ask(text);
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (result.outcome == CoachOutcome.answered) {
        _messages.add(_Message(_Role.coach, result.text!));
      } else {
        // Not answered: take the question back off the list and put it back
        // in the field, so nothing typed is lost and retrying is one tap.
        _messages.removeLast();
        if (_controller.text.isEmpty) {
          _controller.value = TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          );
        }
        _problem = result;
      }
    });
    if (result.outcome == CoachOutcome.premiumRequired) {
      // The plan changed on the server; refreshing lets the Premium gate
      // show the plans instead of this chat.
      context.read<BillingProvider>().refresh();
    }
    _scrollToEnd();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final end = _scrollController.position.maxScrollExtent;
      if (MediaQuery.of(context).disableAnimations) {
        _scrollController.jumpTo(end);
      } else {
        _scrollController.animateTo(end,
            duration: Motion.defaultD, curve: Motion.defaultCurve);
      }
    });
  }

  void _useSuggestion(String text) {
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          children: [
            Expanded(
              child: _messages.isEmpty && !_sending
                  ? _EmptyState(onSuggestion: _useSuggestion)
                  : _buildTranscript(context),
            ),
            if (_problem != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    Space.lg, Space.sm, Space.lg, 0),
                child: _ProblemPanel(
                  result: _problem!,
                  onRetry: _canSend ? _send : null,
                ),
              ),
            _buildComposer(context),
          ],
        ),
      ),
    );
  }

  Widget _buildTranscript(BuildContext context) {
    final lastCoach = _messages.lastIndexWhere((m) => m.role == _Role.coach);
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(Space.lg),
      itemCount: _messages.length + (_sending ? 1 : 0),
      itemBuilder: (context, i) {
        if (i == _messages.length) return const _Thinking();
        return _Bubble(
          message: _messages[i],
          // Only the newest answer is read out as it arrives.
          announce: i == lastCoach && i == _messages.length - 1,
        );
      },
    );
  }

  Widget _buildComposer(BuildContext context) {
    final tokens = context.tokens;
    final length = _controller.text.trim().length;
    final tooLong = length > CoachApi.maxLength;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.button),
          borderSide: BorderSide(color: color),
        );
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Shortcuts(
                // Enter sends on a hardware keyboard; Shift+Enter adds a line.
                shortcuts: const {
                  SingleActivator(LogicalKeyboardKey.enter): _SendIntent(),
                  SingleActivator(LogicalKeyboardKey.numpadEnter):
                      _SendIntent(),
                },
                child: Actions(
                  actions: {
                    _SendIntent:
                        _SendAction(controller: _controller, onSend: _send),
                  },
                  child: TextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: 5,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    style: context.typo.body.copyWith(color: tokens.ink),
                    decoration: InputDecoration(
                      labelText: 'Message your coach',
                      labelStyle:
                          context.typo.body.copyWith(color: tokens.inkMuted),
                      filled: true,
                      fillColor: tokens.surface,
                      border: border(tokens.border),
                      enabledBorder:
                          border(tooLong ? tokens.danger : tokens.border),
                      focusedBorder:
                          border(tooLong ? tokens.danger : tokens.brand),
                      // Counter only near the limit, so it isn't noise.
                      counterText: length > CoachApi.maxLength - 200
                          ? '$length / ${CoachApi.maxLength}'
                          : null,
                      counterStyle: context.typo.body.copyWith(
                          color: tooLong ? tokens.danger : tokens.inkMuted),
                      errorText: tooLong
                          ? 'Keep it to ${CoachApi.maxLength} characters or fewer'
                          : null,
                      errorStyle:
                          context.typo.body.copyWith(color: tokens.danger),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: Space.sm),
            Padding(
              // Line the button up with the field, not its counter.
              padding: EdgeInsets.only(
                  bottom: (tooLong || length > CoachApi.maxLength - 200)
                      ? 24
                      : 4),
              child: IconButton.filled(
                tooltip: 'Send',
                constraints:
                    const BoxConstraints.tightFor(width: 48, height: 48),
                style: IconButton.styleFrom(
                  backgroundColor: tokens.brand,
                  foregroundColor: tokens.onBrand,
                  disabledBackgroundColor: tokens.surfaceSunken,
                  disabledForegroundColor: tokens.inkMuted,
                ),
                onPressed: _canSend ? _send : null,
                icon: const Icon(Icons.send),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SendIntent extends Intent {
  const _SendIntent();
}

class _SendAction extends Action<_SendIntent> {
  _SendAction({required this.controller, required this.onSend});

  final TextEditingController controller;
  final VoidCallback onSend;

  // While an input method is composing (e.g. Japanese or Chinese), Enter
  // confirms the text; leave it to the field.
  @override
  bool isEnabled(_SendIntent intent) => !controller.value.composing.isValid;

  @override
  Object? invoke(_SendIntent intent) {
    onSend();
    return null;
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onSuggestion});

  final ValueChanged<String> onSuggestion;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
              child: Icon(Icons.forum_outlined, size: 40, color: tokens.brand)),
          const SizedBox(height: Space.md),
          Semantics(
            header: true,
            container: true,
            child: Text('Ask about training, food or recovery',
                style: context.typo.title.copyWith(color: tokens.ink)),
          ),
          const SizedBox(height: Space.sm),
          Text(
            'Your coach answers each question on its own, using your '
            'profile and recent progress. This chat isn\'t saved when you '
            'leave.',
            style: context.typo.body.copyWith(color: tokens.inkMuted),
          ),
          const SizedBox(height: Space.sm),
          Text(
            'Coach answers aren\'t medical advice. For pain, an injury or a '
            'health condition, check with a doctor.',
            style: context.typo.body.copyWith(color: tokens.inkMuted),
          ),
          const SizedBox(height: Space.xl),
          Text('Try one',
              style: context.typo.titleSmall.copyWith(color: tokens.ink)),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final s in coachSuggestions)
                ActionChip(
                  label: Text(s,
                      style: context.typo.body.copyWith(color: tokens.ink)),
                  backgroundColor: tokens.surface,
                  side: BorderSide(color: tokens.border),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onPressed: () => onSuggestion(s),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.announce});

  final _Message message;
  final bool announce;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final mine = message.role == _Role.you;
    final background = mine ? tokens.brand : tokens.surface;
    final foreground = mine ? tokens.onBrand : tokens.ink;
    final style = context.typo.body.copyWith(color: foreground);
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: 0.85,
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Align(
            alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
            child: Semantics(
              container: true,
              liveRegion: announce,
              label: mine ? 'You said' : 'Coach said',
              child: Container(
                // Answers take a long press to select, so keep them a full
                // 48dp target even when one line.
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(
                    horizontal: Space.lg, vertical: Space.md),
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(Radii.compactCard),
                  border: mine ? null : Border.all(color: tokens.border),
                ),
                // Answers can be copied; questions are already the user's.
                child: mine
                    ? Text(message.text, style: style)
                    : SelectableText(message.text, style: style),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Thinking extends StatelessWidget {
  const _Thinking();

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.md),
        child: Row(
          children: [
            ExcludeSemantics(
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: tokens.inkMuted),
              ),
            ),
            const SizedBox(width: Space.sm),
            Text('Coach is thinking…',
                style: context.typo.body.copyWith(color: tokens.inkMuted)),
          ],
        ),
      ),
    );
  }
}

class _ProblemPanel extends StatelessWidget {
  const _ProblemPanel({required this.result, required this.onRetry});

  final CoachResult result;
  final VoidCallback? onRetry;

  static String messageFor(CoachResult r) {
    switch (r.outcome) {
      case CoachOutcome.premiumRequired:
        return 'Coach chat is part of Premium, and this account doesn\'t '
            'have it right now.';
      case CoachOutcome.profileMissing:
        return 'Set up your fitness profile first, so your coach can tailor '
            'its answers.';
      case CoachOutcome.signInAgain:
        return 'Your sign-in has expired. Sign out and back in to keep '
            'chatting.';
      case CoachOutcome.invalid:
        return r.text ??
            'Keep your message to ${CoachApi.maxLength} characters or fewer.';
      case CoachOutcome.failed:
      case CoachOutcome.answered:
        return 'Your coach couldn\'t answer just now. Your message is still '
            'in the box, so you can try again.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final Widget? action = switch (result.outcome) {
      CoachOutcome.premiumRequired => TregoButton(
          label: 'See plans',
          variant: TregoButtonVariant.secondary,
          size: TregoButtonSize.lg,
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const PlansScreen()),
          ),
        ),
      CoachOutcome.failed => TregoButton(
          label: 'Try again',
          variant: TregoButtonVariant.secondary,
          size: TregoButtonSize.lg,
          onPressed: onRetry,
        ),
      _ => null,
    };
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(Radii.button),
          border: Border.all(color: tokens.danger),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                    child: Icon(Icons.error_outline, color: tokens.danger)),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text(messageFor(result),
                      style: context.typo.body.copyWith(color: tokens.ink)),
                ),
              ],
            ),
            if (action != null) ...[
              const SizedBox(height: Space.md),
              action,
            ],
          ],
        ),
      ),
    );
  }
}
