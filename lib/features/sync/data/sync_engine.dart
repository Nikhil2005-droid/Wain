import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../data/local/app_database.dart';
import '../../../data/local/sync_fields.dart';
import '../../../data/remote/cloud_sync_remote.dart';
import '../../account/data/pin_service.dart';
import '../domain/sync_conflict.dart';

class SyncRunResult {
  const SyncRunResult({
    required this.pushedCount,
    required this.pulledCount,
    required this.syncedAtUtcMs,
  });

  final int pushedCount;
  final int pulledCount;
  final int syncedAtUtcMs;
}

class _SyncTableAdapter {
  const _SyncTableAdapter({
    required this.remoteTable,
    required this.fetchPendingJson,
    required this.fetchByIdJson,
    required this.upsertFromJson,
    required this.markSynced,
    required this.migrateUserId,
    required this.markLocalOnly,
  });

  final String remoteTable;
  final Future<List<Map<String, dynamic>>> Function(String userId)
  fetchPendingJson;
  final Future<Map<String, dynamic>?> Function(String id) fetchByIdJson;
  final Future<void> Function(Map<String, dynamic> json) upsertFromJson;
  final Future<void> Function(String id, int expectedVersion) markSynced;
  final Future<void> Function(String oldUserId, String newUserId, int nowMs)
  migrateUserId;
  final Future<void> Function(String userId) markLocalOnly;
}

/// Coordinates incremental push/pull sync, local-to-cloud linking, and conflict
/// resolution between Drift SQLite and [CloudSyncRemote].
class SyncEngine {
  SyncEngine({
    required AppDatabase database,
    required CloudSyncRemote remote,
    KeyValueSecretStore? secretStore,
    Uuid uuid = const Uuid(),
  }) : _db = database,
       _remote = remote,
       _secretStore = secretStore,
       _uuid = uuid {
    _adapters = _buildAdapters();
  }

  final AppDatabase _db;
  final CloudSyncRemote _remote;
  final KeyValueSecretStore? _secretStore;
  final Uuid _uuid;
  late final List<_SyncTableAdapter> _adapters;

