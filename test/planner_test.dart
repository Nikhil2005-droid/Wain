import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wain/data/local/app_database.dart';
import 'package:wain/features/planner/data/planner_repository.dart';
import 'package:wain/features/planner/domain/planner_logic.dart';
import 'package:wain/features/tasks/data/tasks_repository.dart';

void main() {
  late AppDatabase db;
  late PlannerRepository plannerRepo;
  late TasksRepository tasksRepo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    plannerRepo = PlannerRepository(database: db);
    tasksRepo = TasksRepository(database: db);
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'layoutOverlappingBlocks assigns distinct lanes for overlapping intervals',
    () {
      final base = DateTime(2026, 12, 16, 9, 0).toUtc();
      ScheduledActivity block(String id, int startMin, int endMin) {
        final t0 = base.add(Duration(minutes: startMin)).millisecondsSinceEpoch;
        final t1 = base.add(Duration(minutes: endMin)).millisecondsSinceEpoch;
        return ScheduledActivity(
          id: id,
          userId: 'u1',
          title: id,
          colorHex: '#4F46E5',
          plannedStart: t0,
          plannedEnd: t1,
          status: 'planned',
          createdAt: t0,
          updatedAt: t0,
          version: 1,
          syncState: 'localOnly',
        );
      }

      final blocks = layoutOverlappingBlocks([
        block('a', 0, 60),
        block('b', 30, 90),
        block('c', 120, 180),
      ]);

      expect(blocks.length, 3);
      expect(blocks[0].hasOverlap, isTrue);
      expect(blocks[0].laneCount, 2);
      expect(blocks[0].laneIndex, 0);
      expect(blocks[1].hasOverlap, isTrue);
      expect(blocks[1].laneCount, 2);
      expect(blocks[1].laneIndex, 1);
      expect(blocks[2].hasOverlap, isFalse);
      expect(blocks[2].laneCount, 1);
    },
  );

  test(
    'PlannerRepository creates, reschedules, and completes linked task',
    () async {
      final task = await tasksRepo.createTask(
        userId: 'u1',
        accountMode: 'offlineOnly',
        title: 'Deep work session',
      );

      final start = DateTime(2026, 12, 16, 10, 0);
      final end = DateTime(2026, 12, 16, 11, 30);

      final activity = await plannerRepo.createActivity(
        userId: 'u1',
        accountMode: 'offlineOnly',
        title: task.title,
        plannedStartLocal: start,
        plannedEndLocal: end,
        taskId: task.id,
      );

      final bounds = localDayBoundsUtcMs(DateTime(2026, 12, 16));
      var dayList = await plannerRepo
          .watchActivitiesInRange(
            userId: 'u1',
            rangeStartUtcMs: bounds.startUtcMs,
            rangeEndUtcMs: bounds.endUtcMs,
          )
          .first;
      expect(dayList.length, 1);

      await plannerRepo.rescheduleActivity(
        existing: activity,
        accountMode: 'offlineOnly',
        newStartLocal: DateTime(2026, 12, 16, 14, 0),
      );
      dayList = await plannerRepo
          .watchActivitiesInRange(
            userId: 'u1',
            rangeStartUtcMs: bounds.startUtcMs,
            rangeEndUtcMs: bounds.endUtcMs,
          )
          .first;
      expect(
        DateTime.fromMillisecondsSinceEpoch(
          dayList.single.plannedStart,
          isUtc: true,
        ).toLocal().hour,
        14,
      );

      await plannerRepo.setActivityStatus(
        existing: dayList.single,
        accountMode: 'offlineOnly',
        status: 'completed',
        alsoCompleteLinkedTask: true,
      );

      final updatedTask = (await tasksRepo.watchTasks('u1').first).single;
      expect(updatedTask.status, 'done');
    },
  );

  test(
    'formatClockTime and isActivityMissed handle 12h/24h and past blocks',
    () {
      final morning = DateTime(2026, 12, 16, 9, 5);
      final afternoon = DateTime(2026, 12, 16, 14, 30);
      expect(formatClockTime(morning, use24hClock: false), '9:05 AM');
      expect(formatClockTime(afternoon, use24hClock: true), '14:30');

      final pastEnd = DateTime(2026, 12, 16, 8, 0).toUtc();
      final activity = ScheduledActivity(
        id: 'a1',
        userId: 'u1',
        title: 'Past block',
        colorHex: '#4F46E5',
        plannedStart: pastEnd
            .subtract(const Duration(hours: 1))
            .millisecondsSinceEpoch,
        plannedEnd: pastEnd.millisecondsSinceEpoch,
        status: 'planned',
        createdAt: 0,
        updatedAt: 0,
        version: 1,
        syncState: 'localOnly',
      );
      expect(
        isActivityMissed(activity, DateTime(2026, 12, 16, 9, 0).toUtc()),
        isTrue,
      );
    },
  );
}
