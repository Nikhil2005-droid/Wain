import '../../../data/local/app_database.dart';
import '../../focus/domain/focus_logic.dart';
import '../../habits/domain/habit_logic.dart';

enum AnalyticsRange { daily, weekly, monthly }

class DailyAnalyticsBucket {
  const DailyAnalyticsBucket({
    required this.label,
    required this.plannedMinutes,
    required this.actualMinutes,
    required this.focusMinutes,
    required this.tasksCompleted,
  });

  final String label;
  final int plannedMinutes;
  final int actualMinutes;
  final int focusMinutes;
  final int tasksCompleted;
}

class TimeBreakdownEntry {
  const TimeBreakdownEntry({
    required this.label,
    required this.minutes,
    required this.colorHex,
  });

  final String label;
  final int minutes;
  final String colorHex;
}

/// Reconciled productivity metrics with zero opaque scoring.
class AnalyticsSummary {
  const AnalyticsSummary({
    required this.tasksCompleted,
    required this.tasksOpen,
    required this.plannedMinutes,
    required this.actualMinutes,
    required this.blocksPlanned,
    required this.blocksCompleted,
    required this.blocksEvaluated,
    required this.scheduleAdherencePercent,
    required this.focusMinutes,
    required this.focusSessionsCount,
    required this.habitConsistencyPercent,
    required this.habitCheckInsCompleted,
    required this.dailyBuckets,
    required this.timeDistribution,
  });

  final int tasksCompleted;
  final int tasksOpen;
  final int plannedMinutes;
  final int actualMinutes;
  final int blocksPlanned;
  final int blocksCompleted;
  final int blocksEvaluated;
  final double scheduleAdherencePercent;
  final int focusMinutes;
  final int focusSessionsCount;
  final double habitConsistencyPercent;
  final int habitCheckInsCompleted;
  final List<DailyAnalyticsBucket> dailyBuckets;
  final List<TimeBreakdownEntry> timeDistribution;
}