  List<_SyncTableAdapter> _buildAdapters() {
    _SyncTableAdapter stdAdapter<T extends DataClass, Tbl extends Table>(
      String remoteTable,
      TableInfo<Tbl, T> table,
      TextColumn Function(Tbl) idCol,
      TextColumn Function(Tbl) userCol,
      TextColumn Function(Tbl) syncCol,
      IntColumn Function(Tbl) versionCol,
      Map<String, dynamic> Function(T) toJson,
      Insertable<T> Function(Map<String, dynamic>) fromJson,
      Insertable<T> Function({
        Value<String> userId,
        Value<int> updatedAt,
        Value<String> syncState,
      })
      companionBuilder, {
      int Function(T a, T b)? sortBeforePush,
    }) {
      return _SyncTableAdapter(
        remoteTable: remoteTable,
        fetchPendingJson: (uid) async {
          final rows =
              await (_db.select(table)..where(
                    (t) =>
                        userCol(t).equals(uid) &
                        (syncCol(t).equals('pendingUpsert') |
                            syncCol(t).equals('pendingDelete')),
                  ))
                  .get();
          if (sortBeforePush != null) {
            rows.sort(sortBeforePush);
          }
          return [for (final r in rows) toJson(r)];
        },
        fetchByIdJson: (id) async {
          final row = await (_db.select(
            table,
          )..where((t) => idCol(t).equals(id))).getSingleOrNull();
          return row == null ? null : toJson(row);
        },
        upsertFromJson: (json) =>
            _db.into(table).insertOnConflictUpdate(fromJson(json)),
        markSynced: (id, expectedVersion) =>
            (_db.update(table)..where(
                  (t) =>
                      idCol(t).equals(id) &
                      versionCol(t).equals(expectedVersion),
                ))
                .write(companionBuilder(syncState: const Value('synced'))),
        migrateUserId: (oldUid, newUid, nowMs) =>
            (_db.update(table)..where((t) => userCol(t).equals(oldUid))).write(
              companionBuilder(
                userId: Value(newUid),
                updatedAt: Value(nowMs),
                syncState: const Value('pendingUpsert'),
              ),
            ),
        markLocalOnly: (uid) =>
            (_db.update(table)..where((t) => userCol(t).equals(uid))).write(
              companionBuilder(syncState: const Value('localOnly')),
            ),
      );
    }

    return [
      // UserProfiles uses `id` as the auth UID rather than a separate `userId`.
      _SyncTableAdapter(
        remoteTable: 'user_profiles',
        fetchPendingJson: (uid) async {
          final rows =
              await (_db.select(_db.userProfiles)..where(
                    (t) =>
                        t.id.equals(uid) &
                        (t.syncState.equals('pendingUpsert') |
                            t.syncState.equals('pendingDelete')),
                  ))
                  .get();
          return [for (final r in rows) r.toJson()];
        },
        fetchByIdJson: (id) async {
          final row = await (_db.select(
            _db.userProfiles,
          )..where((t) => t.id.equals(id))).getSingleOrNull();
          return row?.toJson();
        },
        upsertFromJson: (json) => _db
            .into(_db.userProfiles)
            .insertOnConflictUpdate(UserProfile.fromJson(json)),
        markSynced: (id, expectedVersion) =>
            (_db.update(_db.userProfiles)..where(
                  (t) => t.id.equals(id) & t.version.equals(expectedVersion),
                ))
                .write(const UserProfilesCompanion(syncState: Value('synced'))),
        migrateUserId: (oldUid, newUid, nowMs) =>
            (_db.update(
              _db.userProfiles,
            )..where((t) => t.id.equals(oldUid))).write(
              UserProfilesCompanion(
                id: Value(newUid),
                accountMode: const Value('cloudLinked'),
                updatedAt: Value(nowMs),
                syncState: const Value('pendingUpsert'),
              ),
            ),
        markLocalOnly: (uid) =>
            (_db.update(
              _db.userProfiles,
            )..where((t) => t.id.equals(uid))).write(
              const UserProfilesCompanion(
                accountMode: Value('offlineOnly'),
                syncState: Value('localOnly'),
              ),
            ),
      ),
      stdAdapter<UserPreference, $UserPreferencesTable>(
        'user_preferences',
        _db.userPreferences,
        (t) => t.id,
        (t) => t.userId,
        (t) => t.syncState,
        (t) => t.version,
        (r) => r.toJson(),
        UserPreference.fromJson,
        ({
          userId = const Value.absent(),
          updatedAt = const Value.absent(),
          syncState = const Value.absent(),
        }) => UserPreferencesCompanion(
          userId: userId,
          updatedAt: updatedAt,
          syncState: syncState,
        ),
      ),
      stdAdapter<Category, $CategoriesTable>(
        'categories',
        _db.categories,
        (t) => t.id,
        (t) => t.userId,
        (t) => t.syncState,
        (t) => t.version,
        (r) => r.toJson(),
        Category.fromJson,
        ({
          userId = const Value.absent(),
          updatedAt = const Value.absent(),
          syncState = const Value.absent(),
        }) => CategoriesCompanion(
          userId: userId,
          updatedAt: updatedAt,
          syncState: syncState,
        ),
      ),
      stdAdapter<Goal, $GoalsTable>(
        'goals',
        _db.goals,
        (t) => t.id,
        (t) => t.userId,
        (t) => t.syncState,
        (t) => t.version,
        (r) => r.toJson(),
        Goal.fromJson,
        ({
          userId = const Value.absent(),
          updatedAt = const Value.absent(),
          syncState = const Value.absent(),
        }) => GoalsCompanion(
          userId: userId,
          updatedAt: updatedAt,
          syncState: syncState,
        ),
      ),
      stdAdapter<Milestone, $MilestonesTable>(
        'milestones',
        _db.milestones,
        (t) => t.id,
        (t) => t.userId,
        (t) => t.syncState,
        (t) => t.version,
        (r) => r.toJson(),
        Milestone.fromJson,
        ({
          userId = const Value.absent(),
          updatedAt = const Value.absent(),
          syncState = const Value.absent(),
        }) => MilestonesCompanion(
          userId: userId,
          updatedAt: updatedAt,
          syncState: syncState,
        ),
      ),
      stdAdapter<Project, $ProjectsTable>(
        'projects',
        _db.projects,
        (t) => t.id,
        (t) => t.userId,
        (t) => t.syncState,
        (t) => t.version,
        (r) => r.toJson(),
        Project.fromJson,
        ({
          userId = const Value.absent(),
          updatedAt = const Value.absent(),
          syncState = const Value.absent(),
        }) => ProjectsCompanion(
          userId: userId,
          updatedAt: updatedAt,
          syncState: syncState,
        ),
      ),
      stdAdapter<Task, $TasksTable>(
        'tasks',
        _db.tasks,
        (t) => t.id,
        (t) => t.userId,
        (t) => t.syncState,
        (t) => t.version,
        (r) => r.toJson(),
        Task.fromJson,
        ({
          userId = const Value.absent(),
          updatedAt = const Value.absent(),
          syncState = const Value.absent(),
        }) => TasksCompanion(
          userId: userId,
          updatedAt: updatedAt,
          syncState: syncState,
        ),
        // Ensure top-level tasks sync before subtasks for self-FK integrity.
        sortBeforePush: (a, b) => (a.parentTaskId == null ? 0 : 1).compareTo(
          b.parentTaskId == null ? 0 : 1,
        ),
      ),
      stdAdapter<Habit, $HabitsTable>(
        'habits',
        _db.habits,
        (t) => t.id,
        (t) => t.userId,
        (t) => t.syncState,
        (t) => t.version,
        (r) => r.toJson(),
        Habit.fromJson,
        ({
          userId = const Value.absent(),
          updatedAt = const Value.absent(),
          syncState = const Value.absent(),
        }) => HabitsCompanion(
          userId: userId,
          updatedAt: updatedAt,
          syncState: syncState,
        ),
      ),
      stdAdapter<ScheduledActivity, $ScheduledActivitiesTable>(
        'scheduled_activities',
        _db.scheduledActivities,
        (t) => t.id,
        (t) => t.userId,
        (t) => t.syncState,
        (t) => t.version,
        (r) => r.toJson(),
        ScheduledActivity.fromJson,
        ({
          userId = const Value.absent(),
          updatedAt = const Value.absent(),
          syncState = const Value.absent(),
        }) => ScheduledActivitiesCompanion(
          userId: userId,
          updatedAt: updatedAt,
          syncState: syncState,
        ),
      ),
      stdAdapter<HabitCheckIn, $HabitCheckInsTable>(
        'habit_check_ins',
        _db.habitCheckIns,
        (t) => t.id,
        (t) => t.userId,
        (t) => t.syncState,
        (t) => t.version,
        (r) => r.toJson(),
        HabitCheckIn.fromJson,
        ({
          userId = const Value.absent(),
          updatedAt = const Value.absent(),
          syncState = const Value.absent(),
        }) => HabitCheckInsCompanion(
          userId: userId,
          updatedAt: updatedAt,
          syncState: syncState,
        ),
      ),
      stdAdapter<FocusSession, $FocusSessionsTable>(
        'focus_sessions',
        _db.focusSessions,
        (t) => t.id,
        (t) => t.userId,
        (t) => t.syncState,
        (t) => t.version,
        (r) => r.toJson(),
        FocusSession.fromJson,
        ({
          userId = const Value.absent(),
          updatedAt = const Value.absent(),
          syncState = const Value.absent(),
        }) => FocusSessionsCompanion(
          userId: userId,
          updatedAt: updatedAt,
          syncState: syncState,
        ),
      ),
      stdAdapter<Reminder, $RemindersTable>(
        'reminders',
        _db.reminders,
        (t) => t.id,
        (t) => t.userId,
        (t) => t.syncState,
        (t) => t.version,
        (r) => r.toJson(),
        Reminder.fromJson,
        ({
          userId = const Value.absent(),
          updatedAt = const Value.absent(),
          syncState = const Value.absent(),
        }) => RemindersCompanion(
          userId: userId,
          updatedAt: updatedAt,
          syncState: syncState,
        ),
      ),
    ];
  }

