import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../shared/theme/context_tokens.dart';
import '../shared/theme/trego_tokens.dart';
import '../tracker/record_preferences.dart';
import '../widgets/core/trego_app_bar.dart';
import '../widgets/core/trego_scaffold.dart';

class RecordingSettingsScreen extends StatelessWidget {
  const RecordingSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<RecordPreferences>();
    return TregoScaffold(
      appBar: const TregoAppBar(title: 'Recording'),
      body: ListView(
        children: [
          // An on/off setting is a switch, so its off state is visible too.
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: context.tokens.border)),
            ),
            child: SwitchListTile.adaptive(
              value: prefs.autoPauseEnabled,
              onChanged: prefs.setAutoPauseEnabled,
              activeTrackColor: context.tokens.brand,
              contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xs),
              title: Text('Auto-pause', style: context.typo.titleSmall),
              subtitle: Text(
                'Pauses when you stop moving; resumes when you start again',
                style: context.typo.bodySmall.copyWith(color: context.tokens.inkMuted),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
