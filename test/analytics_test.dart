import 'package:flutter_test/flutter_test.dart';
import 'package:wain/data/local/app_database.dart';
import 'package:wain/features/analytics/domain/analytics_logic.dart';

void main() {
  test(
    'computeAnalyticsSummary reconciles planned vs actual without double-counting linked focus sessions',
    () {
      final nowLocal = DateTime(2026, 12, 16, 18, 0);
      final dayStartUtc = DateTime(2026, 12, 16, 9, 0).toUtc();

      final project = Project(
        id: 'p1',
        userId: 'u1',
        name: 'Wain Core',
        colorHex: '#4F46E5',
        isArchived: false,
        createdAt: dayStartUtc.millisecondsSinceEpoch,
        updatedAt: dayStartUtc.millisecondsSinceEpoch,
        version: 1,
        syncState: 'localOnly',
      );

      final taskDone = Task(
        id: 't1',
        userId: 'u1',
        projectId: 'p1',
        title: 'Implement Analytics',
        priority: 1,
        status: 'done',
        completedAt: dayStartUtc
            .add(const Duration(hours: 2))
            .millisecondsSinceEpoch,
        tags: '',
        createdAt: dayStartUtc.millisecondsSinceEpoch,
        updatedAt: dayStartUtc.millisecondsSinceEpoch,
        version: 1,
        syncState: 'localOnly',
      );

      final taskOpen = Task(
        id: 't2',
        userId: 'u1',
        title: 'Backlog item',
        priority: 2,
        status: 'todo',
        tags: '',
        createdAt: dayStartUtc.millisecondsSinceEpoch,
        updatedAt: dayStartUtc.millisecondsSinceEpoch,
        version: 1,
        syncState: 'localOnly',
      );

      // Block 1: 60m planned, completed, WITH linked 45m FocusSession -> actual should count 45m (not 105m).
      final block1 = ScheduledActivity(
        id: 'a1',
        userId: 'u1',
        taskId: 't1',
        title: 'Implement Analytics',
        colorHex: '#4F46E5',
        plannedStart: dayStartUtc.millisecondsSinceEpoch,
        plannedEnd: dayStartUtc
            .add(const Duration(minutes: 60))
            .millisecondsSinceEpoch,
        actualStart: dayStartUtc.millisecondsSinceEpoch,
        actualEnd: dayStartUtc
            .add(const Duration(minutes: 45))
            .millisecondsSinceEpoch,
        status: 'completed',
        createdAt: dayStartUtc.millisecondsSinceEpoch,
        updatedAt: dayStartUtc.millisecondsSinceEpoch,
        version: 1,
        syncState: 'localOnly',
      );

      // Block 2: 30m planned, missed.
      final block2 = ScheduledActivity(
        id: 'a2',
        userId: 'u1',
        title: 'Missed review',
        colorHex: '#F59E0B',
        plannedStart: dayStartUtc
            .add(const Duration(hours: 2))
            .millisecondsSinceEpoch,
        plannedEnd: dayStartUtc
            .add(const Duration(hours: 2, minutes: 30))
            .millisecondsSinceEpoch,
        status: 'missed',
        createdAt: dayStartUtc.millisecondsSinceEpoch,
        updatedAt: dayStartUtc.millisecondsSinceEpoch,
        version: 1,
        syncState: 'localOnly',
      );

      final session = FocusSession(
        id: 'f1',
        userId: 'u1',
        taskId: 't1',
        activityId: 'a1',
        title: 'Implement Analytics',
        mode: 'pomodoro',
        plannedSeconds: 2700,
        startedAt: dayStartUtc.millisecondsSinceEpoch,
        endedAt: dayStartUtc
            .add(const Duration(minutes: 45))
            .millisecondsSinceEpoch,
        pausedSeconds: 0,
        status: 'completed',
        createdAt: dayStartUtc.millisecondsSinceEpoch,
        updatedAt: dayStartUtc.millisecondsSinceEpoch,
        version: 1,
        syncState: 'localOnly',
      );

      final summary = computeAnalyticsSummary(
        range: AnalyticsRange.weekly,
        nowLocal: nowLocal,
        tasks: [taskDone, taskOpen],
        projects: [project],
        activities: [block1, block2],
        habits: const [],
        checkIns: const [],
        focusSessions: [session],
      );

      expect(summary.tasksCompleted, 1);
      expect(summary.tasksOpen, 1);
      expect(summary.plannedMinutes, 90);
      expect(summary.actualMinutes, 45);
      expect(summary.focusMinutes, 45);
      expect(summary.blocksCompleted, 1);
      expect(summary.blocksEvaluated, 2);
      expect(summary.scheduleAdherencePercent, 50.0);
      expect(summary.dailyBuckets.length, 7);
      expect(summary.timeDistribution.single.label, 'Wain Core');
      expect(summary.timeDistribution.single.minutes, 45);
    },
  );
}
