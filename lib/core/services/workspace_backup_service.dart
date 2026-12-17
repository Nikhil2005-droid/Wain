import 'dart:convert';

import 'package:drift/drift.dart';

import '../../data/local/app_database.dart';

/// Exception thrown when a Wain workspace JSON backup fails validation.
class BackupFormatException implements Exception {
  const BackupFormatException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Serializes and restores Wain's local workspace data as portable JSON.
class WorkspaceBackupService {
  const WorkspaceBackupService(this._db);

  static const int currentSchemaVersion = 4;
  static const String appIdentifier = 'wain';

  final AppDatabase _db;

  Future<String> exportJson() async {
    final payload = await _db.transaction(() async {
      final profile =
          await (_db.select(_db.userProfiles)
                ..where((t) => t.deletedAt.isNull())
                ..orderBy([(t) => OrderingTerm.asc(t.createdAt)])
                ..limit(1))
              .getSingleOrNull();

      if (profile == null) {
        throw const BackupFormatException(
          'Create a local account before exporting a backup.',
        );
      }

      final prefs =
          await (_db.select(_db.userPreferences)
                ..where(
                  (t) => t.userId.equals(profile.id) & t.deletedAt.isNull(),
                )
                ..limit(1))
              .getSingleOrNull();

      final categories =
          await (_db.select(_db.categories)..where(
                (t) => t.userId.equals(profile.id) & t.deletedAt.isNull(),
              ))
              .get();
      final goals =
          await (_db.select(_db.goals)..where(
                (t) => t.userId.equals(profile.id) & t.deletedAt.isNull(),
              ))
              .get();
      final milestones =
          await (_db.select(_db.milestones)..where(
                (t) => t.userId.equals(profile.id) & t.deletedAt.isNull(),
              ))
              .get();
      final projects =
          await (_db.select(_db.projects)..where(
                (t) => t.userId.equals(profile.id) & t.deletedAt.isNull(),
              ))
              .get();
      final tasks =
          await (_db.select(_db.tasks)..where(
                (t) => t.userId.equals(profile.id) & t.deletedAt.isNull(),
              ))
              .get();
      final activities =
          await (_db.select(_db.scheduledActivities)..where(
                (t) => t.userId.equals(profile.id) & t.deletedAt.isNull(),
              ))
              .get();
      final habits =
          await (_db.select(_db.habits)..where(
                (t) => t.userId.equals(profile.id) & t.deletedAt.isNull(),
              ))
              .get();
      final habitCheckIns =
          await (_db.select(_db.habitCheckIns)..where(
                (t) => t.userId.equals(profile.id) & t.deletedAt.isNull(),
              ))
              .get();
      final focusSessions =
          await (_db.select(_db.focusSessions)..where(
                (t) => t.userId.equals(profile.id) & t.deletedAt.isNull(),
              ))
              .get();
      final reminders =
          await (_db.select(_db.reminders)..where(
                (t) => t.userId.equals(profile.id) & t.deletedAt.isNull(),
              ))
              .get();

      return <String, Object?>{
        'app': appIdentifier,
        'schemaVersion': currentSchemaVersion,
        'exportedAtUtc': DateTime.now().toUtc().toIso8601String(),
        'profile': {
          'id': profile.id,
          'displayName': profile.displayName,
          'email': profile.email,
          'avatarKey': profile.avatarKey,
          'accountMode': profile.accountMode,
          'createdAt': profile.createdAt,
          'updatedAt': profile.updatedAt,
          'version': profile.version,
        },
        'preferences': prefs == null
            ? null
            : {
                'id': prefs.id,
                'userId': prefs.userId,
                'themeMode': prefs.themeMode,
                'accentColorHex': prefs.accentColorHex,
                'use24hClock': prefs.use24hClock,
                'weekStartDay': prefs.weekStartDay,
                'quietHoursStart': prefs.quietHoursStart,
                'quietHoursEnd': prefs.quietHoursEnd,
                'createdAt': prefs.createdAt,
                'updatedAt': prefs.updatedAt,
                'version': prefs.version,
              },
        'categories': [for (final c in categories) c.toJson()],
        'goals': [for (final g in goals) g.toJson()],
        'milestones': [for (final m in milestones) m.toJson()],
        'projects': [for (final p in projects) p.toJson()],
        'tasks': [for (final t in tasks) t.toJson()],
        'scheduledActivities': [for (final a in activities) a.toJson()],
        'habits': [for (final h in habits) h.toJson()],
        'habitCheckIns': [for (final ci in habitCheckIns) ci.toJson()],
        'focusSessions': [for (final fs in focusSessions) fs.toJson()],
        'reminders': [for (final r in reminders) r.toJson()],
      };
    });

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<void> importJson(String rawJson) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException catch (e) {
      throw BackupFormatException('Invalid JSON: ${e.message}');
    }

    if (decoded is! Map<String, dynamic>) {
      throw const BackupFormatException('Backup root must be a JSON object.');
    }
    final Map<String, dynamic> root = decoded;

    if (root['app'] != appIdentifier) {
      throw const BackupFormatException('Not a valid Wain backup file.');
    }

    final schemaVersion = root['schemaVersion'];
    if (schemaVersion is! int ||
        schemaVersion < 1 ||
        schemaVersion > currentSchemaVersion) {
      throw BackupFormatException(
        'Unsupported backup schema version: $schemaVersion.',
      );
    }

    final profileMap = root['profile'];
    if (profileMap is! Map<String, dynamic>) {
      throw const BackupFormatException('Backup is missing profile data.');
    }

    final profileId = _requireNonEmptyString(profileMap['id'], 'profile.id');
    final displayName = _requireNonEmptyString(
      profileMap['displayName'],
      'profile.displayName',
    );
    final email = profileMap['email'] as String?;
    final avatarKey = (profileMap['avatarKey'] as String?) ?? 'default';
    final accountMode = profileMap['accountMode'] == 'cloudLinked'
        ? 'cloudLinked'
        : 'offlineOnly';
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final profileCreatedAt = (profileMap['createdAt'] as int?) ?? now;
    final profileUpdatedAt = (profileMap['updatedAt'] as int?) ?? now;
    final profileVersion = (profileMap['version'] as int?) ?? 1;

    final prefsMap = root['preferences'];
    if (prefsMap != null && prefsMap is! Map<String, dynamic>) {
      throw const BackupFormatException('Invalid preferences format.');
    }

    await _db.transaction(() async {
      await _db.delete(_db.syncOperations).go();
      await _db.delete(_db.syncMetadata).go();
      await _db.delete(_db.reminders).go();
      await _db.delete(_db.focusSessions).go();
      await _db.delete(_db.habitCheckIns).go();
      await _db.delete(_db.habits).go();
      await _db.delete(_db.scheduledActivities).go();
      await _db.delete(_db.tasks).go();
      await _db.delete(_db.projects).go();
      await _db.delete(_db.milestones).go();
      await _db.delete(_db.goals).go();
      await _db.delete(_db.categories).go();
      await _db.delete(_db.userPreferences).go();
      await _db.delete(_db.userProfiles).go();

      await _db
          .into(_db.userProfiles)
          .insert(
            UserProfilesCompanion.insert(
              id: profileId,
              displayName: displayName,
              email: Value(
                email?.trim().isEmpty == true ? null : email?.trim(),
              ),
              avatarKey: Value(avatarKey),
              accountMode: Value(accountMode),
              pinEnabled: const Value(false),
              createdAt: profileCreatedAt,
              updatedAt: profileUpdatedAt,
              version: Value(profileVersion),
            ),
          );

      if (prefsMap is Map<String, dynamic>) {
        final prefId = _requireNonEmptyString(prefsMap['id'], 'preferences.id');
        final rawTheme = prefsMap['themeMode'] as String? ?? 'system';
        final validTheme = const {'system', 'light', 'dark'}.contains(rawTheme)
            ? rawTheme
            : 'system';
        final weekStart = prefsMap['weekStartDay'] as int? ?? DateTime.monday;
        if (weekStart < DateTime.monday || weekStart > DateTime.sunday) {
          throw const BackupFormatException(
            'preferences.weekStartDay must be between 1 and 7.',
          );
        }

        await _db
            .into(_db.userPreferences)
            .insert(
              UserPreferencesCompanion.insert(
                id: prefId,
                userId: profileId,
                themeMode: Value(validTheme),
                accentColorHex: Value(
                  (prefsMap['accentColorHex'] as String?) ?? '#4F46E5',
                ),
                use24hClock: Value(prefsMap['use24hClock'] as bool? ?? false),
                weekStartDay: Value(weekStart),
                quietHoursStart: Value(prefsMap['quietHoursStart'] as int?),
                quietHoursEnd: Value(prefsMap['quietHoursEnd'] as int?),
                createdAt: (prefsMap['createdAt'] as int?) ?? now,
                updatedAt: (prefsMap['updatedAt'] as int?) ?? now,
                version: Value((prefsMap['version'] as int?) ?? 1),
              ),
            );
      }

      if (schemaVersion >= 2) {
        await _restoreRows(
          root['categories'],
          (row) => _db.into(_db.categories).insert(Category.fromJson(row)),
        );
        await _restoreRows(
          root['goals'],
          (row) => _db.into(_db.goals).insert(Goal.fromJson(row)),
        );
        await _restoreRows(
          root['milestones'],
          (row) => _db.into(_db.milestones).insert(Milestone.fromJson(row)),
        );
        await _restoreRows(
          root['projects'],
          (row) => _db.into(_db.projects).insert(Project.fromJson(row)),
        );
        await _restoreRows(
          root['tasks'],
          (row) => _db.into(_db.tasks).insert(Task.fromJson(row)),
        );
        await _restoreRows(
          root['scheduledActivities'],
          (row) => _db
              .into(_db.scheduledActivities)
              .insert(ScheduledActivity.fromJson(row)),
        );
      }

      if (schemaVersion >= 3) {
        await _restoreRows(
          root['habits'],
          (row) => _db.into(_db.habits).insert(Habit.fromJson(row)),
        );
        await _restoreRows(
          root['habitCheckIns'],
          (row) =>
              _db.into(_db.habitCheckIns).insert(HabitCheckIn.fromJson(row)),
        );
        await _restoreRows(
          root['focusSessions'],
          (row) =>
              _db.into(_db.focusSessions).insert(FocusSession.fromJson(row)),
        );
      }

      if (schemaVersion >= 4) {
        await _restoreRows(
          root['reminders'],
          (row) => _db.into(_db.reminders).insert(Reminder.fromJson(row)),
        );
      }
    });
  }

  Future<void> _restoreRows(
    Object? rawList,
    Future<void> Function(Map<String, dynamic> row) insertRow,
  ) async {
    if (rawList == null) return;
    if (rawList is! List<dynamic>) {
      throw const BackupFormatException('Invalid table list in backup.');
    }
    for (final entry in rawList) {
      if (entry is! Map<String, dynamic>) {
        throw const BackupFormatException('Invalid table row in backup.');
      }
      await insertRow(entry);
    }
  }

  String _requireNonEmptyString(Object? value, String fieldName) {
    if (value is! String || value.trim().isEmpty) {
      throw BackupFormatException(
        'Missing or empty required field: $fieldName.',
      );
    }
    return value.trim();
  }
}