  Future<int> countPendingChanges(String userId) async {
    var total = 0;
    for (final adapter in _adapters) {
      final rows = await adapter.fetchPendingJson(userId);
      total += rows.length;
    }
    return total;
  }

  /// Emits the live count of local pending upserts/deletes across all synced
  /// tables so the controller can trigger debounced background auto-sync.
  Stream<int> watchPendingChangeCount(String userId) {
    final sql = '''
SELECT (
  (SELECT COUNT(*) FROM user_profiles WHERE id = ? AND sync_state IN ('pendingUpsert', 'pendingDelete')) +
  (SELECT COUNT(*) FROM user_preferences WHERE user_id = ? AND sync_state IN ('pendingUpsert', 'pendingDelete')) +
  (SELECT COUNT(*) FROM categories WHERE user_id = ? AND sync_state IN ('pendingUpsert', 'pendingDelete')) +
  (SELECT COUNT(*) FROM goals WHERE user_id = ? AND sync_state IN ('pendingUpsert', 'pendingDelete')) +
  (SELECT COUNT(*) FROM milestones WHERE user_id = ? AND sync_state IN ('pendingUpsert', 'pendingDelete')) +
  (SELECT COUNT(*) FROM projects WHERE user_id = ? AND sync_state IN ('pendingUpsert', 'pendingDelete')) +
  (SELECT COUNT(*) FROM tasks WHERE user_id = ? AND sync_state IN ('pendingUpsert', 'pendingDelete')) +
  (SELECT COUNT(*) FROM scheduled_activities WHERE user_id = ? AND sync_state IN ('pendingUpsert', 'pendingDelete')) +
  (SELECT COUNT(*) FROM habits WHERE user_id = ? AND sync_state IN ('pendingUpsert', 'pendingDelete')) +
  (SELECT COUNT(*) FROM habit_check_ins WHERE user_id = ? AND sync_state IN ('pendingUpsert', 'pendingDelete')) +
  (SELECT COUNT(*) FROM focus_sessions WHERE user_id = ? AND sync_state IN ('pendingUpsert', 'pendingDelete')) +
  (SELECT COUNT(*) FROM reminders WHERE user_id = ? AND sync_state IN ('pendingUpsert', 'pendingDelete'))
) AS cnt
''';
    final vars = List.generate(12, (_) => Variable.withString(userId));
    return _db
        .customSelect(
          sql,
          variables: vars,
          readsFrom: {
            _db.userProfiles,
            _db.userPreferences,
            _db.categories,
            _db.goals,
            _db.milestones,
            _db.projects,
            _db.tasks,
            _db.scheduledActivities,
            _db.habits,
            _db.habitCheckIns,
            _db.focusSessions,
            _db.reminders,
          },
        )
        .watchSingle()
        .map((row) => row.read<int>('cnt'));
  }

