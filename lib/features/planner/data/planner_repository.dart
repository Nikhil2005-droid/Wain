import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../data/local/app_database.dart';
import '../../../data/local/sync_fields.dart';

/// Local-first repository for M4: Daily Planner & Calendar time blocks.
class PlannerRepository {
  PlannerRepository({required AppDatabase database, Uuid uuid = const Uuid()})
    : _db = database,
      _uuid = uuid;

  final AppDatabase _db;
  final Uuid _uuid;

  /// Watches all non-deleted activities for [userId].
  Stream<List<ScheduledActivity>> watchAllActivities(String userId) {
    return (_db.select(_db.scheduledActivities)
          ..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.plannedStart)]))
        .watch();
  }

  /// Watches all non-deleted activities intersecting `[rangeStartUtcMs, rangeEndUtcMs)`.
  Stream<List<ScheduledActivity>> watchActivitiesInRange({
    required String userId,
    required int rangeStartUtcMs,
    required int rangeEndUtcMs,
  }) {
    return (_db.select(_db.scheduledActivities)
          ..where(
            (t) =>
                t.userId.equals(userId) &
                t.deletedAt.isNull() &
                t.plannedEnd.isBiggerThanValue(rangeStartUtcMs) &
                t.plannedStart.isSmallerThanValue(rangeEndUtcMs),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.plannedStart)]))
        .watch();
  }

  Future<ScheduledActivity> createActivity({
    required String userId,
    required String accountMode,
    required String title,
    required DateTime plannedStartLocal,
    required DateTime plannedEndLocal,
    String? taskId,
    String? habitId,
    String? categoryId,
    String? notes,
    String colorHex = '#4F46E5',
    String? recurrenceRule,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Activity title is required.');
    }
    if (!plannedEndLocal.isAfter(plannedStartLocal)) {
      throw ArgumentError('End time must be after start time.');
    }

    final id = _uuid.v4();
    final now = SyncFields.nowUtcMs();
    await _db
        .into(_db.scheduledActivities)
        .insert(
          ScheduledActivitiesCompanion.insert(
            id: id,
            userId: userId,
            taskId: Value(taskId),
            habitId: Value(habitId),
            categoryId: Value(categoryId),
            title: trimmed,
            notes: Value(_cleanOptional(notes)),
            colorHex: Value(colorHex),
            plannedStart: plannedStartLocal.toUtc().millisecondsSinceEpoch,
            plannedEnd: plannedEndLocal.toUtc().millisecondsSinceEpoch,
            recurrenceRule: Value(recurrenceRule),
            createdAt: now,
            updatedAt: now,
            syncState: Value(SyncFields.upsertState(accountMode)),
          ),
        );

    return (_db.select(
      _db.scheduledActivities,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> updateActivity({
    required ScheduledActivity existing,
    required String accountMode,
    required String title,
    required DateTime plannedStartLocal,
    required DateTime plannedEndLocal,
    String? notes,
    String? colorHex,
    String? recurrenceRule,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Activity title is required.');
    }
    if (!plannedEndLocal.isAfter(plannedStartLocal)) {
      throw ArgumentError('End time must be after start time.');
    }

    final now = SyncFields.nowUtcMs();
    await (_db.update(
      _db.scheduledActivities,
    )..where((t) => t.id.equals(existing.id))).write(
      ScheduledActivitiesCompanion(
        title: Value(trimmed),
        notes: Value(_cleanOptional(notes)),
        colorHex: colorHex != null ? Value(colorHex) : const Value.absent(),
        plannedStart: Value(plannedStartLocal.toUtc().millisecondsSinceEpoch),
        plannedEnd: Value(plannedEndLocal.toUtc().millisecondsSinceEpoch),
        recurrenceRule: Value(recurrenceRule),
        updatedAt: Value(now),
        version: Value(existing.version + 1),
        syncState: Value(SyncFields.upsertState(accountMode)),
      ),
    );
  }

  Future<void> rescheduleActivity({
    required ScheduledActivity existing,
    required String accountMode,
    required DateTime newStartLocal,
  }) async {
    final durationMs = existing.plannedEnd - existing.plannedStart;
    final newStartMs = newStartLocal.toUtc().millisecondsSinceEpoch;
    final now = SyncFields.nowUtcMs();

    await (_db.update(
      _db.scheduledActivities,
    )..where((t) => t.id.equals(existing.id))).write(
      ScheduledActivitiesCompanion(
        plannedStart: Value(newStartMs),
        plannedEnd: Value(newStartMs + durationMs),
        status: const Value('planned'),
        updatedAt: Value(now),
        version: Value(existing.version + 1),
        syncState: Value(SyncFields.upsertState(accountMode)),
      ),
    );
  }

  Future<void> setActivityStatus({
    required ScheduledActivity existing,
    required String accountMode,
    required String status,
    bool alsoCompleteLinkedTask = false,
  }) async {
    final now = SyncFields.nowUtcMs();
    await _db.transaction(() async {
      await (_db.update(
        _db.scheduledActivities,
      )..where((t) => t.id.equals(existing.id))).write(
        ScheduledActivitiesCompanion(
          status: Value(status),
          actualStart: status == 'completed' && existing.actualStart == null
              ? Value(existing.plannedStart)
              : const Value.absent(),
          actualEnd: status == 'completed' ? Value(now) : const Value.absent(),
          updatedAt: Value(now),
          version: Value(existing.version + 1),
          syncState: Value(SyncFields.upsertState(accountMode)),
        ),
      );

      if (alsoCompleteLinkedTask &&
          status == 'completed' &&
          existing.taskId != null) {
        final task = await (_db.select(
          _db.tasks,
        )..where((t) => t.id.equals(existing.taskId!))).getSingleOrNull();
        if (task != null && task.status != 'done') {
          await (_db.update(
            _db.tasks,
          )..where((t) => t.id.equals(task.id))).write(
            TasksCompanion(
              status: const Value('done'),
              completedAt: Value(now),
              updatedAt: Value(now),
              version: Value(task.version + 1),
              syncState: Value(SyncFields.upsertState(accountMode)),
            ),
          );
        }
      }
    });
  }

  Future<void> softDeleteActivity({
    required String activityId,
    required String accountMode,
  }) async {
    final existing = await (_db.select(
      _db.scheduledActivities,
    )..where((t) => t.id.equals(activityId))).getSingleOrNull();
    if (existing == null) return;

    final now = SyncFields.nowUtcMs();
    await (_db.update(
      _db.scheduledActivities,
    )..where((t) => t.id.equals(activityId))).write(
      ScheduledActivitiesCompanion(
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
