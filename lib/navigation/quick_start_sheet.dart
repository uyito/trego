import 'package:flutter/material.dart';
import '../screens/record/record_flow.dart';
import '../shared/theme/context_tokens.dart';
import '../shared/theme/trego_tokens.dart';
import '../workouts/activity/activity_picker_screen.dart';
import '../workouts/workout_hub.dart';

/// What the user picked in the quick-start sheet.
enum QuickStartChoice { recordRun, logWorkout, plans }

/// Opens the sheet behind the center Record button and the Home "Start
/// Workout" button, then opens the matching screen.
///
/// Like Strava's Record and MyFitnessPal's "+", one button covers every way
/// to start: a GPS run, any other workout (lifting, sports, classes, or one
/// done earlier), or a training plan.
Future<void> showQuickStartSheet(BuildContext context) async {
  // A fast double tap must not stack two sheets: once the first sheet is
  // pushed, the caller's route is no longer the current one.
  if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
  final navigator = Navigator.of(context);
  final choice = await showModalBottomSheet<QuickStartChoice>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    // Lets the sheet grow past 9/16 of the screen and scroll, so it fits
    // small phones, landscape and large text.
    isScrollControlled: true,
    backgroundColor: context.tokens.surface,
    builder: (_) => const QuickStartSheet(),
  );
  if (choice == null) return;
  switch (choice) {
    case QuickStartChoice.recordRun:
      navigator.push(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const RecordFlow(),
      ));
    case QuickStartChoice.logWorkout:
      navigator.push(MaterialPageRoute(
        builder: (_) => const ActivityPickerScreen(),
      ));
    case QuickStartChoice.plans:
      navigator.push(
          MaterialPageRoute(builder: (_) => const WorkoutHub(initialIndex: 1)));
  }
}

class QuickStartSheet extends StatelessWidget {
  const QuickStartSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, Space.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
            child: Semantics(
              header: true,
              child: Text('Start a workout', style: context.typo.title),
            ),
          ),
          _Option(
            key: const Key('quick-start-run'),
            icon: Icons.directions_run,
            title: 'Record a run',
            subtitle: 'Live GPS for distance, pace and route',
            onTap: () => Navigator.of(context).pop(QuickStartChoice.recordRun),
          ),
          _Option(
            key: const Key('quick-start-log'),
            icon: Icons.fitness_center,
            title: 'Log a workout',
            subtitle: 'Lifting, sports, classes, or one you already did',
            onTap: () => Navigator.of(context).pop(QuickStartChoice.logWorkout),
          ),
          _Option(
            key: const Key('quick-start-plans'),
            icon: Icons.event_note,
            title: 'Follow a plan',
            subtitle: 'Pick a training plan and see today\'s session',
            onTap: () => Navigator.of(context).pop(QuickStartChoice.plans),
          ),
          Divider(color: tokens.border, height: Space.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            child: TextButton(
              key: const Key('quick-start-cancel'),
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                // Full ink, not muted: muted text on the grey fill read as a
                // disabled button.
                foregroundColor: tokens.ink,
                textStyle: context.typo.button,
              ),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _Option({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ListTile(
      minTileHeight: 64,
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg),
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: tokens.brand.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(Radii.compactCard),
        ),
        child: Icon(icon, color: tokens.brandText),
      ),
      title: Text(title,
          style: context.typo.titleSmall.copyWith(color: tokens.ink)),
      subtitle: Text(subtitle,
          style: context.typo.bodySmall.copyWith(color: tokens.inkMuted)),
      trailing: ExcludeSemantics(
        child: Icon(Icons.chevron_right, color: tokens.inkFaint),
      ),
      onTap: onTap,
    );
  }
}
