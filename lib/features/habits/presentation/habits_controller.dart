import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/local/app_database.dart';
import '../../../data/local/database_provider.dart';
import '../../account/presentation/account_controller.dart';
import '../data/habits_repository.dart';
import '../domain/habit_logic.dart';

final habitsRepositoryProvider = Provider<HabitsRepository>((ref) {
  return HabitsRepository(database: ref.watch(appDatabaseProvider));
});

final habitsStreamProvider = StreamProvider<List<Habit>>((ref) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) return const Stream.empty();
  return ref.watch(habitsRepositoryProvider).watchHabits(userId);
});

final habitCheckInsStreamProvider = StreamProvider<List<HabitCheckIn>>((ref) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) return const Stream.empty();
  return ref.watch(habitsRepositoryProvider).watchAllCheckIns(userId);
});

/// Computes reactive [HabitStats] keyed by `habit.id`.
final habitStatsMapProvider = Provider<Map<String, HabitStats>>((ref) {
  final habits = ref.watch(habitsStreamProvider).value ?? const <Habit>[];
  final checkIns =
      ref.watch(habitCheckInsStreamProvider).value ?? const <HabitCheckIn>[];
  final weekStartDay =
      ref
          .watch(accountControllerProvider)
          .value
          ?.account
          ?.preferences
          .weekStartDay ??
      DateTime.monday;
  final today = DateTime.now();

  return {
    for (final habit in habits)
      habit.id: computeHabitStats(
        habit: habit,
        checkIns: checkIns,
        todayLocal: today,
        weekStartDay: weekStartDay,
      ),
  };
});
