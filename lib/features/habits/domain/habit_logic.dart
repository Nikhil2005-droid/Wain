import '../../../data/local/app_database.dart';

/// Day-level status summary used by Wain's habit check-in calendar and stats.
class HabitDaySummary {
  const HabitDaySummary({
    required this.date,
    required this.dateKey,
    required this.scheduled,
    required this.completed,
    required this.skipped,
    required this.value,
  });

  final DateTime date;
  final String dateKey;
  final bool scheduled;
  final bool completed;
  final bool skipped;
  final int value;
}

/// Aggregated streak and consistency metrics computed for a single [Habit].
class HabitStats {
  const HabitStats({
    required this.currentStreak,
    required this.bestStreak,
    required this.consistencyPercent,
    required this.todayValue,
    required this.todayCompleted,
    required this.todaySkipped,
    required this.recentDays,
    required this.streakUnitLabel,
  });

  final int currentStreak;
  final int bestStreak;
  final double consistencyPercent;
  final int todayValue;
  final bool todayCompleted;
  final bool todaySkipped;
  final List<HabitDaySummary> recentDays;
  final String streakUnitLabel;
}

String formatDateKey(DateTime localDate) {
  final y = localDate.year.toString().padLeft(4, '0');
  final m = localDate.month.toString().padLeft(2, '0');
  final d = localDate.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

DateTime? parseDateKey(String key) {
  final parts = key.split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

Set<int> parseFrequencyDays(String raw) {
  return raw
      .split(',')
      .map((s) => int.tryParse(s.trim()))
      .whereType<int>()
      .where((d) => d >= DateTime.monday && d <= DateTime.sunday)
      .toSet();
}

bool isHabitScheduledOn(Habit habit, DateTime localDate) {
  switch (habit.frequencyType) {
    case 'weekdays':
      return parseFrequencyDays(
        habit.frequencyDays,
      ).contains(localDate.weekday);
    case 'timesPerWeek':
    case 'daily':
    default:
      return true;
  }
}

bool isCheckInCompletedForHabit(Habit habit, HabitCheckIn? checkIn) {
  if (checkIn == null || checkIn.deletedAt != null) return false;
  if (checkIn.status != 'completed') return false;
  if (habit.targetType == 'binary') return checkIn.value >= 1;
  return checkIn.value >= habit.targetValue;
}

/// Computes streaks, 30-day consistency %, and 14-day history for [habit].
HabitStats computeHabitStats({
  required Habit habit,
  required List<HabitCheckIn> checkIns,
  required DateTime todayLocal,
  int weekStartDay = DateTime.monday,
}) {
  final today = DateTime(todayLocal.year, todayLocal.month, todayLocal.day);
  final todayKey = formatDateKey(today);

  final byDate = <String, HabitCheckIn>{};
  for (final c in checkIns) {
    if (c.deletedAt != null || c.habitId != habit.id) continue;
    final prev = byDate[c.checkInDate];
    if (prev == null || c.updatedAt >= prev.updatedAt) {
      byDate[c.checkInDate] = c;
    }
  }

  final todayCheckIn = byDate[todayKey];
  final todayCompleted = isCheckInCompletedForHabit(habit, todayCheckIn);
  final todaySkipped = todayCheckIn?.status == 'skipped';
  final todayValue = todayCheckIn?.status == 'completed'
      ? todayCheckIn!.value
      : 0;

  // Build 14-day calendar strip (oldest -> today).
  final recentDays = <HabitDaySummary>[];
  for (var offset = 13; offset >= 0; offset--) {
    final day = today.subtract(Duration(days: offset));
    final key = formatDateKey(day);
    final ci = byDate[key];
    recentDays.add(
      HabitDaySummary(
        date: day,
        dateKey: key,
        scheduled: isHabitScheduledOn(habit, day),
        completed: isCheckInCompletedForHabit(habit, ci),
        skipped: ci?.status == 'skipped',
        value: ci?.status == 'completed' ? ci!.value : 0,
      ),
    );
  }

  if (habit.frequencyType == 'timesPerWeek') {
    final weekly = _computeWeeklyStats(
      habit: habit,
      byDate: byDate,
      today: today,
      weekStartDay: weekStartDay,
    );
    return HabitStats(
      currentStreak: weekly.currentStreak,
      bestStreak: weekly.bestStreak,
      consistencyPercent: weekly.consistencyPercent,
      todayValue: todayValue,
      todayCompleted: todayCompleted,
      todaySkipped: todaySkipped,
      recentDays: recentDays,
      streakUnitLabel: 'wk',
    );
  }

  final createdLocal = DateTime.fromMillisecondsSinceEpoch(
    habit.createdAt,
    isUtc: true,
  ).toLocal();
  final createdDay = DateTime(
    createdLocal.year,
    createdLocal.month,
    createdLocal.day,
  );
  final earliestCheckInDay = byDate.keys
      .map(parseDateKey)
      .whereType<DateTime>()
      .fold<DateTime?>(
        null,
        (minDay, d) => minDay == null || d.isBefore(minDay) ? d : minDay,
      );
  final startDay =
      earliestCheckInDay != null && earliestCheckInDay.isBefore(createdDay)
      ? earliestCheckInDay
      : createdDay;

  // Compute best streak chronologically across [startDay .. today].
  var bestStreak = 0;
  var running = 0;
  var cursor = startDay;
  while (!cursor.isAfter(today)) {
    final scheduled = isHabitScheduledOn(habit, cursor);
    final ci = byDate[formatDateKey(cursor)];
    final done = isCheckInCompletedForHabit(habit, ci);
    final skipped = ci?.status == 'skipped';

    if (done) {
      running++;
      if (running > bestStreak) bestStreak = running;
    } else if (scheduled && !skipped && !habit.isPaused) {
      // If today is still in progress, don't reset running before evaluating currentStreak.
      if (cursor != today) {
        running = 0;
      }
    }
    cursor = cursor.add(const Duration(days: 1));
  }

  // Compute current streak walking backward from today (or yesterday if today pending).
  var currentStreak = 0;
  if (todayCompleted) {
    currentStreak = 1;
  }
  var back = today.subtract(const Duration(days: 1));
  while (!back.isBefore(startDay)) {
    final scheduled = isHabitScheduledOn(habit, back);
    final ci = byDate[formatDateKey(back)];
    final done = isCheckInCompletedForHabit(habit, ci);
    final skipped = ci?.status == 'skipped';

    if (done) {
      currentStreak++;
    } else if (scheduled && !skipped && !habit.isPaused) {
      break;
    }
    back = back.subtract(const Duration(days: 1));
  }
  if (currentStreak > bestStreak) bestStreak = currentStreak;

  // Consistency over last 30 days (starting from max(startDay, today - 29)).
  final thirtyDaysAgo = today.subtract(const Duration(days: 29));
  final windowStart = startDay.isAfter(thirtyDaysAgo)
      ? startDay
      : thirtyDaysAgo;
  var scheduledOpportunities = 0;
  var completedCount = 0;
  var w = windowStart;
  while (!w.isAfter(today)) {
    final scheduled = isHabitScheduledOn(habit, w);
    final ci = byDate[formatDateKey(w)];
    final done = isCheckInCompletedForHabit(habit, ci);
    final skipped = ci?.status == 'skipped';

    if (done) {
      scheduledOpportunities++;
      completedCount++;
    } else if (scheduled && !skipped && !(w == today)) {
      scheduledOpportunities++;
    }
    w = w.add(const Duration(days: 1));
  }
  final consistency = scheduledOpportunities == 0
      ? (todayCompleted ? 100.0 : 0.0)
      : (completedCount / scheduledOpportunities) * 100.0;

  return HabitStats(
    currentStreak: currentStreak,
    bestStreak: bestStreak,
    consistencyPercent: consistency.clamp(0, 100),
    todayValue: todayValue,
    todayCompleted: todayCompleted,
    todaySkipped: todaySkipped,
    recentDays: recentDays,
    streakUnitLabel: 'd',
  );
}

({int currentStreak, int bestStreak, double consistencyPercent})
_computeWeeklyStats({
  required Habit habit,
  required Map<String, HabitCheckIn> byDate,
  required DateTime today,
  required int weekStartDay,
}) {
  final target = habit.timesPerWeek.clamp(1, 7);
  final createdLocal = DateTime.fromMillisecondsSinceEpoch(
    habit.createdAt,
    isUtc: true,
  ).toLocal();
  final createdDay = DateTime(
    createdLocal.year,
    createdLocal.month,
    createdLocal.day,
  );

  DateTime weekStartOf(DateTime d) {
    final offset = (d.weekday - weekStartDay + 7) % 7;
    return d.subtract(Duration(days: offset));
  }

  final currentWeekStart = weekStartOf(today);
  var firstWeekStart = weekStartOf(createdDay);
  for (final k in byDate.keys) {
    final d = parseDateKey(k);
    if (d != null) {
      final ws = weekStartOf(d);
      if (ws.isBefore(firstWeekStart)) firstWeekStart = ws;
    }
  }

  int countCompletedInWeek(DateTime ws) {
    var count = 0;
    for (var i = 0; i < 7; i++) {
      final ci = byDate[formatDateKey(ws.add(Duration(days: i)))];
      if (isCheckInCompletedForHabit(habit, ci)) count++;
    }
    return count;
  }

  var bestStreak = 0;
  var running = 0;
  var cursor = firstWeekStart;
  while (!cursor.isAfter(currentWeekStart)) {
    final met = countCompletedInWeek(cursor) >= target;
    if (met) {
      running++;
      if (running > bestStreak) bestStreak = running;
    } else if (cursor != currentWeekStart && !habit.isPaused) {
      running = 0;
    }
    cursor = cursor.add(const Duration(days: 7));
  }

  var currentStreak = countCompletedInWeek(currentWeekStart) >= target ? 1 : 0;
  var back = currentWeekStart.subtract(const Duration(days: 7));
  while (!back.isBefore(firstWeekStart)) {
    if (countCompletedInWeek(back) >= target) {
      currentStreak++;
    } else if (!habit.isPaused) {
      break;
    }
    back = back.subtract(const Duration(days: 7));
  }
  if (currentStreak > bestStreak) bestStreak = currentStreak;

  // Consistency across up to last 4 weeks.
  final fourWeeksAgo = currentWeekStart.subtract(const Duration(days: 21));
  final windowStart = firstWeekStart.isAfter(fourWeeksAgo)
      ? firstWeekStart
      : fourWeeksAgo;
  var weeksCount = 0;
  var totalRatio = 0.0;
  var w = windowStart;
  while (!w.isAfter(currentWeekStart)) {
    final done = countCompletedInWeek(w);
    if (w == currentWeekStart && done < target) {
      // Include current week proportionally only if it already has progress.
      if (done > 0) {
        weeksCount++;
        totalRatio += (done / target).clamp(0.0, 1.0);
      }
    } else {
      weeksCount++;
      totalRatio += (done / target).clamp(0.0, 1.0);
    }
    w = w.add(const Duration(days: 7));
  }

  final consistency = weeksCount == 0 ? 0.0 : (totalRatio / weeksCount) * 100.0;

  return (
    currentStreak: currentStreak,
    bestStreak: bestStreak,
    consistencyPercent: consistency.clamp(0, 100),
  );
}
