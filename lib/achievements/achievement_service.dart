import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:trego/achievements/achievement_model.dart';
import 'achievement_progress.dart';

class AchievementService {
  AchievementService({FirebaseFirestore? firestore}) : _firestoreOverride = firestore;

  final FirebaseFirestore? _firestoreOverride;
  FirebaseFirestore get _firestore => _firestoreOverride ?? FirebaseFirestore.instance;

  /// Users with a check in flight, so overlapping triggers (a run save right
  /// after app start, say) don't award the same achievement twice.
  static final Set<String> _checking = {};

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

  /// Reads everything the predefined achievements need, once.
  Future<AchievementStats> loadStats(String userId) async {
    final user = _firestore.collection('users').doc(userId);
    final today = DateTime.now();
    final windowStart = today.subtract(const Duration(days: dailyLogWindowDays));

    final results = await Future.wait([
      user.collection('runs').get(),
      user.collection('streak').doc('workout').get(),
      user.collection('streak').doc('workoutStreak').get(),
      user.collection('workoutPlan').where('completed', isEqualTo: true).get(),
      user
          .collection('logs')
          .where(FieldPath.documentId, isGreaterThanOrEqualTo: dateKey(windowStart))
          .where(FieldPath.documentId, isLessThanOrEqualTo: dateKey(today))
          .get(),
    ]);

    final runs = (results[0] as QuerySnapshot<Map<String, dynamic>>).docs.map((d) {
      final data = d.data();
      final km = data['distance'];
      final secs = data['durationSeconds'];
      return RunStat(
        km is num && km.isFinite && km > 0 ? km.toDouble() : 0.0,
        secs is num && secs.isFinite && secs > 0 ? secs.toInt() : 0,
      );
    }).toList();

    int count(Object? v) => v is num && v.isFinite ? v.toInt() : 0;
    // The workout plan screen keeps streak/workout {count}; WorkoutService keeps
    // streak/workoutStreak {streak}. Use whichever is higher.
    final streakA = count((results[1] as DocumentSnapshot<Map<String, dynamic>>).data()?['count']);
    final streakB = count((results[2] as DocumentSnapshot<Map<String, dynamic>>).data()?['streak']);

    final completed = (results[3] as QuerySnapshot<Map<String, dynamic>>).docs.length;
    final logs = {
      for (final d in (results[4] as QuerySnapshot<Map<String, dynamic>>).docs) d.id: d.data(),
    };

    return AchievementStats(
      runs: runs,
      workoutStreakDays: streakA > streakB ? streakA : streakB,
      completedWorkouts: completed,
      dailyLogs: logs,
      today: today,
    );
  }

  /// Writes an earned achievement. `isNew: true` makes the in-app alert and
  /// notification fire (RealtimeNotificationManager listens for it).
  Future<void> awardAchievement(String userId, Achievement achievement) async {
    await _firestore
        .collection('users')
        .doc(userId)
        .collection('achievements')
        .doc(achievement.id)
        .set({
      ...achievement.toMap(),
      'earnedAt': DateTime.now().toIso8601String(),
      'isEarned': true,
      'isNew': true,
      'badgeIcon': achievement.icon,
      'progress': '100%',
    });
  }

  /// Awards every predefined achievement the user now meets and hasn't
  /// earned yet. Returns the newly awarded ones.
  Future<List<Achievement>> checkAndAwardAchievements(String userId) async {
    if (!_checking.add(userId)) return const [];
    try {
      final earned = await _loadEarned(userId);
      final stats = await loadStats(userId);
      final awarded = <Achievement>[];
      for (final a in predefinedAchievements) {
        if (earned.containsKey(a.id)) continue;
        final m = measure(a, stats);
        if (!m.met) continue;
        final toAward = a.copyWith(currentValue: m.currentValue);
        await awardAchievement(userId, toAward);
        awarded.add(toAward);
      }
      return awarded;
    } finally {
      _checking.remove(userId);
    }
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