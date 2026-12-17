import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../data/local/app_database.dart';
import '../../../data/local/sync_fields.dart';

/// Local-first repository for M6: timestamp-accurate FocusSessions.
class FocusRepository {
  FocusRepository({required AppDatabase database, Uuid uuid = const Uuid()})
    : _db = database,
      _uuid = uuid;

  final AppDatabase _db;
  final Uuid _uuid;

  Stream<FocusSession?> watchActiveSession(String userId) {
    return (_db.select(_db.focusSessions)
          ..where(
            (t) =>
                t.userId.equals(userId) &
                t.deletedAt.isNull() &
                (t.status.equals('running') | t.status.equals('paused')),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
          ..limit(1))
        .watchSingleOrNull();
  }

  Stream<List<FocusSession>> watchCompletedSessions(String userId) {
    return (_db.select(_db.focusSessions)
          ..where(
            (t) =>
                t.userId.equals(userId) &
                t.deletedAt.isNull() &
                t.status.equals('completed'),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]))
        .watch();
  }

  Future<FocusSession> startSession({
    required String userId,
    required String accountMode,
    required String title,
    required String mode,
    int? plannedSeconds,
    String? taskId,
    String? activityId,
    String? habitId,
    DateTime? startedAtUtc,
  }) async {
    final trimmed = title.trim().isEmpty ? 'Focus Session' : title.trim();
    final now = (startedAtUtc ?? DateTime.now().toUtc()).millisecondsSinceEpoch;
    final id = _uuid.v4();

    await _db.transaction(() async {
      // Auto-complete/close any stale active session before starting a new one.
      final active =
          await (_db.select(_db.focusSessions)..where(
                (t) =>
                    t.userId.equals(userId) &
                    t.deletedAt.isNull() &
                    (t.status.equals('running') | t.status.equals('paused')),
              ))
              .get();

      for (final stale in active) {
        await (_db.update(
          _db.focusSessions,
        )..where((t) => t.id.equals(stale.id))).write(
          FocusSessionsCompanion(
            status: const Value('discarded'),
            endedAt: Value(now),
            updatedAt: Value(now),
            version: Value(stale.version + 1),
            syncState: Value(SyncFields.upsertState(accountMode)),
          ),
        );
      }

      await _db
          .into(_db.focusSessions)
          .insert(
            FocusSessionsCompanion.insert(
              id: id,
              userId: userId,
              taskId: Value(taskId),
              activityId: Value(activityId),
              habitId: Value(habitId),
              title: Value(trimmed),
              mode: Value(mode),
              plannedSeconds: Value(plannedSeconds),
              startedAt: now,
              createdAt: now,
              updatedAt: now,
              syncState: Value(SyncFields.upsertState(accountMode)),
            ),
          );
    });

    return (_db.select(
      _db.focusSessions,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> pauseSession({
    required FocusSession session,
    required String accountMode,
    DateTime? atUtc,
  }) async {
    if (session.status != 'running') return;
    final now = (atUtc ?? DateTime.now().toUtc()).millisecondsSinceEpoch;

    await _db.transaction(() async {
      final current =
          await (_db.select(_db.focusSessions)..where(
                (t) =>
                    t.id.equals(session.id) &
                    t.status.equals('running') &
                    t.deletedAt.isNull(),
              ))
              .getSingleOrNull();
      if (current == null) return;

      await (_db.update(_db.focusSessions)..where(
            (t) =>
                t.id.equals(session.id) &
                t.status.equals('running') &
                t.deletedAt.isNull(),
          ))
          .write(
            FocusSessionsCompanion(
              status: const Value('paused'),
              pausedAt: Value(now),
              updatedAt: Value(now),
              version: Value(current.version + 1),
              syncState: Value(SyncFields.upsertState(accountMode)),
            ),
          );
    });
  }

  Future<void> resumeSession({
    required FocusSession session,
    required String accountMode,
    DateTime? atUtc,
  }) async {
    if (session.status != 'paused') return;
    final now = (atUtc ?? DateTime.now().toUtc()).millisecondsSinceEpoch;

    await _db.transaction(() async {
      final current =
          await (_db.select(_db.focusSessions)..where(
                (t) =>
                    t.id.equals(session.id) &
                    t.status.equals('paused') &
                    t.deletedAt.isNull(),
              ))
              .getSingleOrNull();
      if (current == null) return;

      final extraPaused = current.pausedAt != null
          ? ((now - current.pausedAt!) ~/ 1000).clamp(0, 8640000)
          : 0;

      await (_db.update(_db.focusSessions)..where(
            (t) =>
                t.id.equals(session.id) &
                t.status.equals('paused') &
                t.deletedAt.isNull(),
          ))
          .write(
            FocusSessionsCompanion(
              status: const Value('running'),
              pausedAt: const Value(null),
              pausedSeconds: Value(current.pausedSeconds + extraPaused),
              updatedAt: Value(now),
              version: Value(current.version + 1),
              syncState: Value(SyncFields.upsertState(accountMode)),
            ),
          );
    });
  }

  Future<void> completeSession({
    required FocusSession session,
    required String accountMode,
    String? notes,
    DateTime? atUtc,
  }) async {
    final now = (atUtc ?? DateTime.now().toUtc()).millisecondsSinceEpoch;

    await _db.transaction(() async {
      final current =
          await (_db.select(_db.focusSessions)..where(
                (t) =>
                    t.id.equals(session.id) &
                    (t.status.equals('running') | t.status.equals('paused')) &
                    t.deletedAt.isNull(),
              ))
              .getSingleOrNull();
      if (current == null) return;

      final extraPaused =
          (current.status == 'paused' && current.pausedAt != null)
          ? ((now - current.pausedAt!) ~/ 1000).clamp(0, 8640000)
          : 0;

      final updatedRows =
          await (_db.update(_db.focusSessions)..where(
                (t) =>
                    t.id.equals(session.id) &
                    (t.status.equals('running') | t.status.equals('paused')) &
                    t.deletedAt.isNull(),
              ))
              .write(
                FocusSessionsCompanion(
                  status: const Value('completed'),
                  pausedAt: const Value(null),
                  endedAt: Value(now),
                  pausedSeconds: Value(current.pausedSeconds + extraPaused),
                  notes: notes != null
                      ? Value(_cleanOptional(notes))
                      : const Value.absent(),
                  updatedAt: Value(now),
                  version: Value(current.version + 1),
                  syncState: Value(SyncFields.upsertState(accountMode)),
                ),
              );
      if (updatedRows == 0) return;

      // Update actual duration bounds on linked ScheduledActivity if present.
      if (current.activityId != null) {
        final activity = await (_db.select(
          _db.scheduledActivities,
        )..where((t) => t.id.equals(current.activityId!))).getSingleOrNull();
        if (activity != null) {
          await (_db.update(
            _db.scheduledActivities,
          )..where((t) => t.id.equals(activity.id))).write(
            ScheduledActivitiesCompanion(
              actualStart: Value(activity.actualStart ?? current.startedAt),
              actualEnd: Value(now),
              updatedAt: Value(now),
              version: Value(activity.version + 1),
              syncState: Value(SyncFields.upsertState(accountMode)),
            ),
          );
        }
      }
    });
  }

  Future<void> discardSession({
    required FocusSession session,
    required String accountMode,
  }) async {
    final now = SyncFields.nowUtcMs();
    await _db.transaction(() async {
      final current =
          await (_db.select(_db.focusSessions)..where(
                (t) =>
                    t.id.equals(session.id) &
                    (t.status.equals('running') | t.status.equals('paused')) &
                    t.deletedAt.isNull(),
              ))
              .getSingleOrNull();
      if (current == null) return;

      await (_db.update(_db.focusSessions)..where(
            (t) =>
                t.id.equals(session.id) &
                (t.status.equals('running') | t.status.equals('paused')) &
                t.deletedAt.isNull(),
          ))
          .write(
            FocusSessionsCompanion(
              status: const Value('discarded'),
              pausedAt: const Value(null),
              endedAt: Value(now),
              updatedAt: Value(now),
              version: Value(current.version + 1),
              syncState: Value(SyncFields.upsertState(accountMode)),
            ),
          );
    });
  }

  Future<FocusSession> createManualSession({
    required String userId,
    required String accountMode,
    required String title,
    required int durationMinutes,
    String? taskId,
    String? activityId,
    String? habitId,
    String? notes,
    DateTime? endedAtUtc,
  }) async {
    final trimmed = title.trim().isEmpty ? 'Focus Session' : title.trim();
    final safeMinutes = durationMinutes.clamp(1, 600);
    final endMs = (endedAtUtc ?? DateTime.now().toUtc()).millisecondsSinceEpoch;
    final startMs = endMs - (safeMinutes * 60 * 1000);
    final now = SyncFields.nowUtcMs();
    final id = _uuid.v4();

    await _db
        .into(_db.focusSessions)
        .insert(
          FocusSessionsCompanion.insert(
            id: id,
            userId: userId,
            taskId: Value(taskId),
            activityId: Value(activityId),
            habitId: Value(habitId),
            title: Value(trimmed),
            mode: const Value('custom'),
            plannedSeconds: Value(safeMinutes * 60),
            startedAt: startMs,
            endedAt: Value(endMs),
            status: const Value('completed'),
            notes: Value(_cleanOptional(notes)),
            createdAt: now,
            updatedAt: now,
            syncState: Value(SyncFields.upsertState(accountMode)),
          ),
        );

    return (_db.select(
      _db.focusSessions,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> updateCompletedSession({
    required FocusSession existing,
    required String accountMode,
    required String title,
    required int durationMinutes,
    String? notes,
  }) async {
    final trimmed = title.trim().isEmpty ? 'Focus Session' : title.trim();
    final safeMinutes = durationMinutes.clamp(1, 600);
    final now = SyncFields.nowUtcMs();
    final endMs = existing.endedAt ?? now;
    final startMs = endMs - (safeMinutes * 60 * 1000);

    await (_db.update(
      _db.focusSessions,
    )..where((t) => t.id.equals(existing.id))).write(
      FocusSessionsCompanion(
        title: Value(trimmed),
        startedAt: Value(startMs),
        endedAt: Value(endMs),
        pausedSeconds: const Value(0),
        notes: Value(_cleanOptional(notes)),
        updatedAt: Value(now),
        version: Value(existing.version + 1),
        syncState: Value(SyncFields.upsertState(accountMode)),
      ),
    );
  }

  Future<void> softDeleteSession({
    required String sessionId,
    required String accountMode,
  }) async {
    final existing = await (_db.select(
      _db.focusSessions,
    )..where((t) => t.id.equals(sessionId))).getSingleOrNull();
    if (existing == null) return;

    final now = SyncFields.nowUtcMs();
    await (_db.update(
      _db.focusSessions,
    )..where((t) => t.id.equals(sessionId))).write(
      FocusSessionsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        version: Value(existing.version + 1),
        syncState: Value(SyncFields.deleteState(accountMode)),
      ),
    );
  }

  String? _cleanOptional(String? input) {
    final trimmed = input?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }
}