/// Computes raw, reconciled metrics across Tasks, Planner, Habits, and FocusSessions.
AnalyticsSummary computeAnalyticsSummary({
  required AnalyticsRange range,
  required DateTime nowLocal,
  required List<Task> tasks,
  required List<Project> projects,
  required List<ScheduledActivity> activities,
  required List<Habit> habits,
  required List<HabitCheckIn> checkIns,
  required List<FocusSession> focusSessions,
  int weekStartDay = DateTime.monday,
}) {
  final today = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);
  final daysInRange = switch (range) {
    AnalyticsRange.daily => 1,
    AnalyticsRange.weekly => 7,
    AnalyticsRange.monthly => 30,
  };
  final rangeStartLocal = today.subtract(Duration(days: daysInRange - 1));
  final rangeEndLocal = today.add(const Duration(days: 1));
  final startUtcMs = rangeStartLocal.toUtc().millisecondsSinceEpoch;
  final endUtcMs = rangeEndLocal.toUtc().millisecondsSinceEpoch;
  final nowUtc = nowLocal.toUtc();
  final nowUtcMs = nowUtc.millisecondsSinceEpoch;

  final projectById = {
    for (final p in projects)
      if (p.deletedAt == null) p.id: p,
  };
  final taskById = {
    for (final t in tasks)
      if (t.deletedAt == null) t.id: t,
  };

  // 1. Tasks metrics
  var tasksCompleted = 0;
  var tasksOpen = 0;
  for (final task in tasks) {
    if (task.deletedAt != null || task.parentTaskId != null) continue;
    if (task.status != 'done') {
      tasksOpen++;
    } else if (task.completedAt != null &&
        task.completedAt! >= startUtcMs &&
        task.completedAt! < endUtcMs) {
      tasksCompleted++;
    }
  }

  // 2. Focus Sessions in range (completed only)
  final completedSessions = focusSessions.where((s) {
    if (s.deletedAt != null || s.status != 'completed') return false;
    final refMs = s.endedAt ?? s.startedAt;
    return refMs >= startUtcMs && refMs < endUtcMs;
  }).toList();

  final focusActivityIds = <String>{};
  var focusTotalSeconds = 0;
  final breakdownMinutes = <String, ({int minutes, String colorHex})>{};

  void addBreakdown(String label, String colorHex, int mins) {
    if (mins <= 0) return;
    final prev = breakdownMinutes[label];
    breakdownMinutes[label] = (
      minutes: (prev?.minutes ?? 0) + mins,
      colorHex: prev?.colorHex ?? colorHex,
    );
  }

  for (final session in completedSessions) {
    final secs = computeElapsedSeconds(session, nowUtc);
    focusTotalSeconds += secs;
    if (session.activityId != null) {
      focusActivityIds.add(session.activityId!);
    }

    final mins = (secs / 60).round();
    final task = session.taskId != null ? taskById[session.taskId!] : null;
    final project = task?.projectId != null
        ? projectById[task!.projectId!]
        : null;
    if (project != null) {
      addBreakdown(project.name, project.colorHex, mins);
    } else {
      addBreakdown('Focus Sessions', '#4F46E5', mins);
    }
  }

  // 3. Scheduled Activities in range (excluding cancelled & deleted)
  final rangeActivities = activities.where((a) {
    if (a.deletedAt != null || a.status == 'cancelled') return false;
    return a.plannedEnd > startUtcMs && a.plannedStart < endUtcMs;
  }).toList();

  var plannedMinutes = 0;
  var actualMinutesFromActivities = 0;
  var blocksCompleted = 0;
  var blocksEvaluated = 0;

  for (final a in rangeActivities) {
    final clampedStart = a.plannedStart < startUtcMs
        ? startUtcMs
        : a.plannedStart;
    final clampedEnd = a.plannedEnd > endUtcMs ? endUtcMs : a.plannedEnd;
    final blockPlannedMins = ((clampedEnd - clampedStart) / 60000)
        .round()
        .clamp(0, 1440);
    plannedMinutes += blockPlannedMins;

    if (a.status == 'completed') {
      blocksCompleted++;
      blocksEvaluated++;

      // Avoid double-counting activities whose duration is already logged via FocusSessions.
      if (!focusActivityIds.contains(a.id)) {
        final int mins;
        if (a.actualStart != null && a.actualEnd != null) {
          mins = ((a.actualEnd! - a.actualStart!) / 60000).round().clamp(
            0,
            1440,
          );
        } else {
          mins = blockPlannedMins;
        }
        actualMinutesFromActivities += mins;

        final task = a.taskId != null ? taskById[a.taskId!] : null;
        final project = task?.projectId != null
            ? projectById[task!.projectId!]
            : null;
        addBreakdown(
          project?.name ?? 'Planned Blocks',
          project?.colorHex ?? a.colorHex,
          mins,
        );
      }
    } else if (a.status == 'missed' || a.plannedEnd <= nowUtcMs) {
      blocksEvaluated++;
    }
  }

  final focusMinutes = (focusTotalSeconds / 60).round();
  final actualMinutes = focusMinutes + actualMinutesFromActivities;
  final adherence = blocksEvaluated == 0
      ? 0.0
      : (blocksCompleted / blocksEvaluated) * 100.0;

  // 4. Habits in range
  final activeHabits = habits
      .where((h) => h.deletedAt == null && !h.isPaused)
      .toList();
  var consistencySum = 0.0;
  for (final habit in activeHabits) {
    consistencySum += computeHabitStats(
      habit: habit,
      checkIns: checkIns,
      todayLocal: today,
      weekStartDay: weekStartDay,
    ).consistencyPercent;
  }
  final avgHabitConsistency = activeHabits.isEmpty
      ? 0.0
      : consistencySum / activeHabits.length;

  var habitCheckInsCompleted = 0;
  for (final ci in checkIns) {
    if (ci.deletedAt != null || ci.status != 'completed') continue;
    final day = parseDateKey(ci.checkInDate);
    if (day == null) continue;
    if (!day.isBefore(rangeStartLocal) && day.isBefore(rangeEndLocal)) {
      habitCheckInsCompleted++;
    }
  }

  // 5. Chart buckets (1 for daily, 7 for weekly, 6 x 5-day buckets for monthly)
  final buckets = _buildBuckets(
    range: range,
    rangeStartLocal: rangeStartLocal,
    tasks: tasks,
    activities: rangeActivities,
    focusSessions: completedSessions,
    focusActivityIds: focusActivityIds,
    nowUtc: nowUtc,
  );

  final distribution = [
    for (final entry in breakdownMinutes.entries)
      TimeBreakdownEntry(
        label: entry.key,
        minutes: entry.value.minutes,
        colorHex: entry.value.colorHex,
      ),
  ]..sort((a, b) => b.minutes.compareTo(a.minutes));

  return AnalyticsSummary(
    tasksCompleted: tasksCompleted,
    tasksOpen: tasksOpen,
    plannedMinutes: plannedMinutes,
    actualMinutes: actualMinutes,
    blocksPlanned: rangeActivities.length,
    blocksCompleted: blocksCompleted,
    blocksEvaluated: blocksEvaluated,
    scheduleAdherencePercent: adherence.clamp(0, 100),
    focusMinutes: focusMinutes,
    focusSessionsCount: completedSessions.length,
    habitConsistencyPercent: avgHabitConsistency.clamp(0, 100),
    habitCheckInsCompleted: habitCheckInsCompleted,
    dailyBuckets: buckets,
    timeDistribution: distribution,
  );
}

