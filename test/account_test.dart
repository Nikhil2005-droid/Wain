import 'package:drift/drift.dart'
    show BooleanExpressionOperators, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wain/core/services/workspace_backup_service.dart';
import 'package:wain/data/local/app_database.dart';
import 'package:wain/features/account/data/account_repository.dart';
import 'package:wain/features/account/data/pin_service.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });
  late AppDatabase db;
  late InMemorySecretStore secretStore;
  late PinService pinService;
  late AccountRepository repository;
  late WorkspaceBackupService backupService;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    secretStore = InMemorySecretStore();
    pinService = PinService(secretStore);
    repository = AccountRepository(database: db, pinService: pinService);
    backupService = WorkspaceBackupService(db);
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'PinService validates, hashes, verifies, and clears 4-digit PINs',
    () async {
      expect(PinService.isValidPinFormat('1234'), isTrue);
      expect(PinService.isValidPinFormat('123'), isFalse);
      expect(PinService.isValidPinFormat('ab12'), isFalse);

      await pinService.setPin('u1', '2580');
      expect(await pinService.hasPin('u1'), isTrue);
      expect(await pinService.verifyPin('u1', '2580'), isTrue);
      expect(await pinService.verifyPin('u1', '0000'), isFalse);

      await pinService.clearPin('u1');
      expect(await pinService.hasPin('u1'), isFalse);
      expect(await pinService.verifyPin('u1', '2580'), isFalse);
    },
  );

  test(
    'AccountRepository creates, updates profile/prefs, and toggles PIN',
    () async {
      expect(await repository.loadActiveAccount(), isNull);

      final created = await repository.createLocalAccount(
        displayName: '  Nikhil  ',
        email: 'nikhil@example.com',
        themeMode: ThemeMode.dark,
        use24hClock: true,
        weekStartDay: DateTime.sunday,
        pin: '1357',
      );

      expect(created.profile.displayName, 'Nikhil');
      expect(created.profile.email, 'nikhil@example.com');
      expect(created.profile.pinEnabled, isTrue);
      expect(created.profile.accountMode, 'offlineOnly');
      expect(created.preferences.themeMode, 'dark');
      expect(created.preferences.use24hClock, isTrue);
      expect(created.preferences.weekStartDay, DateTime.sunday);
      expect(
        await repository.verifyPin(userId: created.profile.id, pin: '1357'),
        isTrue,
      );

      final updatedPrefs = await repository.updatePreferences(
        userId: created.profile.id,
        themeMode: ThemeMode.light,
        use24hClock: false,
      );
      expect(updatedPrefs.preferences.themeMode, 'light');
      expect(updatedPrefs.preferences.use24hClock, isFalse);
      expect(updatedPrefs.preferences.version, 2);

      final disabled = await repository.disablePinLock(
        userId: created.profile.id,
      );
      expect(disabled.profile.pinEnabled, isFalse);
      expect(
        await repository.verifyPin(userId: created.profile.id, pin: '1357'),
        isFalse,
      );
    },
  );

  test(
    'WorkspaceBackupService round-trips JSON and rejects invalid payloads',
    () async {
      await repository.createLocalAccount(
        displayName: 'Nikhil',
        email: 'nikhil@example.com',
        themeMode: ThemeMode.dark,
        use24hClock: true,
        weekStartDay: DateTime.monday,
        pin: '9999',
      );

      final exported = await backupService.exportJson();
      expect(exported.contains('9999'), isFalse);
      expect(exported.contains('"app": "wain"'), isTrue);

      final targetDb = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(targetDb.close);
      final targetBackup = WorkspaceBackupService(targetDb);
      final targetRepo = AccountRepository(
        database: targetDb,
        pinService: PinService(InMemorySecretStore()),
      );

      await targetBackup.importJson(exported);
      final restored = await targetRepo.loadActiveAccount();

      expect(restored, isNotNull);
      expect(restored!.profile.displayName, 'Nikhil');
      expect(restored.profile.email, 'nikhil@example.com');
      expect(restored.profile.pinEnabled, isFalse);
      expect(restored.preferences.themeMode, 'dark');
      expect(restored.preferences.use24hClock, isTrue);

      expect(
        () => targetBackup.importJson('{"app": "other"}'),
        throwsA(isA<BackupFormatException>()),
      );
      expect(
        () => targetBackup.importJson('{not valid json'),
        throwsA(isA<BackupFormatException>()),
      );
    },
  );

  test(
    'AccountRepository.updatePreferences recovers cleanly from duplicate preference rows',
    () async {
      final created = await repository.createLocalAccount(
        displayName: 'Nikhil',
        themeMode: ThemeMode.light,
        use24hClock: false,
        weekStartDay: DateTime.monday,
      );

      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      await db
          .into(db.userPreferences)
          .insert(
            UserPreferencesCompanion.insert(
              id: 'dup-pref-older',
              userId: created.profile.id,
              createdAt: now - 10000,
              updatedAt: now - 10000,
            ),
          );

      final updated = await repository.updatePreferences(
        userId: created.profile.id,
        themeMode: ThemeMode.dark,
        use24hClock: true,
      );
      expect(updated.preferences.themeMode, 'dark');
      expect(updated.preferences.use24hClock, isTrue);

      final remainingActive =
          await (db.select(db.userPreferences)..where(
                (t) =>
                    t.userId.equals(created.profile.id) & t.deletedAt.isNull(),
              ))
              .get();
      expect(remainingActive.length, 1);
    },
  );
}
