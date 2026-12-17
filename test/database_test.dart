import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wain/data/local/app_database.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('healthCheck succeeds on in-memory Drift database', () async {
    expect(await db.healthCheck(), isTrue);
  });

  test('stores and reads sync-ready UserProfile and UserPreferences', () async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;

    await db
        .into(db.userProfiles)
        .insert(
          UserProfilesCompanion.insert(
            id: 'user-1',
            displayName: 'Nikhil',
            createdAt: now,
            updatedAt: now,
          ),
        );

    await db
        .into(db.userPreferences)
        .insert(
          UserPreferencesCompanion.insert(
            id: 'pref-1',
            userId: 'user-1',
            createdAt: now,
            updatedAt: now,
          ),
        );

    final profile = await db.select(db.userProfiles).getSingle();
    final prefs = await db.select(db.userPreferences).getSingle();

    expect(profile.displayName, 'Nikhil');
    expect(profile.accountMode, 'offlineOnly');
    expect(profile.syncState, 'localOnly');
    expect(profile.version, 1);
    expect(profile.deletedAt, isNull);

    expect(prefs.userId, 'user-1');
    expect(prefs.themeMode, 'system');
    expect(prefs.weekStartDay, DateTime.monday);
  });
}
