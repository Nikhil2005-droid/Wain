import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/local/app_database.dart';
import '../../account/presentation/account_controller.dart';
import '../../focus/presentation/focus_controller.dart';
import '../../habits/presentation/habits_controller.dart';
import '../../planner/domain/planner_logic.dart';
import '../../planner/presentation/planner_controller.dart';
import '../../tasks/presentation/tasks_controller.dart';
import '../domain/analytics_logic.dart';

class AnalyticsRangeController extends Notifier<AnalyticsRange> {
  @override
  AnalyticsRange build() => AnalyticsRange.weekly;

  void setRange(AnalyticsRange range) {
    state = range;
  }
}

final analyticsRangeProvider =
    NotifierProvider<AnalyticsRangeController, AnalyticsRange>(
      AnalyticsRangeController.new,
    );

/// Watches all non-deleted ScheduledActivities for the active user so Analytics
/// and Today can aggregate windows reactively.
final allActivitiesStreamProvider = StreamProvider<List<ScheduledActivity>>((
  ref,
) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) return const Stream.empty();
  return ref.watch(plannerRepositoryProvider).watchAllActivities(userId);
});

AnalyticsSummary _computeForRange(Ref ref, AnalyticsRange range) {
  final tasks = ref.watch(tasksStreamProvider).value ?? const <Task>[];
  final projects = ref.watch(projectsStreamProvider).value ?? const <Project>[];
  final activities =
      ref.watch(allActivitiesStreamProvider).value ??
      const <ScheduledActivity>[];
  final habits = ref.watch(habitsStreamProvider).value ?? const <Habit>[];
  final checkIns =
      ref.watch(habitCheckInsStreamProvider).value ?? const <HabitCheckIn>[];
  final focusSessions =
      ref.watch(completedFocusSessionsProvider).value ?? const <FocusSession>[];
  final weekStartDay = ref.watch(
    accountControllerProvider.select(
      (s) => s.value?.account?.preferences.weekStartDay ?? DateTime.monday,
    ),
  );

  return computeAnalyticsSummary(
    range: range,
    nowLocal: DateTime.now(),
    tasks: tasks,
    projects: projects,
    activities: activities,
    habits: habits,
    checkIns: checkIns,
    focusSessions: focusSessions,
    weekStartDay: weekStartDay,
  );
}

final analyticsSummaryProvider = Provider<AnalyticsSummary>((ref) {
  final range = ref.watch(analyticsRangeProvider);
  return _computeForRange(ref, range);
});

final todayAnalyticsSummaryProvider = Provider<AnalyticsSummary>((ref) {
  return _computeForRange(ref, AnalyticsRange.daily);
});

/// Re-exports day bounds helper so Today & Planner stay consistent.
({int startUtcMs, int endUtcMs}) todayBoundsUtcMs() {
  return localDayBoundsUtcMs(DateTime.now());
}
