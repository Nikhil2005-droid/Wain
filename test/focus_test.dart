import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wain/data/local/app_database.dart';
import 'package:wain/features/focus/data/focus_repository.dart';
import 'package:wain/features/focus/domain/focus_logic.dart';
import 'package:wain/features/planner/data/planner_repository.dart';

void main() {
  late AppDatabase db;
  late FocusRepository focusRepo;
  late PlannerRepository plannerRepo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    focusRepo = FocusRepository(database: db);
    plannerRepo = PlannerRepository(database: db);
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'computeElapsedSeconds and computeRemainingSeconds track pauses accurately',
    () {
      final t0 = DateTime.utc(2026, 12, 16, 10, 0, 0);
      final running = FocusSession(
        id: 'f1',
        userId: 'u1',
        title: 'Deep Work',
        mode: 'pomodoro',
        plannedSeconds: 1500,
        startedAt: t0.millisecondsSinceEpoch,
        pausedSeconds: 60,
        status: 'running',
        createdAt: t0.millisecondsSinceEpoch,
        updatedAt: t0.millisecondsSinceEpoch,
        version: 1,
        syncState: 'localOnly',
      );

      final now = t0.add(const Duration(minutes: 5));
      expect(computeElapsedSeconds(running, now), 240);
      expect(computeRemainingSeconds(running, now), 1260);
      expect(formatDurationMmSs(1260), '21:00');
      expect(formatDurationSummary(3660), '1h 1m');
    },
  );

  test(
    'FocusRepository start, pause, resume, complete updates linked ScheduledActivity',
    () async {
      final startLocal = DateTime(2026, 12, 16, 9, 0);
      final activity = await plannerRepo.createActivity(
        userId: 'u1',
        accountMode: 'offlineOnly',
        title: 'Write specs',
        plannedStartLocal: startLocal,
        plannedEndLocal: startLocal.add(const Duration(hours: 1)),
      );

      final t0 = DateTime.utc(2026, 12, 16, 9, 0, 0);
      var session = await focusRepo.startSession(
        userId: 'u1',
        accountMode: 'offlineOnly',
        title: 'Write specs',
        mode: 'pomodoro',
        plannedSeconds: 1500,
        activityId: activity.id,
        startedAtUtc: t0,
      );

      await focusRepo.pauseSession(
        session: session,
        accountMode: 'offlineOnly',
        atUtc: t0.add(const Duration(minutes: 10)),
      );
      session = (await focusRepo.watchActiveSession('u1').first)!;
      expect(session.status, 'paused');

      await focusRepo.resumeSession(
        session: session,
        accountMode: 'offlineOnly',
        atUtc: t0.add(const Duration(minutes: 15)),
      );
      session = (await focusRepo.watchActiveSession('u1').first)!;
      expect(session.status, 'running');
      expect(session.pausedSeconds, 300);

      await focusRepo.completeSession(
        session: session,
        accountMode: 'offlineOnly',
        atUtc: t0.add(const Duration(minutes: 30)),
      );

      expect(await focusRepo.watchActiveSession('u1').first, isNull);
      final completed = await focusRepo.watchCompletedSessions('u1').first;
      expect(completed.length, 1);
      expect(
        computeElapsedSeconds(
          completed.single,
          t0.add(const Duration(minutes: 30)),
        ),
        1500,
      );

      final updatedActivity = await (db.select(
        db.scheduledActivities,
      )..where((t) => t.id.equals(activity.id))).getSingle();
      expect(updatedActivity.actualStart, t0.millisecondsSinceEpoch);
      expect(
        updatedActivity.actualEnd,
        t0.add(const Duration(minutes: 30)).millisecondsSinceEpoch,
      );
    },
  );

  test(
    'FocusRepository creates, edits, and soft-deletes manual sessions',
    () async {
      final manual = await focusRepo.createManualSession(
        userId: 'u1',
        accountMode: 'offlineOnly',
        title: 'Reading',
        durationMinutes: 30,
      );
      await focusRepo.updateCompletedSession(
        existing: manual,
        accountMode: 'offlineOnly',
        title: 'Reading Chapter 4',
        durationMinutes: 45,
      );

      var sessions = await focusRepo.watchCompletedSessions('u1').first;
      expect(sessions.single.title, 'Reading Chapter 4');
      expect(
        computeElapsedSeconds(sessions.single, DateTime.now().toUtc()),
        45 * 60,
      );

      await focusRepo.softDeleteSession(
        sessionId: manual.id,
        accountMode: 'offlineOnly',
      );
      sessions = await focusRepo.watchCompletedSessions('u1').first;
      expect(sessions, isEmpty);
    },
  );

  test(
    'FocusRepository rejects stale snapshot transitions after completion',
    () async {
      final t0 = DateTime.utc(2026, 12, 17, 10, 0, 0);
      final staleRunning = await focusRepo.startSession(
        userId: 'u1',
        accountMode: 'offlineOnly',
        title: 'Deep Focus',
        mode: 'pomodoro',
        plannedSeconds: 1500,
        startedAtUtc: t0,
      );

      await focusRepo.completeSession(
        session: staleRunning,
        accountMode: 'offlineOnly',
        atUtc: t0.add(const Duration(minutes: 25)),
      );

      await focusRepo.pauseSession(
        session: staleRunning,
        accountMode: 'offlineOnly',
        atUtc: t0.add(const Duration(minutes: 26)),
      );

      expect(await focusRepo.watchActiveSession('u1').first, isNull);
      final completed = await focusRepo.watchCompletedSessions('u1').first;
      expect(completed.single.status, 'completed');
    },
  );
}
