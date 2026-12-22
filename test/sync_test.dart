import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wain/data/local/app_database.dart';
import 'package:wain/data/local/sync_fields.dart';
import 'package:wain/data/remote/cloud_sync_remote.dart';
import 'package:wain/features/account/data/account_repository.dart';
import 'package:wain/features/account/data/pin_service.dart';
import 'package:wain/features/sync/data/sync_engine.dart';
import 'package:wain/features/sync/domain/sync_conflict.dart';
import 'package:wain/features/tasks/data/tasks_repository.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  test(
    'resolveSyncConflict and row mappers preserve tombstones and casing',
    () {
      expect(
        resolveSyncConflict(
          local: const SyncRecordMetadata(
            updatedAt: 1000,
            version: 1,
            deletedAt: null,
          ),
          remote: const SyncRecordMetadata(
            updatedAt: 2000,
            version: 1,
            deletedAt: 2000,
          ),
        ),
        ConflictWinner.remote,
      );

      expect(
        resolveSyncConflict(
          local: const SyncRecordMetadata(
            updatedAt: 2000,
            version: 2,
            deletedAt: null,
          ),
          remote: const SyncRecordMetadata(
            updatedAt: 2000,
            version: 2,
            deletedAt: 2000,
          ),
        ),
        ConflictWinner.remote,
      );

      final remoteRow = driftJsonToRemoteRow({
        'id': 'p1',
        'userId': 'u1',
        'use24hClock': true,
        'syncState': 'pendingUpsert',
      });
      expect(remoteRow['user_id'], 'u1');
      expect(remoteRow['use_24h_clock'], isTrue);
      expect(remoteRow.containsKey('syncState'), isFalse);

      final driftJson = remoteRowToDriftJson(remoteRow);
      expect(driftJson['userId'], 'u1');
      expect(driftJson['use24hClock'], isTrue);
      expect(driftJson['syncState'], 'synced');
    },
  );

  test(
    'SyncEngine links offline account, handles retryable network failures, syncs across two devices, and disconnects cleanly',
    () async {
      final remote = InMemoryCloudSyncRemote();

      // Device 1 starts completely offline with a PIN-protected local account + tasks.
      final db1 = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db1.close);
      final store1 = InMemorySecretStore();
      final pin1 = PinService(store1);
      final accountRepo1 = AccountRepository(database: db1, pinService: pin1);
      final tasksRepo1 = TasksRepository(database: db1);
      final sync1 = SyncEngine(
        database: db1,
        remote: remote,
        secretStore: store1,
      );

      final localAccount = await accountRepo1.createLocalAccount(
        displayName: 'Nikhil',
        themeMode: ThemeMode.dark,
        use24hClock: true,
        weekStartDay: DateTime.monday,
        pin: '1234',
      );
      final parentTask = await tasksRepo1.createTask(
        userId: localAccount.profile.id,
        accountMode: 'offlineOnly',
        title: 'Sync parent task',
      );
      await tasksRepo1.createTask(
        userId: localAccount.profile.id,
        accountMode: 'offlineOnly',
        title: 'Sync subtask',
        parentTaskId: parentTask.id,
      );

      // Link Device 1 to Supabase Cloud.
      final cloudUser = await remote.signUp(
        email: 'nikhil@wain.app',
        password: 'password123',
      );
      final initialSync = await sync1.linkLocalAccountToCloud(
        localUserId: localAccount.profile.id,
        cloudUser: cloudUser,
      );

      expect(initialSync.pushedCount, 4); // profile, prefs, parentTask, subtask
      expect(await sync1.countPendingChanges(cloudUser.id), 0);
      // PIN still works under the migrated cloud UID!
      expect(await pin1.verifyPin(cloudUser.id, '1234'), isTrue);

      // Device 2 signs in and pulls Device 1's data.
      final db2 = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db2.close);
      final sync2 = SyncEngine(database: db2, remote: remote);
      final tasksRepo2 = TasksRepository(database: db2);

      final pullResult = await sync2.syncNow(userId: cloudUser.id);
      expect(pullResult.pulledCount, 4);
      final device2Tasks = await tasksRepo2.watchTasks(cloudUser.id).first;
      expect(device2Tasks.length, 2);

      // Simulate offline failure on Device 1 edit -> queued in SyncOperations, then recovers.
      final latestParent1 = (await tasksRepo1.watchTasks(cloudUser.id).first)
          .firstWhere((t) => t.id == parentTask.id);
      await tasksRepo1.updateTask(
        existing: latestParent1,
        accountMode: 'cloudLinked',
        title: 'Edited offline on D1',
        priority: 1,
      );

      remote.failNetwork = true;
      await expectLater(
        sync1.syncNow(userId: cloudUser.id),
        throwsA(isA<CloudSyncException>()),
      );
      expect(await sync1.countPendingChanges(cloudUser.id), 1);

      remote.failNetwork = false;
      final recovered = await sync1.syncNow(userId: cloudUser.id);
      expect(recovered.pushedCount, 1);
      expect(await sync1.countPendingChanges(cloudUser.id), 0);

      // Device 2 pulls the updated task.
      await sync2.syncNow(userId: cloudUser.id);
      final updatedOnD2 = (await tasksRepo2.watchTasks(cloudUser.id).first)
          .firstWhere((t) => t.id == parentTask.id);
      expect(updatedOnD2.title, 'Edited offline on D1');

      // Device 1 switches back to Offline-Only without losing local data.
      await sync1.switchToOfflineOnly(cloudUser.id);
      final reloadedProfile = await accountRepo1.loadActiveAccount();
      expect(reloadedProfile?.profile.accountMode, 'offlineOnly');
      expect((await tasksRepo1.watchTasks(cloudUser.id).first).length, 2);
    },
  );

  test(
    'SyncEngine pulls newer remote change before pushing stale pending local edit',
    () async {
      final remote = InMemoryCloudSyncRemote();
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final accountRepo = AccountRepository(
        database: db,
        pinService: PinService(InMemorySecretStore()),
      );
      final tasksRepo = TasksRepository(database: db);
      final sync = SyncEngine(database: db, remote: remote);

      final account = await accountRepo.createLocalAccount(
        displayName: 'Nikhil',
        themeMode: ThemeMode.system,
        use24hClock: false,
        weekStartDay: DateTime.monday,
      );
      final task = await tasksRepo.createTask(
        userId: account.profile.id,
        accountMode: 'offlineOnly',
        title: 'Local draft',
      );

      final cloudUser = await remote.signUp(
        email: 'pullfirst@wain.app',
        password: 'password123',
      );
      await sync.linkLocalAccountToCloud(
        localUserId: account.profile.id,
        cloudUser: cloudUser,
      );

      // Simulate a newer cloud edit for the same task, plus a stale local pending edit.
      final futureMs = DateTime.now()
          .toUtc()
          .add(const Duration(minutes: 5))
          .millisecondsSinceEpoch;
      final currentRemote = Map<String, dynamic>.from(
        remote.tables['tasks']![task.id]!,
      );
      currentRemote['title'] = 'Newer cloud title';
      currentRemote['updated_at'] = futureMs;
      currentRemote['version'] = 5;
      remote.tables['tasks']![task.id] = currentRemote;

      final localTask = (await tasksRepo.watchTasks(cloudUser.id).first).single;
      await tasksRepo.updateTask(
        existing: localTask,
        accountMode: 'cloudLinked',
        title: 'Older local edit',
        priority: TaskPriority.low,
      );

      await sync.syncNow(userId: cloudUser.id);

      final resolvedLocal =
          (await tasksRepo.watchTasks(cloudUser.id).first).single;
      expect(resolvedLocal.title, 'Newer cloud title');
      expect(remote.tables['tasks']![task.id]!['title'], 'Newer cloud title');
    },
  );

  test(
    'SyncEngine.watchPendingChangeCount tracks pending edits reactively',
    () async {
      final remote = InMemoryCloudSyncRemote();
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final accountRepo = AccountRepository(
        database: db,
        pinService: PinService(InMemorySecretStore()),
      );
      final tasksRepo = TasksRepository(database: db);
      final sync = SyncEngine(database: db, remote: remote);

      final account = await accountRepo.createLocalAccount(
        displayName: 'Nikhil',
        themeMode: ThemeMode.system,
        use24hClock: false,
        weekStartDay: DateTime.monday,
      );
      final cloudUser = await remote.signUp(
        email: 'autosync@wain.app',
        password: 'password123',
      );
      await sync.linkLocalAccountToCloud(
        localUserId: account.profile.id,
        cloudUser: cloudUser,
      );

      expect(await sync.watchPendingChangeCount(cloudUser.id).first, 0);

      await tasksRepo.createTask(
        userId: cloudUser.id,
        accountMode: 'cloudLinked',
        title: 'Trigger auto-sync',
      );
      expect(await sync.watchPendingChangeCount(cloudUser.id).first, 1);

      await sync.syncNow(userId: cloudUser.id);
      expect(await sync.watchPendingChangeCount(cloudUser.id).first, 0);
    },
  );
}
