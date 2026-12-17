import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/local/app_database.dart';
import '../../../data/local/database_provider.dart';
import '../../account/presentation/account_controller.dart';
import '../data/planner_repository.dart';
import '../domain/planner_logic.dart';

enum PlannerViewMode { day, week, month }

final plannerRepositoryProvider = Provider<PlannerRepository>((ref) {
  return PlannerRepository(database: ref.watch(appDatabaseProvider));
});

class PlannerSelectedDateController extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  void selectDate(DateTime date) {
    state = DateTime(date.year, date.month, date.day);
  }

  void stepByDays(int delta) {
    state = state.add(Duration(days: delta));
  }

  void goToToday() {
    final now = DateTime.now();
    state = DateTime(now.year, now.month, now.day);
  }
}

final plannerSelectedDateProvider =
    NotifierProvider<PlannerSelectedDateController, DateTime>(
      PlannerSelectedDateController.new,
    );

class PlannerViewModeController extends Notifier<PlannerViewMode> {
  @override
  PlannerViewMode build() => PlannerViewMode.day;

  void setMode(PlannerViewMode mode) {
    state = mode;
  }
}

final plannerViewModeProvider =
    NotifierProvider<PlannerViewModeController, PlannerViewMode>(
      PlannerViewModeController.new,
    );

/// Watches all scheduled blocks overlapping the selected local day.
final dayActivitiesStreamProvider = StreamProvider<List<ScheduledActivity>>((
  ref,
) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) return const Stream.empty();

  final date = ref.watch(plannerSelectedDateProvider);
  final bounds = localDayBoundsUtcMs(date);
  return ref
      .watch(plannerRepositoryProvider)
      .watchActivitiesInRange(
        userId: userId,
        rangeStartUtcMs: bounds.startUtcMs,
        rangeEndUtcMs: bounds.endUtcMs,
      );
});

/// Watches activities across the visible week or month range.
final rangeActivitiesStreamProvider = StreamProvider<List<ScheduledActivity>>((
  ref,
) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) return const Stream.empty();

  final date = ref.watch(plannerSelectedDateProvider);
  final mode = ref.watch(plannerViewModeProvider);
  final weekStart = ref.watch(
    accountControllerProvider.select(
      (s) => s.value?.account?.preferences.weekStartDay ?? DateTime.monday,
    ),
  );

  late final DateTime rangeStart;
  late final DateTime rangeEnd;

  if (mode == PlannerViewMode.month) {
    final firstOfMonth = DateTime(date.year, date.month, 1);
    final leadingDays = (firstOfMonth.weekday - weekStart + 7) % 7;
    rangeStart = firstOfMonth.subtract(Duration(days: leadingDays));
    rangeEnd = rangeStart.add(const Duration(days: 42));
  } else {
    final offset = (date.weekday - weekStart + 7) % 7;
    rangeStart = date.subtract(Duration(days: offset));
    rangeEnd = rangeStart.add(const Duration(days: 7));
  }

  return ref
      .watch(plannerRepositoryProvider)
      .watchActivitiesInRange(
        userId: userId,
        rangeStartUtcMs: rangeStart.toUtc().millisecondsSinceEpoch,
        rangeEndUtcMs: rangeEnd.toUtc().millisecondsSinceEpoch,
      );
});