  Future<int?> getLastSyncedAtMs(String userId) async {
    final row = await (_db.select(
      _db.syncMetadata,
    )..where((t) => t.key.equals('last_synced_at_$userId'))).getSingleOrNull();
    return row == null ? null : int.tryParse(row.value);
  }

  /// Links an existing local offline profile to a newly authenticated cloud user,
  /// migrating ownership atomically and executing an initial sync.
  Future<SyncRunResult> linkLocalAccountToCloud({
    required String localUserId,
    required CloudAuthUser cloudUser,
  }) async {
    // Stage the local PIN digest under the cloud UID before committing the
    // SQLite UID migration so a secret-store write failure cannot strand it.
    String? oldPinKey;
    String? newPinKey;
    var stagedNewPin = false;
    if (localUserId != cloudUser.id && _secretStore != null) {
      oldPinKey = 'wain_pin_digest_$localUserId';
      newPinKey = 'wain_pin_digest_${cloudUser.id}';
      final digest = await _secretStore.read(oldPinKey);
      if (digest != null) {
        await _secretStore.write(newPinKey, digest);
        stagedNewPin = true;
      }
    }

    final now = SyncFields.nowUtcMs();
    try {
      await _db.transaction(() async {
        for (final adapter in _adapters) {
          await adapter.migrateUserId(localUserId, cloudUser.id, now);
        }
        if (cloudUser.email != null) {
          await (_db.update(_db.userProfiles)
                ..where((t) => t.id.equals(cloudUser.id)))
              .write(UserProfilesCompanion(email: Value(cloudUser.email)));
        }
      });
    } catch (_) {
      if (stagedNewPin && newPinKey != null && _secretStore != null) {
        try {
          await _secretStore.delete(newPinKey);
        } catch (_) {}
      }
      rethrow;
    }

    if (stagedNewPin && oldPinKey != null && _secretStore != null) {
      try {
        await _secretStore.delete(oldPinKey);
      } catch (_) {
        // New digest is already stored; old key cleanup can be skipped safely.
      }
    }

    return syncNow(userId: cloudUser.id);
  }

