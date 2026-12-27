import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wain/data/local/app_database.dart';
import 'package:wain/data/local/database_provider.dart';
import 'package:wain/data/remote/cloud_sync_remote.dart';
import 'package:wain/features/account/data/account_repository.dart';
import 'package:wain/features/account/data/pin_service.dart';
import 'package:wain/features/account/presentation/account_controller.dart';
import 'package:wain/features/sync/data/sync_engine.dart';
import 'package:wain/features/sync/presentation/sync_controller.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  test('background account reload cannot bypass the local PIN gate', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final secrets = InMemorySecretStore();
    await AccountRepository(
      database: db,
      pinService: PinService(secrets),
    ).createLocalAccount(
      displayName: 'Locked',
      themeMode: ThemeMode.system,
      use24hClock: true,
      weekStartDay: 1,
      pin: '1234',
    );
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        secretStoreProvider.overrideWithValue(secrets),
      ],
    );
    addTearDown(container.dispose);
    expect(
      (await container.read(accountControllerProvider.future)).status,
      AccountGateStatus.locked,
    );
    await container.read(accountControllerProvider.notifier).reloadSession();
    expect(
      container.read(accountControllerProvider).value!.status,
      AccountGateStatus.locked,
    );
    expect(
      await container
          .read(accountControllerProvider.notifier)
          .unlockWithPin('1234'),
      true,
    );
    await container.read(accountControllerProvider.notifier).reloadSession();
    expect(
      container.read(accountControllerProvider).value!.status,
      AccountGateStatus.ready,
    );
  });

  test(
    'failed first cloud sync keeps the migrated workspace accessible',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final secrets = InMemorySecretStore();
      await AccountRepository(
        database: db,
        pinService: PinService(secrets),
      ).createLocalAccount(
        displayName: 'Offline',
        themeMode: ThemeMode.system,
        use24hClock: true,
        weekStartDay: 1,
      );
      final remote = InMemoryCloudSyncRemote();
      final user = await remote.signUp(
        email: 'retry@test.invalid',
        password: 'test',
      );
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          secretStoreProvider.overrideWithValue(secrets),
          cloudSyncRemoteProvider.overrideWithValue(remote),
          autoSyncEnabledProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);
      await container.read(accountControllerProvider.future);
      remote.failNetwork = true;
      await expectLater(
        container
            .read(syncControllerProvider.notifier)
            .connectWithEmail(
              email: 'retry@test.invalid',
              password: 'test',
              isSignUp: false,
            ),
        throwsA(isA<CloudSyncException>()),
      );
      expect(container.read(activeUserIdProvider), user.id);
      expect(
        container
            .read(accountControllerProvider)
            .value!
            .account!
            .profile
            .accountMode,
        'cloudLinked',
      );
      remote.failNetwork = false;
      await container.read(syncControllerProvider.notifier).syncNow();
      expect(
        await SyncEngine(
          database: db,
          remote: remote,
        ).countPendingChanges(user.id),
        0,
      );
    },
  );

  test('cloud profiles preserve each device PIN settings', () async {
    final remote = InMemoryCloudSyncRemote();
    final user = await remote.signUp(
      email: 'pin@test.invalid',
      password: 'test',
    );
    final db1 = AppDatabase.forTesting(NativeDatabase.memory());
    final db2 = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db1.close);
    addTearDown(db2.close);
    final secrets = InMemorySecretStore();
    final repo = AccountRepository(
      database: db1,
      pinService: PinService(secrets),
    );
    final account = await repo.createLocalAccount(
      displayName: 'First device',
      themeMode: ThemeMode.system,
      use24hClock: true,
      weekStartDay: 1,
      pin: '1234',
    );
    final first = SyncEngine(
      database: db1,
      remote: remote,
      secretStore: secrets,
    );
    final second = SyncEngine(database: db2, remote: remote);
    await first.linkLocalAccountToCloud(
      localUserId: account.profile.id,
      cloudUser: user,
    );
    expect(remote.tables['user_profiles']![user.id]!['pin_enabled'], false);
    // Include a legacy server row from an older app that did sync this flag.
    remote.tables['user_profiles']![user.id]!['pin_enabled'] = true;
    await second.syncNow(userId: user.id);
    expect((await db2.select(db2.userProfiles).getSingle()).pinEnabled, false);
    final server = remote.tables['user_profiles']![user.id]!;
    server['display_name'] = 'Updated from second device';
    server['updated_at'] = (server['updated_at'] as int) + 1000;
    server['pin_enabled'] = false;
    await first.syncNow(userId: user.id);
    final profile = await db1.select(db1.userProfiles).getSingle();
    expect(profile.displayName, 'Updated from second device');
    expect(profile.pinEnabled, true);
    expect(await PinService(secrets).verifyPin(user.id, '1234'), true);
  });

  test('sync replays boundary timestamps without missing late rows', () async {
    final remote = InMemoryCloudSyncRemote();
    final user = await remote.signUp(
      email: 'cursor@test.invalid',
      password: 'test',
    );
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final engine = SyncEngine(database: db, remote: remote);
    Map<String, dynamic> row(String id) => {
      'id': id,
      'user_id': user.id,
      'name': id,
      'color_hex': '#4F46E5',
      'icon_key': 'folder',
      'created_at': 1000,
      'updated_at': 1000,
      'deleted_at': null,
      'version': 1,
    };
    await remote.upsertRows(table: 'categories', rows: [row('first')]);
    await engine.syncNow(userId: user.id);
    await remote.upsertRows(table: 'categories', rows: [row('late')]);
    await engine.syncNow(userId: user.id);
    expect(await db.select(db.categories).get(), hasLength(2));
    expect((await engine.syncNow(userId: user.id)).pulledCount, 0);
  });

  test(
    'sync refuses a different cloud identity before changing local rows',
    () async {
      final remote = InMemoryCloudSyncRemote();
      await remote.signUp(email: 'other@test.invalid', password: 'test');
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      await db
          .into(db.categories)
          .insert(
            CategoriesCompanion.insert(
              id: 'category',
              userId: 'original',
              name: 'Private',
              createdAt: 1,
              updatedAt: 1,
              syncState: const Value('pendingUpsert'),
            ),
          );
      await expectLater(
        SyncEngine(database: db, remote: remote).syncNow(userId: 'original'),
        throwsA(isA<CloudSyncException>()),
      );
      expect(remote.tables, isEmpty);
      expect(
        (await db.select(db.categories).getSingle()).syncState,
        'pendingUpsert',
      );
    },
  );
}
