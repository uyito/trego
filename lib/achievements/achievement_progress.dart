import 'achievement_model.dart';

/// One run as achievements need it: distance in km, time in seconds.
class RunStat {
  final double km;
  final int seconds;
  const RunStat(this.km, this.seconds);
}

/// Maps a users/{uid}/runs document (written by Run.toMap) to a RunStat.
/// Apple Watch step-sync entries (isSyncedFromWatch) are daily step totals,
/// not runs, so they don't count.
RunStat? runStatFromMap(Map<String, dynamic> data) {
  if (data['isSyncedFromWatch'] == true) return null;
  final km = data['distance'];
  final secs = data['durationSeconds'];
  return RunStat(
    km is num && km.isFinite && km > 0 ? km.toDouble() : 0.0,
    secs is num && secs.isFinite && secs > 0 ? secs.toInt() : 0,
  );
}

/// Midnight [days] calendar days before [t] (safe across daylight-saving changes).
DateTime daysBefore(DateTime t, int days) => DateTime(t.year, t.month, t.day - days);

/// Days in a row with at least one completed workout, ending today, or
/// yesterday if nothing is completed yet today. Several workouts on one day
/// count as one day.
int workoutStreakFrom(Iterable<DateTime> completions, DateTime today) {
  final days = {for (final c in completions) dateKey(c)};
  var i = days.contains(dateKey(today)) ? 0 : 1;
  var count = 0;
  while (days.contains(dateKey(daysBefore(today, i)))) {
    count++;
    i++;
  }
  return count;
}

/// Everything the predefined achievements are measured against, read once.
class AchievementStats {
  final List<RunStat> runs;
  final int workoutStreakDays;
  final int completedWorkouts;

  /// Daily logs keyed by date (yyyy-MM-dd), newest window only.
  final Map<String, Map<String, dynamic>> dailyLogs;

  /// "Today" in the user's local calendar, for the water streak and the
  /// calorie window.
  final DateTime today;

  const AchievementStats({
    this.runs = const [],
    this.workoutStreakDays = 0,
    this.completedWorkouts = 0,
    this.dailyLogs = const {},
    required this.today,
  });
}

/// Measured value and whether the achievement is met.
class AchievementMeasure {
  /// Shown to the user as the current value (km, days, workouts, or the best
  /// 5K time in whole minutes for speed_demon; 0 when there is none yet).
  final int currentValue;
  final int percent;
  final bool met;
  const AchievementMeasure(this.currentValue, this.percent, this.met);

  String get progress => '$percent%';
}

String dateKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// How many days back the daily-log achievements look.
const int dailyLogWindowDays = 30;

/// Water cups a day that count toward water_champion.
const int waterCupsPerDay = 8;

int _pct(double value, num requirement) {
  if (requirement <= 0) return value > 0 ? 100 : 0;
  return (value / requirement * 100).clamp(0, 100).floor();
}

int _asInt(Object? v) => v is num && v.isFinite ? v.toInt() : 0;

/// Best time to cover 5 km, in seconds, from runs of at least 5 km
/// (time scaled to 5 km at that run's average pace). Null if none.
double? best5kSeconds(List<RunStat> runs) {
  double? best;
  for (final r in runs) {
    if (r.km >= 5.0 && r.seconds > 0) {
      final t = r.seconds * 5.0 / r.km;
      if (best == null || t < best) best = t;
    }
  }
  return best;
}

/// Days in a row, ending today (or yesterday if today isn't logged yet),
/// with at least [waterCupsPerDay] cups of water.
int waterStreakDays(AchievementStats s) {
  bool hit(DateTime d) =>
      _asInt(s.dailyLogs[dateKey(d)]?['water']) >= waterCupsPerDay;
  var i = hit(s.today) ? 0 : 1;
  var count = 0;
  while (count < dailyLogWindowDays && hit(daysBefore(s.today, i))) {
    count++;
    i++;
  }
  return count;
}

/// Days in the last [dailyLogWindowDays] (including today) with calories logged.
int calorieDays(AchievementStats s) {
  var count = 0;
  for (var i = 0; i < dailyLogWindowDays; i++) {
    final d = daysBefore(s.today, i);
    if (_asInt(s.dailyLogs[dateKey(d)]?['calories']) > 0) count++;
  }
  return count;
}

/// Measures [a] against [s]. Unknown ids measure as 0 and never unlock.
AchievementMeasure measure(Achievement a, AchievementStats s) {
  final req = a.requirement;
  switch (a.id) {
    case 'first_run':
      final n = s.runs.length;
      return AchievementMeasure(n, _pct(n.toDouble(), req), req > 0 && n >= req);
    case '5k_runner':
    case '10k_runner':
    case 'marathon_ready':
      var maxKm = 0.0;
      for (final r in s.runs) {
        if (r.km.isFinite && r.km > maxKm) maxKm = r.km;
      }
      return AchievementMeasure(
          maxKm.floor(), _pct(maxKm, req), req > 0 && maxKm >= req);
    case 'speed_demon':
      // Lower is better: a 5K in under [req] minutes.
      final best = best5kSeconds(s.runs);
      if (best == null) return const AchievementMeasure(0, 0, false);
      final limit = req * 60.0;
      final met = req > 0 && best < limit;
      final minutes = (best / 60).ceil();
      return AchievementMeasure(
          minutes, met ? 100 : _pct(limit, best), met);
    case '3_day_streak':
    case '7_day_streak':
    case '30_day_streak':
      final d = s.workoutStreakDays;
      return AchievementMeasure(d, _pct(d.toDouble(), req), req > 0 && d >= req);
    case 'first_workout':
    case '10_workouts':
    case '50_workouts':
      final n = s.completedWorkouts;
      return AchievementMeasure(n, _pct(n.toDouble(), req), req > 0 && n >= req);
    case 'water_champion':
      final d = waterStreakDays(s);
      return AchievementMeasure(d, _pct(d.toDouble(), req), req > 0 && d >= req);
    case 'calorie_tracker':
      final d = calorieDays(s);
      return AchievementMeasure(d, _pct(d.toDouble(), req), req > 0 && d >= req);
    default:
      return const AchievementMeasure(0, 0, false);
  }
}
