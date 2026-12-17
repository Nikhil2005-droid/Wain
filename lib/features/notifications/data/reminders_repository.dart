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

    return (_db.select(
      _db.reminders,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> toggleReminder({
    required Reminder reminder,
    required String accountMode,
    int? quietHoursStart,
    int? quietHoursEnd,
  }) async {
    final nextEnabled = !reminder.isEnabled;
    final now = SyncFields.nowUtcMs();

    if (nextEnabled) {
      final localTime = DateTime.fromMillisecondsSinceEpoch(
        reminder.remindAt,
        isUtc: true,
      ).toLocal();
      await _notifications.scheduleReminder(
        reminderId: reminder.id,
        title: reminder.title,
        targetType: reminder.targetType,
        fireAtLocal: localTime,
        repeatDaily: reminder.repeatRule == 'daily',
        quietHoursStart: quietHoursStart,
        quietHoursEnd: quietHoursEnd,
      );
    } else {
      await _notifications.cancelReminder(reminder.id);
    }

    await (_db.update(
      _db.reminders,
    )..where((t) => t.id.equals(reminder.id))).write(
      RemindersCompanion(
        isEnabled: Value(nextEnabled),
        updatedAt: Value(now),
        version: Value(reminder.version + 1),
        syncState: Value(SyncFields.upsertState(accountMode)),
      ),
    );
  }

  Future<void> softDeleteReminder({
    required String reminderId,
    required String accountMode,
  }) async {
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
  }
}
