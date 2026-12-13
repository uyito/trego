import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:trego/achievements/achievement_model.dart';
import 'achievement_progress.dart';

class AchievementService {
  AchievementService({FirebaseFirestore? firestore}) : _firestoreOverride = firestore;

  final FirebaseFirestore? _firestoreOverride;
  FirebaseFirestore get _firestore => _firestoreOverride ?? FirebaseFirestore.instance;

  /// Users with a check in flight, so overlapping triggers (a run save right
  /// after app start, say) don't run two checks at once.
  static final Set<String> _checking = {};

  /// Users who triggered again while their check was running; the running
  /// check goes round once more so the newest save is counted.
  static final Set<String> _rerun = {};

  /// Fire-and-forget check after the user saves a run, logs a day or
  /// completes a workout. Never throws.
  static void checkSoon(String? userId) {
    if (userId == null || userId.isEmpty) return;
    AchievementService().checkAndAwardAchievements(userId).catchError((Object e) {
      debugPrint('Achievement check failed: $e');
      return <Achievement>[];
    });
  }

  /// Earned achievements merged with the rest of the predefined list, each
  /// unearned one carrying its current progress.
  Future<List<Achievement>> getUserAchievements(String userId) async {
    try {
      final earned = await _loadEarned(userId);
      final stats = await loadStats(userId);
      return [
        for (final predefined in predefinedAchievements)
          earned[predefined.id] ?? _withProgress(predefined, measure(predefined, stats)),
      ];
    } catch (e) {
      debugPrint('Error loading achievements: $e');
      return predefinedAchievements;
    }
  }

  Achievement _withProgress(Achievement a, AchievementMeasure m) =>
      a.copyWith(progress: m.progress, currentValue: m.currentValue);

  Future<Map<String, Achievement>> _loadEarned(String userId) async {
    final snap = await _firestore
        .collection('users')
        .doc(userId)
        .collection('achievements')
        .get();
    return {
      for (final doc in snap.docs)
        doc.id: Achievement.fromMap({...doc.data(), 'id': doc.id, 'isEarned': true}),
    };
  }

  /// Achievements measured from runs; their stats need the run history.
  static const runAchievementIds = {
    'first_run', '5k_runner', '10k_runner', 'marathon_ready', 'speed_demon',
  };

  /// Reads everything the predefined achievements need, once. Each source is
  /// read on its own, so one failing read only leaves its badges at zero.
  /// Pass [includeRuns] false to skip the run history (all run badges earned).
  Future<AchievementStats> loadStats(String userId, {bool includeRuns = true}) async {
    final user = _firestore.collection('users').doc(userId);
    final today = DateTime.now();

    Future<T?> read<T>(String what, Future<T> Function() f) async {
      try {
        return await f();
      } catch (e) {
        debugPrint('Achievement stats: reading $what failed: $e');
        return null;
      }
    }

    final runsSnap = includeRuns ? read('runs', () => user.collection('runs').get()) : null;
    final workoutsSnap = read('workouts',
        // A completion still waiting to sync has a pending server timestamp;
        // use the local estimate so it counts toward today's streak.
        () => user.collection('workoutPlan').where('completed', isEqualTo: true).get(
            const GetOptions(serverTimestampBehavior: ServerTimestampBehavior.estimate)));
    final logsSnap = read(
        'logs',
        () => user
            .collection('logs')
            .where(FieldPath.documentId,
                isGreaterThanOrEqualTo: dateKey(daysBefore(today, dailyLogWindowDays)))
            .where(FieldPath.documentId, isLessThanOrEqualTo: dateKey(today))
            .get());

    final runDocs = (await runsSnap)?.docs ?? const [];
    final workoutDocs = (await workoutsSnap)?.docs ?? const [];
    final logDocs = (await logsSnap)?.docs ?? const [];

    final completions = <DateTime>[
      for (final d in workoutDocs)
        if (d.data()['completedAt'] is Timestamp)
          (d.data()['completedAt'] as Timestamp).toDate(),
    ];

    return AchievementStats(
      runs: [
        for (final d in runDocs)
          if (runStatFromMap(d.data()) case final RunStat r) r,
      ],
      workoutStreakDays: workoutStreakFrom(completions, today),
      completedWorkouts: workoutDocs.length,
      dailyLogs: {for (final d in logDocs) d.id: d.data()},
      today: today,
    );
  }

  /// Writes an earned achievement unless it is already there. `isNew: true`
  /// makes the in-app alert and notification fire (RealtimeNotificationManager
  /// listens for it). Returns false if it was already earned.
  Future<bool> awardAchievement(String userId, Achievement achievement) async {
    final ref = _firestore
        .collection('users')
        .doc(userId)
        .collection('achievements')
        .doc(achievement.id);
    return _firestore.runTransaction<bool>((tx) async {
      final existing = await tx.get(ref);
      if (existing.exists) return false;
      tx.set(ref, {
        ...achievement.toMap(),
        'earnedAt': DateTime.now().toIso8601String(),
        'isEarned': true,
        'isNew': true,
        'badgeIcon': achievement.icon,
        'progress': '100%',
      });
      return true;
    });
  }

  /// Awards every predefined achievement the user now meets and hasn't
  /// earned yet. Returns the newly awarded ones.
  Future<List<Achievement>> checkAndAwardAchievements(String userId) async {
    if (!_checking.add(userId)) {
      _rerun.add(userId);
      return const [];
    }
    final awarded = <Achievement>[];
    try {
      do {
        _rerun.remove(userId);
        awarded.addAll(await _checkOnce(userId));
      } while (_rerun.contains(userId));
      return awarded;
    } finally {
      _checking.remove(userId);
      _rerun.remove(userId);
    }
  }

  Future<List<Achievement>> _checkOnce(String userId) async {
    final earned = await _loadEarned(userId);
    final pending = predefinedAchievements.where((a) => !earned.containsKey(a.id)).toList();
    if (pending.isEmpty) return const [];
    final stats = await loadStats(userId,
        includeRuns: pending.any((a) => runAchievementIds.contains(a.id)));
    final awarded = <Achievement>[];
    for (final a in pending) {
      final m = measure(a, stats);
      if (!m.met) continue;
      final toAward = a.copyWith(currentValue: m.currentValue);
      try {
        if (await awardAchievement(userId, toAward)) awarded.add(toAward);
      } catch (e) {
        // Offline or a failed write: the next check awards it.
        debugPrint('Awarding ${a.id} failed: $e');
      }
    }
    return awarded;
  }

  // Get achievements by category
  List<Achievement> getAchievementsByCategory(List<Achievement> achievements, String category) {
    return achievements.where((achievement) => achievement.category == category).toList();
  }

  // Get earned achievements count
  int getEarnedCount(List<Achievement> achievements) {
    return achievements.where((achievement) => achievement.isEarned).length;
  }

  // Get total achievements count
  int getTotalCount(List<Achievement> achievements) {
    return achievements.length;
  }
} 