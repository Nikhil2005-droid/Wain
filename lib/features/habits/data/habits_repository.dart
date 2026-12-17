import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../data/local/app_database.dart';
import '../../../data/local/sync_fields.dart';
import '../domain/habit_logic.dart';

/// Local-first repository for M5: Habits and daily HabitCheckIns.
class HabitsRepository {
  HabitsRepository({required AppDatabase database, Uuid uuid = const Uuid()})
    : _db = database,
      _uuid = uuid;

  final AppDatabase _db;
  final Uuid _uuid;

  Stream<List<Habit>> watchHabits(String userId) {
    return (_db.select(_db.habits)
          ..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.isPaused),
            (t) => OrderingTerm.asc(t.createdAt),
          ]))
        .watch();
  }

  Stream<List<HabitCheckIn>> watchAllCheckIns(String userId) {
    return (_db.select(
      _db.habitCheckIns,
    )..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())).watch();
  }

  Future<Habit> createHabit({
    required String userId,
    required String accountMode,
    required String title,
    String? notes,
    String? categoryId,
    String colorHex = '#10B981',
    String targetType = 'binary',
    int targetValue = 1,
    String targetUnit = '',
    String frequencyType = 'daily',
    String frequencyDays = '1,2,3,4,5,6,7',
    int timesPerWeek = 7,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Habit title is required.');
    }

    final id = _uuid.v4();
    final now = SyncFields.nowUtcMs();
    await _db
        .into(_db.habits)
        .insert(
          HabitsCompanion.insert(
            id: id,
            userId: userId,
            categoryId: Value(categoryId),
            title: trimmed,
            notes: Value(_cleanOptional(notes)),
            colorHex: Value(colorHex),
            targetType: Value(targetType),
            targetValue: Value(
              targetType == 'binary' ? 1 : targetValue.clamp(1, 100000),
            ),
            targetUnit: Value(targetType == 'binary' ? '' : targetUnit.trim()),
            frequencyType: Value(frequencyType),
            frequencyDays: Value(frequencyDays),
            timesPerWeek: Value(timesPerWeek.clamp(1, 7)),
            createdAt: now,
            updatedAt: now,
            syncState: Value(SyncFields.upsertState(accountMode)),
          ),
        );

    return (_db.select(_db.habits)..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> updateHabit({
    required Habit existing,
    required String accountMode,
    required String title,
    String? notes,
    required String colorHex,
    required String targetType,
    required int targetValue,
    required String targetUnit,
    required String frequencyType,
    required String frequencyDays,
    required int timesPerWeek,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Habit title is required.');
    }

    final now = SyncFields.nowUtcMs();
    await (_db.update(
      _db.habits,
    )..where((t) => t.id.equals(existing.id))).write(
      HabitsCompanion(
        title: Value(trimmed),
        notes: Value(_cleanOptional(notes)),
        colorHex: Value(colorHex),
        targetType: Value(targetType),
        targetValue: Value(
          targetType == 'binary' ? 1 : targetValue.clamp(1, 100000),
        ),
        targetUnit: Value(targetType == 'binary' ? '' : targetUnit.trim()),
        frequencyType: Value(frequencyType),
        frequencyDays: Value(frequencyDays),
        timesPerWeek: Value(timesPerWeek.clamp(1, 7)),
        updatedAt: Value(now),
        version: Value(existing.version + 1),
        syncState: Value(SyncFields.upsertState(accountMode)),
      ),
    );
  }

  Future<void> togglePauseHabit({
    required Habit habit,
    required String accountMode,
  }) async {
    final now = SyncFields.nowUtcMs();
    await (_db.update(_db.habits)..where((t) => t.id.equals(habit.id))).write(
      HabitsCompanion(
        isPaused: Value(!habit.isPaused),
        updatedAt: Value(now),
        version: Value(habit.version + 1),
        syncState: Value(SyncFields.upsertState(accountMode)),
      ),
    );
  }

  Future<void> softDeleteHabit({
    required String habitId,
    required String accountMode,
  }) async {
    final now = SyncFields.nowUtcMs();
    await _db.transaction(() async {
      final existing = await (_db.select(
        _db.habits,
      )..where((t) => t.id.equals(habitId))).getSingleOrNull();
      if (existing == null) return;

      await (_db.update(_db.habits)..where((t) => t.id.equals(habitId))).write(
        HabitsCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
          version: Value(existing.version + 1),
          syncState: Value(SyncFields.deleteState(accountMode)),
        ),
      );

      final checkIns = await (_db.select(
        _db.habitCheckIns,
      )..where((t) => t.habitId.equals(habitId) & t.deletedAt.isNull())).get();
      for (final ci in checkIns) {
        await (_db.update(
          _db.habitCheckIns,
        )..where((t) => t.id.equals(ci.id))).write(
          HabitCheckInsCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
            version: Value(ci.version + 1),
            syncState: Value(SyncFields.deleteState(accountMode)),
          ),
        );
      }
    });
  }

  Future<HabitCheckIn> upsertCheckIn({
    required String userId,
    required String accountMode,
    required String habitId,
    required DateTime dateLocal,
    required int value,
    String status = 'completed',
    String? note,
  }) {
    final dateKey = formatDateKey(dateLocal);
    return _db.transaction(() async {
      final now = SyncFields.nowUtcMs();
      final existing =
          await (_db.select(_db.habitCheckIns)
                ..where(
                  (t) =>
                      t.habitId.equals(habitId) & t.checkInDate.equals(dateKey),
                )
                ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])
                ..limit(1))
              .getSingleOrNull();

      if (existing != null) {
        await (_db.update(
          _db.habitCheckIns,
        )..where((t) => t.id.equals(existing.id))).write(
          HabitCheckInsCompanion(
            value: Value(value),
            status: Value(status),
            note: Value(_cleanOptional(note)),
            deletedAt: const Value(null),
            updatedAt: Value(now),
            version: Value(existing.version + 1),
            syncState: Value(SyncFields.upsertState(accountMode)),
          ),
        );
        return (_db.select(
          _db.habitCheckIns,
        )..where((t) => t.id.equals(existing.id))).getSingle();
      }

      final id = _uuid.v4();
      await _db
          .into(_db.habitCheckIns)
          .insert(
            HabitCheckInsCompanion.insert(
              id: id,
              userId: userId,
              habitId: habitId,
              checkInDate: dateKey,
              value: Value(value),
              status: Value(status),
              note: Value(_cleanOptional(note)),
              createdAt: now,
              updatedAt: now,
              syncState: Value(SyncFields.upsertState(accountMode)),
            ),
          );
      return (_db.select(
        _db.habitCheckIns,
      )..where((t) => t.id.equals(id))).getSingle();
    });
  }

  /// Atomically increments today's completed value inside a DB transaction so
  /// rapid `+1` taps never lose updates or insert duplicate rows.
  Future<HabitCheckIn> incrementCheckIn({
    required String userId,
    required String accountMode,
    required String habitId,
    required DateTime dateLocal,
    int delta = 1,
  }) {
    final dateKey = formatDateKey(dateLocal);
    return _db.transaction(() async {
      final now = SyncFields.nowUtcMs();
      final existing =
          await (_db.select(_db.habitCheckIns)
                ..where(
                  (t) =>
                      t.habitId.equals(habitId) & t.checkInDate.equals(dateKey),
                )
                ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])
                ..limit(1))
              .getSingleOrNull();

      final currentValue =
          (existing != null &&
              existing.deletedAt == null &&
              existing.status == 'completed')
          ? existing.value
          : 0;
      final sum = currentValue + delta;
      final nextValue = sum < 1 ? 1 : sum;

      if (existing != null) {
        await (_db.update(
          _db.habitCheckIns,
        )..where((t) => t.id.equals(existing.id))).write(
          HabitCheckInsCompanion(
            value: Value(nextValue),
            status: const Value('completed'),
            deletedAt: const Value(null),
            updatedAt: Value(now),
            version: Value(existing.version + 1),
            syncState: Value(SyncFields.upsertState(accountMode)),
          ),
        );
        return (_db.select(
          _db.habitCheckIns,
        )..where((t) => t.id.equals(existing.id))).getSingle();
      }

      final id = _uuid.v4();
      await _db
          .into(_db.habitCheckIns)
          .insert(
            HabitCheckInsCompanion.insert(
              id: id,
              userId: userId,
              habitId: habitId,
              checkInDate: dateKey,
              value: Value(nextValue),
              status: const Value('completed'),
              createdAt: now,
              updatedAt: now,
              syncState: Value(SyncFields.upsertState(accountMode)),
            ),
          );
      return (_db.select(
        _db.habitCheckIns,
      )..where((t) => t.id.equals(id))).getSingle();
    });
  }

  Future<void> removeCheckIn({
    required String habitId,
    required DateTime dateLocal,
    required String accountMode,
  }) async {
    final dateKey = formatDateKey(dateLocal);
    final existing =
        await (_db.select(_db.habitCheckIns)
              ..where(
                (t) =>
                    t.habitId.equals(habitId) &
                    t.checkInDate.equals(dateKey) &
                    t.deletedAt.isNull(),
              )
              ..limit(1))
            .getSingleOrNull();
    if (existing == null) return;

    final now = SyncFields.nowUtcMs();
    await (_db.update(
      _db.habitCheckIns,
    )..where((t) => t.id.equals(existing.id))).write(
      HabitCheckInsCompanion(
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
