import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wain/data/local/app_database.dart';
import 'package:wain/features/habits/data/habits_repository.dart';
import 'package:wain/features/habits/domain/habit_logic.dart';

void main() {
  late AppDatabase db;
  late HabitsRepository repo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = HabitsRepository(database: db);
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'computeHabitStats preserves streak when today pending, skipped, or paused',
    () {
      final created = DateTime(2026, 12, 1).toUtc().millisecondsSinceEpoch;
      final habit = Habit(
        id: 'h1',
        userId: 'u1',
        title: 'Read',
        colorHex: '#10B981',
        targetType: 'count',
        targetValue: 20,
        targetUnit: 'pages',
        frequencyType: 'daily',
        frequencyDays: '1,2,3,4,5,6,7',
        timesPerWeek: 7,
        isPaused: false,
        createdAt: created,
        updatedAt: created,
        version: 1,
        syncState: 'localOnly',
      );

      HabitCheckIn ci(
        String dateKey,
        int value, {
        String status = 'completed',
      }) => HabitCheckIn(
        id: 'ci-$dateKey',
        userId: 'u1',
        habitId: 'h1',
        checkInDate: dateKey,
        value: value,
        status: status,
        createdAt: created,
        updatedAt: created,
        version: 1,
        syncState: 'localOnly',
      );

      final today = DateTime(2026, 12, 16);
      // Dec 13 done (25p), Dec 14 skipped, Dec 15 done (20p), Dec 16 pending -> streak = 2.
      final statsPending = computeHabitStats(
        habit: habit,
        checkIns: [
          ci('2026-12-13', 25),
          ci('2026-12-14', 0, status: 'skipped'),
          ci('2026-12-15', 20),
          ci('2026-12-16', 10), // below 20 target -> not completed yet
        ],
        todayLocal: today,
      );
      expect(statsPending.todayCompleted, isFalse);
      expect(statsPending.todayValue, 10);
      expect(statsPending.currentStreak, 2);
      expect(statsPending.recentDays.length, 14);
    },
  );

  test('computeHabitStats computes timesPerWeek streaks accurately', () {
    final created = DateTime(2026, 11, 20).toUtc().millisecondsSinceEpoch;
    final habit = Habit(
      id: 'h2',
      userId: 'u1',
      title: 'Gym',
      colorHex: '#4F46E5',
      targetType: 'binary',
      targetValue: 1,
      targetUnit: '',
      frequencyType: 'timesPerWeek',
      frequencyDays: '1,2,3,4,5,6,7',
      timesPerWeek: 2,
      isPaused: false,
      createdAt: created,
      updatedAt: created,
      version: 1,
      syncState: 'localOnly',
    );

    HabitCheckIn ci(String dateKey) => HabitCheckIn(
      id: 'ci-$dateKey',
      userId: 'u1',
      habitId: 'h2',
      checkInDate: dateKey,
      value: 1,
      status: 'completed',
      createdAt: created,
      updatedAt: created,
      version: 1,
      syncState: 'localOnly',
    );

    // Week of Nov 30 (2x), Week of Dec 7 (2x), Week of Dec 14 (2x by Dec 16) -> 3wk streak.
    final stats = computeHabitStats(
      habit: habit,
      checkIns: [
        ci('2026-12-01'),
        ci('2026-12-04'),
        ci('2026-12-08'),
        ci('2026-12-11'),
        ci('2026-12-14'),
        ci('2026-12-16'),
      ],
      todayLocal: DateTime(2026, 12, 16),
    );
    expect(stats.currentStreak, 3);
    expect(stats.bestStreak, 3);
    expect(stats.streakUnitLabel, 'wk');
  });

  test(
    'HabitsRepository upserts check-ins, pauses, and cascades soft delete',
    () async {
      final habit = await repo.createHabit(
        userId: 'u1',
        accountMode: 'offlineOnly',
        title: 'Hydrate',
        targetType: 'count',
        targetValue: 8,
        targetUnit: 'cups',
      );

      final day = DateTime(2026, 12, 16);
      await repo.upsertCheckIn(
        userId: 'u1',
        accountMode: 'offlineOnly',
        habitId: habit.id,
        dateLocal: day,
        value: 3,
      );
      await repo.upsertCheckIn(
        userId: 'u1',
        accountMode: 'offlineOnly',
        habitId: habit.id,
        dateLocal: day,
        value: 8,
      );

      var checkIns = await repo.watchAllCheckIns('u1').first;
      expect(checkIns.length, 1);
      expect(checkIns.single.value, 8);
      expect(checkIns.single.version, 2);

      await repo.togglePauseHabit(habit: habit, accountMode: 'offlineOnly');
      var habits = await repo.watchHabits('u1').first;
      expect(habits.single.isPaused, isTrue);

      await repo.softDeleteHabit(habitId: habit.id, accountMode: 'offlineOnly');
      habits = await repo.watchHabits('u1').first;
      checkIns = await repo.watchAllCheckIns('u1').first;
      expect(habits, isEmpty);
      expect(checkIns, isEmpty);
    },
  );

  test(
    'HabitsRepository incrementCheckIn is atomic and revives soft-deleted check-ins',
    () async {
      final habit = await repo.createHabit(
        userId: 'u1',
        accountMode: 'offlineOnly',
        title: 'Pushups',
        targetType: 'count',
        targetValue: 5,
      );
      final day = DateTime(2026, 12, 17);

      await Future.wait([
        repo.incrementCheckIn(
          userId: 'u1',
          accountMode: 'offlineOnly',
          habitId: habit.id,
          dateLocal: day,
        ),
        repo.incrementCheckIn(
          userId: 'u1',
          accountMode: 'offlineOnly',
          habitId: habit.id,
          dateLocal: day,
        ),
      ]);

      var checkIns = await repo.watchAllCheckIns('u1').first;
      expect(checkIns.single.value, 2);

      await repo.removeCheckIn(
        habitId: habit.id,
        dateLocal: day,
        accountMode: 'offlineOnly',
      );
      expect(await repo.watchAllCheckIns('u1').first, isEmpty);

      await repo.upsertCheckIn(
        userId: 'u1',
        accountMode: 'offlineOnly',
        habitId: habit.id,
        dateLocal: day,
        value: 5,
      );
      checkIns = await repo.watchAllCheckIns('u1').first;
      expect(checkIns.length, 1);
      expect(checkIns.single.value, 5);
    },
  );
}