  /// Disconnects Supabase cloud sync and returns the workspace to `offlineOnly`
  /// while keeping all local data intact.
  Future<void> switchToOfflineOnly(String userId) async {
    if (_remote.currentUser != null) {
      await _remote.signOut();
    }
    await _db.transaction(() async {
      for (final adapter in _adapters) {
        await adapter.markLocalOnly(userId);
      }
      await (_db.delete(
        _db.syncOperations,
      )..where((t) => t.userId.equals(userId))).go();
    });
  }

  /// Pulls remote changes with conflict resolution, then pushes newer pending
  /// local changes so stale local edits never clobber newer cloud rows.
  Future<SyncRunResult> syncNow({required String userId}) async {
    if (_remote.currentUser?.id != userId) {
      throw const CloudSyncException(
        'Sign in to the cloud account linked to this workspace before syncing.',
      );
    }
    final pulled = await _pullRemote(userId);
    final pushed = await _pushPending(userId);
    final now = SyncFields.nowUtcMs();
    await _setMetadata('last_synced_at_$userId', '$now', now);
    return SyncRunResult(
      pushedCount: pushed,
      pulledCount: pulled,
      syncedAtUtcMs: now,
    );
  }

  Future<int> _pushPending(String userId) async {
    var pushedTotal = 0;

    for (final adapter in _adapters) {
      final pending = await adapter.fetchPendingJson(userId);
      if (pending.isEmpty) continue;

      final payloadRows = <Map<String, dynamic>>[];
      final versions = <({String id, int version})>[];
      for (final json in pending) {
        final payload = driftJsonToRemoteRow(json);
        if (adapter.remoteTable == 'user_profiles') {
          // The PIN digest lives only in this device's secure store. Sending
          // its enabled flag would lock other devices without a usable PIN.
          payload['pin_enabled'] = false;
          payload['account_mode'] = 'cloudLinked';
        }
        payloadRows.add(payload);
        versions.add((
          id: json['id'] as String,
          version: (json['version'] as int?) ?? 1,
        ));
      }

      try {
        await _remote.upsertRows(table: adapter.remoteTable, rows: payloadRows);
        for (final v in versions) {
          await adapter.markSynced(v.id, v.version);
          await (_db.delete(_db.syncOperations)..where(
                (t) =>
                    t.entityType.equals(adapter.remoteTable) &
                    t.entityId.equals(v.id),
              ))
              .go();
        }
        pushedTotal += payloadRows.length;
      } on CloudSyncException catch (e) {
        final now = SyncFields.nowUtcMs();
        for (final row in payloadRows) {
          final entityId = row['id'] as String;
          await _recordFailedOperation(
            userId: userId,
            entityType: adapter.remoteTable,
            entityId: entityId,
            operation: row['deleted_at'] != null ? 'delete' : 'upsert',
            payloadJson: jsonEncode(row),
            error: e.message,
            nowMs: now,
          );
        }
        rethrow;
      }
    }

    return pushedTotal;
  }