List<DailyAnalyticsBucket> _buildBuckets({
  required AnalyticsRange range,
  required DateTime rangeStartLocal,
  required List<Task> tasks,
  required List<ScheduledActivity> activities,
  required List<FocusSession> focusSessions,
  required Set<String> focusActivityIds,
  required DateTime nowUtc,
}) {
  final int bucketCount;
  final int spanDays;
  switch (range) {
    case AnalyticsRange.daily:
      bucketCount = 1;
      spanDays = 1;
    case AnalyticsRange.weekly:
      bucketCount = 7;
      spanDays = 1;
    case AnalyticsRange.monthly:
      bucketCount = 6;
      spanDays = 5;
  }

  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  final result = <DailyAnalyticsBucket>[];

  for (var i = 0; i < bucketCount; i++) {
    final bStart = rangeStartLocal.add(Duration(days: i * spanDays));
    final bEnd = bStart.add(Duration(days: spanDays));
    final bStartMs = bStart.toUtc().millisecondsSinceEpoch;
    final bEndMs = bEnd.toUtc().millisecondsSinceEpoch;

    var planned = 0;
    var actual = 0;
    var focus = 0;
    var completedTasks = 0;

    for (final s in focusSessions) {
      final refMs = s.endedAt ?? s.startedAt;
      if (refMs >= bStartMs && refMs < bEndMs) {
        final mins = (computeElapsedSeconds(s, nowUtc) / 60).round();
        focus += mins;
        actual += mins;
      }
    }

    for (final a in activities) {
      final hasPlannedOverlap =
          a.plannedEnd > bStartMs && a.plannedStart < bEndMs;
      var plannedBucketMins = 0;
      if (hasPlannedOverlap) {
        final cs = a.plannedStart < bStartMs ? bStartMs : a.plannedStart;
        final ce = a.plannedEnd > bEndMs ? bEndMs : a.plannedEnd;
        plannedBucketMins = ((ce - cs) / 60000).round().clamp(0, 1440);
        planned += plannedBucketMins;
      }

      if (a.status == 'completed' && !focusActivityIds.contains(a.id)) {
        if (a.actualStart != null && a.actualEnd != null) {
          if (a.actualEnd! > bStartMs && a.actualStart! < bEndMs) {
            final acStart = a.actualStart! < bStartMs
                ? bStartMs
                : a.actualStart!;
            final acEnd = a.actualEnd! > bEndMs ? bEndMs : a.actualEnd!;
            actual += ((acEnd - acStart) / 60000).round().clamp(0, 1440);
          }
        } else if (hasPlannedOverlap) {
          actual += plannedBucketMins;
        }
      }
    }

    for (final t in tasks) {
      if (t.deletedAt == null &&
          t.parentTaskId == null &&
          t.status == 'done' &&
          t.completedAt != null &&
          t.completedAt! >= bStartMs &&
          t.completedAt! < bEndMs) {
        completedTasks++;
      }
    }

    final label = switch (range) {
      AnalyticsRange.daily => 'Today',
      AnalyticsRange.weekly => weekdays[bStart.weekday - 1],
      AnalyticsRange.monthly => '${bStart.month}/${bStart.day}',
    };

    result.add(
      DailyAnalyticsBucket(
        label: label,
        plannedMinutes: planned,
        actualMinutes: actual,
        focusMinutes: focus,
        tasksCompleted: completedTasks,
      ),
    );
  }

  return result;
}
