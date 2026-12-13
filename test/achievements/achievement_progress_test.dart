import 'package:flutter_test/flutter_test.dart';
import 'package:trego/achievements/achievement_model.dart';
import 'package:trego/achievements/achievement_progress.dart';

Achievement _a(String id) => predefinedAchievements.firstWhere((a) => a.id == id);

final _today = DateTime(2026, 12, 13, 18);

AchievementStats _stats({
  List<RunStat> runs = const [],
  int streak = 0,
  int workouts = 0,
  Map<String, Map<String, dynamic>> logs = const {},
}) =>
    AchievementStats(
      runs: runs,
      workoutStreakDays: streak,
      completedWorkouts: workouts,
      dailyLogs: logs,
      today: _today,
    );

Map<String, Map<String, dynamic>> _daysBack(int n, Map<String, dynamic> data, {int skip = 0}) => {
      for (var i = skip; i < skip + n; i++) dateKey(_today.subtract(Duration(days: i))): data,
    };

void main() {
  group('runs', () {
    test('first_run unlocks with one run', () {
      expect(measure(_a('first_run'), _stats()).met, isFalse);
      final m = measure(_a('first_run'), _stats(runs: const [RunStat(1.2, 600)]));
      expect(m.met, isTrue);
      expect(m.progress, '100%');
    });

    test('distance badges use the longest single run', () {
      final s = _stats(runs: const [RunStat(4.0, 1500), RunStat(10.2, 3600)]);
      expect(measure(_a('5k_runner'), s).met, isTrue);
      expect(measure(_a('10k_runner'), s).met, isTrue);
      final marathon = measure(_a('marathon_ready'), s);
      expect(marathon.met, isFalse);
      expect(marathon.currentValue, 10);
      expect(marathon.progress, '48%');
    });

    test('speed_demon: a 5K at or under 25 minutes unlocks (lower is better)', () {
      // 5 km in 24:30.
      final fast = measure(_a('speed_demon'), _stats(runs: const [RunStat(5.0, 1470)]));
      expect(fast.met, isTrue);
      expect(fast.currentValue, 25); // 24.5 min rounds up for display
      expect(fast.progress, '100%');

      // Exactly 25:00 is not under 25 minutes.
      expect(measure(_a('speed_demon'), _stats(runs: const [RunStat(5.0, 1500)])).met, isFalse);

      // 5 km in 30:00: not yet, 25/30 = 83%.
      final slow = measure(_a('speed_demon'), _stats(runs: const [RunStat(5.0, 1800)]));
      expect(slow.met, isFalse);
      expect(slow.currentValue, 30);
      expect(slow.progress, '83%');
    });

    test('speed_demon scales longer runs to 5K pace and ignores short or untimed runs', () {
      // 10 km in 48:00 is 24:00 per 5 km.
      expect(measure(_a('speed_demon'), _stats(runs: const [RunStat(10.0, 2880)])).met, isTrue);
      // A fast 3 km doesn't count; neither does 5 km with no time.
      final none = measure(_a('speed_demon'),
          _stats(runs: const [RunStat(3.0, 600), RunStat(5.0, 0)]));
      expect(none.met, isFalse);
      expect(none.currentValue, 0);
      expect(none.progress, '0%');
    });
  });

  group('workoutStreakFrom', () {
    test('several workouts on one day count as one day', () {
      final t = _today;
      expect(workoutStreakFrom([t, t, t.subtract(const Duration(hours: 2))], t), 1);
    });

    test('consecutive days ending today or yesterday', () {
      final days = [for (var i = 0; i < 3; i++) daysBefore(_today, i).add(const Duration(hours: 9))];
      expect(workoutStreakFrom(days, _today), 3);
      final fromYesterday = [for (var i = 1; i < 4; i++) daysBefore(_today, i)];
      expect(workoutStreakFrom(fromYesterday, _today), 3);
    });

    test('a missed day ends the streak; nothing recent is 0', () {
      expect(workoutStreakFrom([_today, daysBefore(_today, 2)], _today), 1);
      expect(workoutStreakFrom([daysBefore(_today, 5)], _today), 0);
      expect(workoutStreakFrom(const [], _today), 0);
    });
  });

  group('runStatFromMap', () {
    test('reads distance and durationSeconds', () {
      final r = runStatFromMap({'distance': 5.2, 'durationSeconds': 1453})!;
      expect(r.km, 5.2);
      expect(r.seconds, 1453);
    });

    test('Apple Watch step totals are not runs', () {
      expect(runStatFromMap({'distance': 12.0, 'durationSeconds': 40000, 'isSyncedFromWatch': true}),
          isNull);
    });

    test('bad values count as zero', () {
      final r = runStatFromMap({'distance': double.nan, 'durationSeconds': -3, 'duration': 99})!;
      expect(r.km, 0.0);
      expect(r.seconds, 0);
    });
  });

  test('daysBefore steps calendar days across month ends', () {
    expect(daysBefore(DateTime(2027, 3, 1, 0, 30), 1), DateTime(2027, 2, 28));
    expect(dateKey(daysBefore(DateTime(2027, 1, 1), 1)), '2026-12-31');
  });

  test('progressFraction reads the percent, not currentValue', () {
    final speed = _a('speed_demon').copyWith(progress: '83%', currentValue: 30);
    expect(speed.progressFraction, closeTo(0.83, 1e-9));
    expect(_a('first_run').progressFraction, 0);
  });

  test('workout streaks and counts', () {
    expect(measure(_a('3_day_streak'), _stats(streak: 3)).met, isTrue);
    expect(measure(_a('7_day_streak'), _stats(streak: 3)).met, isFalse);
    expect(measure(_a('first_workout'), _stats(workouts: 1)).met, isTrue);
    final ten = measure(_a('10_workouts'), _stats(workouts: 4));
    expect(ten.met, isFalse);
    expect(ten.progress, '40%');
  });

  group('water_champion', () {
    test('seven days in a row ending today', () {
      final s = _stats(logs: _daysBack(7, {'water': 8}));
      expect(waterStreakDays(s), 7);
      expect(measure(_a('water_champion'), s).met, isTrue);
    });

    test('today not logged yet still counts the run up to yesterday', () {
      final s = _stats(logs: _daysBack(7, {'water': 9}, skip: 1));
      expect(waterStreakDays(s), 7);
    });

    test('a short day breaks the streak', () {
      final logs = _daysBack(7, {'water': 8});
      logs[dateKey(_today.subtract(const Duration(days: 3)))] = {'water': 5};
      expect(waterStreakDays(_stats(logs: logs)), 3);
    });
  });

  test('calorie_tracker counts logged days in the last 30', () {
    final logs = {
      ..._daysBack(10, {'calories': 1800}),
      ..._daysBack(4, {'calories': 2000}, skip: 20),
      dateKey(_today.subtract(const Duration(days: 40))): {'calories': 2000},
    };
    final s = _stats(logs: logs);
    expect(calorieDays(s), 14);
    expect(measure(_a('calorie_tracker'), s).met, isTrue);
  });

  test('unknown ids never unlock', () {
    final a = Achievement(
        id: 'mystery', title: '', description: '', icon: '', category: '', requirement: 1, unit: '');
    expect(measure(a, _stats(runs: const [RunStat(50, 9000)])).met, isFalse);
  });

  group('Achievement.fromMap', () {
    test('tolerates stored values of other types', () {
      final a = Achievement.fromMap({
        'id': 'x',
        'earnedAt': 12345,
        'requirement': 5.0,
        'currentValue': 3.0,
        'progress': 100,
        'isEarned': 'yes',
      });
      expect(a.earnedAt, isNull);
      expect(a.requirement, 5);
      expect(a.currentValue, 3);
      expect(a.progress, isNull);
      expect(a.isEarned, isFalse);
    });

    test('reads an ISO earnedAt', () {
      final a = Achievement.fromMap({'id': 'x', 'earnedAt': '2026-12-13T10:00:00.000', 'isEarned': true});
      expect(a.earnedAt, DateTime(2026, 12, 13, 10));
      expect(a.isEarned, isTrue);
    });
  });
}