  Future<int> _pullRemote(String userId) async {
    final legacyCursorKey = 'last_pulled_at_$userId';
    final legacyRow = await (_db.select(
      _db.syncMetadata,
    )..where((t) => t.key.equals(legacyCursorKey))).getSingleOrNull();
    final legacySince = legacyRow == null
        ? 0
        : (int.tryParse(legacyRow.value) ?? 0);
    var pulledTotal = 0;

    for (final adapter in _adapters) {
      final tableCursorKey = 'last_pulled_at_${userId}_${adapter.remoteTable}';
      final cursorRow = await (_db.select(
        _db.syncMetadata,
      )..where((t) => t.key.equals(tableCursorKey))).getSingleOrNull();
      final since = cursorRow == null
          ? legacySince
          : (int.tryParse(cursorRow.value) ?? legacySince);
      var tableMaxUpdatedAt = since;

      final remoteRows = await _remote.fetchChangesSince(
        table: adapter.remoteTable,
        userId: userId,
        sinceUpdatedAtMs: since,
      );
      if (remoteRows.isEmpty) continue;

      if (adapter.remoteTable == 'tasks') {
        remoteRows.sort(
          (a, b) => (a['parent_task_id'] == null ? 0 : 1).compareTo(
            b['parent_task_id'] == null ? 0 : 1,
          ),
        );
      }

      await _db.transaction(() async {
        for (final remoteRow in remoteRows) {
          final id = remoteRow['id'] as String;
          final remoteUpdatedAt = (remoteRow['updated_at'] as int?) ?? 0;
          if (remoteUpdatedAt > tableMaxUpdatedAt) {
            tableMaxUpdatedAt = remoteUpdatedAt;
          }

          final localJson = await adapter.fetchByIdJson(id);
          final incoming = remoteRowToDriftJson(remoteRow);
          if (adapter.remoteTable == 'user_profiles') {
            incoming['pinEnabled'] = localJson?['pinEnabled'] ?? false;
            incoming['accountMode'] = 'cloudLinked';
          }
          if (localJson == null) {
            await adapter.upsertFromJson(incoming);
            pulledTotal++;
            continue;
          }

          final winner = resolveSyncConflict(
            local: SyncRecordMetadata(
              updatedAt: (localJson['updatedAt'] as int?) ?? 0,
              version: (localJson['version'] as int?) ?? 1,
              deletedAt: localJson['deletedAt'] as int?,
            ),
            remote: SyncRecordMetadata(
              updatedAt: remoteUpdatedAt,
              version: (remoteRow['version'] as int?) ?? 1,
              deletedAt: remoteRow['deleted_at'] as int?,
            ),
          );

          if (winner == ConflictWinner.remote) {
            await adapter.upsertFromJson(incoming);
            pulledTotal++;
          }
        }
      });

      if (tableMaxUpdatedAt > since) {
        await _setMetadata(
          tableCursorKey,
          '$tableMaxUpdatedAt',
          SyncFields.nowUtcMs(),
        );
      }
    }

    return pulledTotal;
  }

  Future<void> _recordFailedOperation({
    required String userId,
    required String entityType,
    required String entityId,
    required String operation,
    required String payloadJson,
    required String error,
    required int nowMs,
  }) async {
    final existing =
        await (_db.select(_db.syncOperations)
              ..where(
                (t) =>
                    t.entityType.equals(entityType) &
                    t.entityId.equals(entityId),
              )
              ..limit(1))
            .getSingleOrNull();

    if (existing != null) {
      await (_db.update(
        _db.syncOperations,
      )..where((t) => t.id.equals(existing.id))).write(
        SyncOperationsCompanion(
          operation: Value(operation),
          payloadJson: Value(payloadJson),
          attempts: Value(existing.attempts + 1),
          lastError: Value(error),
          updatedAt: Value(nowMs),
        ),
      );
      return;
    }

    await _db
        .into(_db.syncOperations)
        .insert(
          SyncOperationsCompanion.insert(
            id: _uuid.v4(),
            userId: userId,
            entityType: entityType,
            entityId: entityId,
            operation: operation,
            payloadJson: payloadJson,
            attempts: const Value(1),
            lastError: Value(error),
            createdAt: nowMs,
            updatedAt: nowMs,
          ),
        );
  }

  Future<void> _setMetadata(String key, String value, int nowMs) async {
    await _db
        .into(_db.syncMetadata)
        .insertOnConflictUpdate(
          SyncMetadataCompanion.insert(
            key: key,
            value: value,
            updatedAt: nowMs,
          ),
        );
  }
}
