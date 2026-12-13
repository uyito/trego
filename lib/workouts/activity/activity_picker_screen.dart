import 'package:flutter/material.dart';

import '../../shared/theme/context_tokens.dart';
import '../../shared/theme/trego_tokens.dart';
import '../../widgets/core/section_head.dart';
import '../../widgets/core/trego_app_bar.dart';
import '../../widgets/core/trego_scaffold.dart';
import 'activity.dart';
import 'activity_library.dart';
import 'log_activity_screen.dart';
import 'workout_service.dart';

/// Browse activities grouped by category, with a search field on top
/// (Strong and Hevy put search first); tapping one opens the log form.
class ActivityPickerScreen extends StatefulWidget {
  final WorkoutService? service;

  /// When true the picker is hosted inside another screen (e.g. a tab in
  /// WorkoutHub) and renders without its own app bar.
  final bool embedded;

  const ActivityPickerScreen({super.key, this.service, this.embedded = false});

  @override
  State<ActivityPickerScreen> createState() => _ActivityPickerScreenState();
}

class _ActivityPickerScreenState extends State<ActivityPickerScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Activity a) =>
      _query.isEmpty || a.name.toLowerCase().contains(_query);

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final typo = context.typo;
    final sections = [
      for (final c in activityCategories())
        (c, activitiesInCategory(c).where(_matches).toList()),
    ].where((s) => s.$2.isNotEmpty).toList();

    return TregoScaffold(
      appBar: widget.embedded ? null : const TregoAppBar(title: 'Log Activity'),
      body: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.only(bottom: Space.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding:
                    const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, 0),
                child: TextField(
                  key: const Key('activity-search'),
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onChanged: (v) =>
                      setState(() => _query = v.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: 'Search activities',
                    hintStyle: typo.body.copyWith(color: tokens.inkMuted),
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
                      borderSide: BorderSide(color: tokens.brand, width: 2),
                    ),
                    prefixIcon: Icon(Icons.search, color: tokens.inkMuted),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: Icon(Icons.close, color: tokens.inkMuted),
                            onPressed: () => setState(() {
                              _search.clear();
                              _query = '';
                            }),
                          ),
                  ),
                ),
              ),
              if (sections.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(Space.xl),
                  child: Text(
                    'No activity matches "${_search.text.trim()}". '
                    'Try another word.',
                    key: const Key('activity-search-empty'),
                    textAlign: TextAlign.center,
                    style: typo.body.copyWith(color: tokens.inkMuted),
                  ),
                ),
              for (final (c, items) in sections) ...[
                SectionHead(label: c),
                for (final a in items)
                  ListTile(
                    key: Key('activity-${a.id}'),
                    title: Text(a.name, style: typo.body),
                    trailing: Icon(Icons.chevron_right, color: tokens.inkFaint),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => LogActivityScreen(
                            activity: a, service: widget.service),
                      ),
                    ),
                  ),
              ],
            ],
          )),
    );
  }
}
