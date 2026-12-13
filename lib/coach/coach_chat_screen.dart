import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/semantics.dart' show SemanticsBinding;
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
  final _newestAnswerKey = GlobalKey();
  bool _sending = false;
  bool _reconnectBoxWhenAnswered = false;
  CoachResult? _problem;

  /// The question that failed while something else was being typed. Null
  /// when the failed question went back into the box instead.
  String? _failedQuestion;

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
    _controller.clear();
    // An earlier question that failed while this one was being typed goes
    // back in the now empty box, so sending something new never loses it.
    final earlier = _failedQuestion;
    if (earlier != null) {
      _controller.value = TextEditingValue(
        text: earlier,
        selection: TextSelection.collapsed(offset: earlier.length),
      );
    }
    await _ask(text);
  }

  /// For the Send and Try again buttons (Enter never leaves the box).
  ///
  /// On phones the box simply keeps focus, so the next question can be typed
  /// straight away.
  ///
  /// On the web, with the screen reader layer on, pressing a button moves the
  /// browser's focus off the box. When the button then turns off, the app puts
  /// its own focus back on the box, but the browser's typing stays cut off:
  /// the box looks ready and takes no keys, even when clicked (seen in browser
  /// QA). Taking focus back at the moment of the press came too early, so the
  /// box is reconnected once the coach has replied, see [_reconnectBox].
  /// Without the screen reader layer nothing is cut off, so nothing is done:
  /// on a phone's browser a refocus without a tap could close the keyboard.
  void _focusAfterButton() {
    if (!kIsWeb) {
      _focusNode.requestFocus();
    } else if (SemanticsBinding.instance.semanticsEnabled) {
      _reconnectBoxWhenAnswered = true;
    }
  }

  /// Letting go of the box's focus and taking it back on the next frame makes
  /// the web build hand the browser's typing back to the box, the same as
  /// clicking somewhere else and then on the box. Only used on the web.
  void _reconnectBox() {
    // Never cut off a word an input method (Japanese, Chinese...) is still
    // putting together; the box was still connected if one is under way.
    if (!_focusNode.hasFocus || _controller.value.composing.isValid) return;
    _focusNode.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  void _sendFromButton() {
    _focusAfterButton();
    _send();
  }

  void _retryFromButton() {
    _focusAfterButton();
    _retryFailed();
  }

  /// Resends the question that failed, exactly as it was, leaving whatever
  /// has been typed since in the box.
  Future<void> _retryFailed() async {
    final text = _failedQuestion;
    if (_sending || text == null) return;
    await _ask(text);
  }

  Future<void> _ask(String text) async {
    setState(() {
      _messages.add(_Message(_Role.you, text));
      _sending = true;
      _problem = null;
      _failedQuestion = null;
    });
    _scrollToNewest();

    final result = await widget.api.ask(text);
    if (!mounted) return;
    final answered = result.outcome == CoachOutcome.answered;
    setState(() {
      _sending = false;
      if (answered) {
        _messages.add(_Message(_Role.coach, result.text!));
      } else {
        // Not answered: take the question back off the list so nothing is
        // lost. If the box is empty, put the question back there. If
        // something has been typed since, leave it untouched (so an input
        // method mid-word keeps its state) and keep the question on the
        // panel, where Try again resends exactly that.
        _messages.removeLast();
        if (_controller.text.trim().isEmpty) {
          _controller.value = TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          );
        } else {
          _failedQuestion = text;
        }
        _problem = result;
      }
    });
    if (_reconnectBoxWhenAnswered) {
      _reconnectBoxWhenAnswered = false;
      _reconnectBox();
    }
    if (result.outcome == CoachOutcome.premiumRequired) {
      // The plan changed on the server; refreshing lets the Premium gate
      // show the plans instead of this chat.
      context.read<BillingProvider>().refresh();
    }
    _scrollToNewest(showStartOfAnswer: answered);
  }

  /// The list is reversed, so offset 0 is the newest item. A long answer
  /// is shown from its first line instead of its last.
  void _scrollToNewest({bool showStartOfAnswer = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final animate = !MediaQuery.of(context).disableAnimations;
      final answer = _newestAnswerKey.currentContext;
      final viewport = _scrollController.position.viewportDimension;
      final answerHeight = answer?.size?.height ?? 0;
      if (showStartOfAnswer && answer != null && answerHeight > viewport) {
        Scrollable.ensureVisible(
          answer,
          // In a reversed list, 1.0 puts the answer's top at the top.
          alignment: 1.0,
          duration: animate ? Motion.defaultD : Duration.zero,
          curve: Motion.defaultCurve,
        );
      } else if (animate) {
        _scrollController.animateTo(0,
            duration: Motion.defaultD, curve: Motion.defaultCurve);
      } else {
        _scrollController.jumpTo(0);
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
    final problem = _problem == null
        ? null
        : _ProblemPanel(
            result: _problem!,
            failedQuestion: _failedQuestion,
            onRetry: _failedQuestion != null
                ? (_sending ? null : _retryFromButton)
                : (_canSend ? _sendFromButton : null),
          );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          children: [
            // The problem panel scrolls with the chat, so a short screen
            // with the keyboard up never runs out of room.
            Expanded(
              child: _messages.isEmpty && !_sending
                  ? _EmptyState(onSuggestion: _useSuggestion, problem: problem)
                  : _buildTranscript(context, problem),
            ),
            _buildComposer(context),
          ],
        ),
      ),
    );
  }

  Widget _buildTranscript(BuildContext context, Widget? problem) {
    final lastCoach = _messages.lastIndexWhere((m) => m.role == _Role.coach);
    // Newest first, drawn bottom-up, so the newest stays in view when the
    // keyboard opens.
    final items = <Widget>[
      if (problem != null)
        Padding(
            padding: const EdgeInsets.only(bottom: Space.md), child: problem),
      if (_sending) const _Thinking(),
      for (var i = _messages.length - 1; i >= 0; i--)
        _Bubble(
          key: i == lastCoach ? _newestAnswerKey : null,
          message: _messages[i],
          // Only the newest answer is read out as it arrives.
          announce: i == lastCoach && i == _messages.length - 1,
        ),
    ];
    return ListView(
      controller: _scrollController,
      reverse: true,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(Space.lg),
      children: items,
    );
  }

  Widget _buildComposer(BuildContext context) {
    final tokens = context.tokens;
    final length = _controller.text.trim().length;
    final tooLong = length > CoachApi.maxLength;
    final nearLimit = length > CoachApi.maxLength - 200;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.button),
          borderSide: BorderSide(color: color),
        );
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Shortcuts(
                    // Enter sends on a hardware keyboard; Shift+Enter adds a
                    // line.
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
                          hintText: 'Message your coach',
                          hintStyle: context.typo.body
                              .copyWith(color: tokens.inkMuted),
                          filled: true,
                          fillColor: tokens.surface,
                          border: border(tokens.border),
                          enabledBorder:
                              border(tooLong ? tokens.danger : tokens.border),
                          focusedBorder:
                              border(tooLong ? tokens.danger : tokens.brand),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: Space.sm),
                IconButton.filled(
                  tooltip: 'Send',
                  constraints:
                      const BoxConstraints.tightFor(width: 48, height: 48),
                  style: IconButton.styleFrom(
                    backgroundColor: tokens.brand,
                    foregroundColor: tokens.onBrand,
                    disabledBackgroundColor: tokens.surfaceSunken,
                    disabledForegroundColor: tokens.inkMuted,
                  ),
                  onPressed: _canSend ? _sendFromButton : null,
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
            // Counter only near the limit, so it isn't noise.
            if (nearLimit)
              Padding(
                padding: const EdgeInsets.only(top: Space.xs),
                child: Semantics(
                  liveRegion: tooLong,
                  child: Text(
                    tooLong
                        ? '$length / ${CoachApi.maxLength}. Keep it to '
                            '${CoachApi.maxLength} characters or fewer.'
                        : '$length / ${CoachApi.maxLength}',
                    style: context.typo.body.copyWith(
                        color: tooLong ? tokens.danger : tokens.inkMuted),
                  ),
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
  const _EmptyState({required this.onSuggestion, this.problem});

  final ValueChanged<String> onSuggestion;

  /// Shown above the intro when the first question failed.
  final Widget? problem;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Space.xl),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (problem != null) ...[problem!, const SizedBox(height: Space.xl)],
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
                // A chip carries a selected state, which the web reads out
                // as a checkbox; these only fill the box, so they are
                // announced as plain buttons.
                Semantics(
                  container: true,
                  button: true,
                  focusable: true,
                  label: s,
                  onTap: () => onSuggestion(s),
                  excludeSemantics: true,
                  child: ActionChip(
                    label: Text(s,
                        style: context.typo.body.copyWith(color: tokens.ink)),
                    backgroundColor: tokens.surface,
                    side: BorderSide(color: tokens.border),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    onPressed: () => onSuggestion(s),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({super.key, required this.message, required this.announce});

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
              // One node with the whole message, so a screen reader (and the
              // live region on a new answer) reads the words, not just who
              // spoke; a selectable text field would otherwise be its own node.
              label: '${mine ? 'You said' : 'Coach said'}: ${message.text}',
              excludeSemantics: true,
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
  const _ProblemPanel(
      {required this.result, required this.onRetry, this.failedQuestion});

  final CoachResult result;
  final VoidCallback? onRetry;
  final String? failedQuestion;

  static String messageFor(CoachResult r, {String? failedQuestion}) {
    final base = _baseMessage(r, failedQuestion: failedQuestion);
    if (failedQuestion == null || r.outcome == CoachOutcome.failed) {
      return base;
    }
    return '$base "${_preview(failedQuestion)}" wasn\'t sent. It goes back '
        'in the box when you send what you\'re typing.';
  }

  static String _baseMessage(CoachResult r, {String? failedQuestion}) {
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
        if (failedQuestion != null) {
          return 'Your coach couldn\'t answer "${_preview(failedQuestion)}" '
              'just now. Wait a moment, then Try again sends it as it was. '
              'What you\'re typing stays in the box.';
        }
        return 'Your coach couldn\'t answer just now. Your message is still '
            'in the box, so you can wait a moment and try again.';
    }
  }

  static String _preview(String text) {
    final oneLine = text.replaceAll(RegExp(r'\s+'), ' ');
    final chars = oneLine.characters;
    return chars.length <= 60 ? oneLine : '${chars.take(57)}…';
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
                  child: Text(
                      messageFor(result, failedQuestion: failedQuestion),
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
