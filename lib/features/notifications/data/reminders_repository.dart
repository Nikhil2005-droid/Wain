import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../data/local/app_database.dart';
import '../../../data/local/sync_fields.dart';
import 'notification_service.dart';

/// Local-first repository for M8 Reminders synced with [NotificationService].
class RemindersRepository {
  RemindersRepository({
    required AppDatabase database,
    required NotificationService notificationService,
    Uuid uuid = const Uuid(),
  }) : _db = database,
       _notifications = notificationService,
       _uuid = uuid;

  final AppDatabase _db;
  final NotificationService _notifications;
  final Uuid _uuid;
  Future<void> _opQueue = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final run = _opQueue.then((_) => action());
    _opQueue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Stream<List<Reminder>> watchReminders(String userId) {
    return (_db.select(_db.reminders)
          ..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.remindAt)]))
        .watch();
  }

  Future<Reminder> createReminder({
    required String userId,
    required String accountMode,
    required String title,
    required String targetType,
    String? targetId,
    required DateTime remindAtLocal,
    String repeatRule = 'none',
    int? quietHoursStart,
    int? quietHoursEnd,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Reminder title is required.');
    }

    final id = _uuid.v4();
    final now = SyncFields.nowUtcMs();
    final adjustedLocal = await _notifications.scheduleReminder(
      reminderId: id,
      title: trimmed,
      targetType: targetType,
      fireAtLocal: remindAtLocal,
      repeatDaily: repeatRule == 'daily',
      quietHoursStart: quietHoursStart,
      quietHoursEnd: quietHoursEnd,
    );

    try {
      await _db
          .into(_db.reminders)
          .insert(
            RemindersCompanion.insert(
              id: id,
              userId: userId,
              targetType: Value(targetType),
              targetId: Value(targetId),
              title: trimmed,
              remindAt: adjustedLocal.toUtc().millisecondsSinceEpoch,
              repeatRule: Value(repeatRule),
              createdAt: now,
              updatedAt: now,
              syncState: Value(SyncFields.upsertState(accountMode)),
            ),
          );
    } catch (_) {
      await _notifications.cancelReminder(id);
      rethrow;
    }

    return (_db.select(
      _db.reminders,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> toggleReminder({
    required Reminder reminder,
    required String accountMode,
    int? quietHoursStart,
    int? quietHoursEnd,
  }) => _serialized(() async {
    final fresh =
        await (_db.select(_db.reminders)
              ..where((t) => t.id.equals(reminder.id) & t.deletedAt.isNull()))
            .getSingleOrNull();
    if (fresh == null) return;

    final nextEnabled = !fresh.isEnabled;
    final now = SyncFields.nowUtcMs();
    int? adjustedRemindAtMs;

    if (nextEnabled) {
      final localTime = DateTime.fromMillisecondsSinceEpoch(
        fresh.remindAt,
        isUtc: true,
      ).toLocal();
      final adjustedLocal = await _notifications.scheduleReminder(
        reminderId: fresh.id,
        title: fresh.title,
        targetType: fresh.targetType,
        fireAtLocal: localTime,
        repeatDaily: fresh.repeatRule == 'daily',
        quietHoursStart: quietHoursStart,
        quietHoursEnd: quietHoursEnd,
      );
      adjustedRemindAtMs = adjustedLocal.toUtc().millisecondsSinceEpoch;
    } else {
      await _notifications.cancelReminder(fresh.id);
    }

    await (_db.update(
      _db.reminders,
    )..where((t) => t.id.equals(fresh.id))).write(
      RemindersCompanion(
        isEnabled: Value(nextEnabled),
        remindAt: adjustedRemindAtMs != null
            ? Value(adjustedRemindAtMs)
            : const Value.absent(),
        updatedAt: Value(now),
        version: Value(fresh.version + 1),
        syncState: Value(SyncFields.upsertState(accountMode)),
      ),
    );
  });

  /// Re-schedules all enabled future/daily reminders so quiet-hour edits take effect immediately.
  Future<void> rescheduleAllEnabled({
    required String userId,
    required String accountMode,
    int? quietHoursStart,
    int? quietHoursEnd,
  }) => _serialized(() async {
    final candidateIds =
        await (_db.select(_db.reminders)..where(
              (t) =>
                  t.userId.equals(userId) &
                  t.isEnabled.equals(true) &
                  t.deletedAt.isNull(),
            ))
            .map((r) => r.id)
            .get();

    final nowMs = SyncFields.nowUtcMs();
    for (final id in candidateIds) {
      final fresh =
          await (_db.select(_db.reminders)..where(
                (t) =>
                    t.id.equals(id) &
                    t.isEnabled.equals(true) &
                    t.deletedAt.isNull(),
              ))
              .getSingleOrNull();
      if (fresh == null) continue;
      // Do not reschedule past one-time reminders that already fired.
      if (fresh.repeatRule != 'daily' && fresh.remindAt <= nowMs) continue;

      final localTime = DateTime.fromMillisecondsSinceEpoch(
        fresh.remindAt,
        isUtc: true,
      ).toLocal();
      final adjustedLocal = await _notifications.scheduleReminder(
        reminderId: fresh.id,
        title: fresh.title,
        targetType: fresh.targetType,
        fireAtLocal: localTime,
        repeatDaily: fresh.repeatRule == 'daily',
        quietHoursStart: quietHoursStart,
        quietHoursEnd: quietHoursEnd,
      );
      final adjustedMs = adjustedLocal.toUtc().millisecondsSinceEpoch;
      if (adjustedMs != fresh.remindAt) {
        final writeNow = SyncFields.nowUtcMs();
        await (_db.update(
          _db.reminders,
        )..where((t) => t.id.equals(fresh.id))).write(
          RemindersCompanion(
            remindAt: Value(adjustedMs),
            updatedAt: Value(writeNow),
            version: Value(fresh.version + 1),
            syncState: Value(SyncFields.upsertState(accountMode)),
          ),
        );
      }
    }
  });

  Future<void> softDeleteReminder({
    required String reminderId,
    required String accountMode,
  }) => _serialized(() async {
    final existing = await (_db.select(
      _db.reminders,
    )..where((t) => t.id.equals(reminderId))).getSingleOrNull();
    if (existing == null) return;

    await _notifications.cancelReminder(reminderId);
    final now = SyncFields.nowUtcMs();
    await (_db.update(
      _db.reminders,
    )..where((t) => t.id.equals(reminderId))).write(
      RemindersCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        version: Value(existing.version + 1),
        syncState: Value(SyncFields.deleteState(accountMode)),
      ),
    );
  });
}
