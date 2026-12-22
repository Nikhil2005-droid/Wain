import 'package:drift/drift.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../data/local/app_database.dart';
import 'pin_service.dart';

/// Snapshot of the single active local account and its preferences.
@immutable
class ActiveAccountData {
  const ActiveAccountData({required this.profile, required this.preferences});

  final UserProfile profile;
  final UserPreference preferences;
}

/// Manages local user profile, routine preferences, and optional PIN lock state.
class AccountRepository {
  AccountRepository({
    required AppDatabase database,
    required PinService pinService,
    Uuid uuid = const Uuid(),
  }) : _db = database,
       _pinService = pinService,
       _uuid = uuid;

  final AppDatabase _db;
  final PinService _pinService;
  final Uuid _uuid;

  Future<ActiveAccountData?> loadActiveAccount() async {
    final profile =
        await (_db.select(_db.userProfiles)
              ..where((t) => t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)])
              ..limit(1))
            .getSingleOrNull();

    if (profile == null) return null;

    var prefs =
        await (_db.select(_db.userPreferences)
              ..where((t) => t.userId.equals(profile.id) & t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])
              ..limit(1))
            .getSingleOrNull();

    if (prefs == null) {
      final now = _nowUtcMs();
      final prefId = _uuid.v4();
      await _db
          .into(_db.userPreferences)
          .insert(
            UserPreferencesCompanion.insert(
              id: prefId,
              userId: profile.id,
              createdAt: now,
              updatedAt: now,
            ),
          );
      prefs = await (_db.select(
        _db.userPreferences,
      )..where((t) => t.id.equals(prefId))).getSingle();
    }

    return ActiveAccountData(profile: profile, preferences: prefs);
  }

  Future<ActiveAccountData> createLocalAccount({
    required String displayName,
    String? email,
    required ThemeMode themeMode,
    required bool use24hClock,
    required int weekStartDay,
    String? pin,
  }) async {
    final trimmedName = displayName.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(
        displayName,
        'displayName',
        'Name is required.',
      );
    }

    final normalizedEmail = _normalizeOptionalEmail(email);
    final userId = _uuid.v4();
    final prefId = _uuid.v4();
    final now = _nowUtcMs();
    final enablePin = pin != null && pin.isNotEmpty;

    if (enablePin) {
      await _pinService.setPin(userId, pin);
    }

    try {
      await _db.transaction(() async {
        await _db
            .into(_db.userProfiles)
            .insert(
              UserProfilesCompanion.insert(
                id: userId,
                displayName: trimmedName,
                email: Value(normalizedEmail),
                pinEnabled: Value(enablePin),
                createdAt: now,
                updatedAt: now,
              ),
            );

        await _db
            .into(_db.userPreferences)
            .insert(
              UserPreferencesCompanion.insert(
                id: prefId,
                userId: userId,
                themeMode: Value(themeModeToStorage(themeMode)),
                use24hClock: Value(use24hClock),
                weekStartDay: Value(weekStartDay),
                createdAt: now,
                updatedAt: now,
              ),
            );
      });
    } catch (_) {
      if (enablePin) {
        await _pinService.clearPin(userId);
      }
      rethrow;
    }

    final created = await loadActiveAccount();
    if (created == null) {
      throw StateError('Created account could not be reloaded.');
    }
    return created;
  }

  Future<ActiveAccountData> updateProfile({
    required String userId,
    required String displayName,
    String? email,
  }) async {
    final trimmedName = displayName.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(
        displayName,
        'displayName',
        'Name is required.',
      );
    }

    final existing = await (_db.select(
      _db.userProfiles,
    )..where((t) => t.id.equals(userId))).getSingle();

    final now = _nowUtcMs();
    final nextSync = existing.accountMode == 'cloudLinked'
        ? 'pendingUpsert'
        : 'localOnly';

    await (_db.update(
      _db.userProfiles,
    )..where((t) => t.id.equals(userId))).write(
      UserProfilesCompanion(
        displayName: Value(trimmedName),
        email: Value(_normalizeOptionalEmail(email)),
        updatedAt: Value(now),
        version: Value(existing.version + 1),
        syncState: Value(nextSync),
      ),
    );

    final updated = await loadActiveAccount();
    if (updated == null) {
      throw StateError('Updated account could not be reloaded.');
    }
    return updated;
  }

  Future<ActiveAccountData> updatePreferences({
    required String userId,
    ThemeMode? themeMode,
    bool? use24hClock,
    int? weekStartDay,
    int? quietHoursStart,
    int? quietHoursEnd,
    bool clearQuietHours = false,
  }) async {
    await _db.transaction(() async {
      final profile = await (_db.select(
        _db.userProfiles,
      )..where((t) => t.id.equals(userId))).getSingle();

      final activePrefs =
          await (_db.select(_db.userPreferences)
                ..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())
                ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
              .get();

      final now = _nowUtcMs();
      final nextSync = profile.accountMode == 'cloudLinked'
          ? 'pendingUpsert'
          : 'localOnly';
      final deleteSync = profile.accountMode == 'cloudLinked'
          ? 'pendingDelete'
          : 'localOnly';

      if (activePrefs.isEmpty) {
        await _db
            .into(_db.userPreferences)
            .insert(
              UserPreferencesCompanion.insert(
                id: _uuid.v4(),
                userId: userId,
                themeMode: themeMode != null
                    ? Value(themeModeToStorage(themeMode))
                    : const Value.absent(),
                use24hClock: use24hClock != null
                    ? Value(use24hClock)
                    : const Value.absent(),
                weekStartDay: weekStartDay != null
                    ? Value(weekStartDay)
                    : const Value.absent(),
                quietHoursStart: clearQuietHours
                    ? const Value(null)
                    : (quietHoursStart != null
                          ? Value(quietHoursStart)
                          : const Value.absent()),
                quietHoursEnd: clearQuietHours
                    ? const Value(null)
                    : (quietHoursEnd != null
                          ? Value(quietHoursEnd)
                          : const Value.absent()),
                createdAt: now,
                updatedAt: now,
                syncState: Value(nextSync),
              ),
            );
        return;
      }

      final existing = activePrefs.first;

      // Clean up any duplicate active preferences rows created before sync linking.
      if (activePrefs.length > 1) {
        for (final duplicate in activePrefs.skip(1)) {
          await (_db.update(
            _db.userPreferences,
          )..where((t) => t.id.equals(duplicate.id))).write(
            UserPreferencesCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
              version: Value(duplicate.version + 1),
              syncState: Value(deleteSync),
            ),
          );
        }
      }

      await (_db.update(
        _db.userPreferences,
      )..where((t) => t.id.equals(existing.id))).write(
        UserPreferencesCompanion(
          themeMode: themeMode != null
              ? Value(themeModeToStorage(themeMode))
              : const Value.absent(),
          use24hClock: use24hClock != null
              ? Value(use24hClock)
              : const Value.absent(),
          weekStartDay: weekStartDay != null
              ? Value(weekStartDay)
              : const Value.absent(),
          quietHoursStart: clearQuietHours
              ? const Value(null)
              : (quietHoursStart != null
                    ? Value(quietHoursStart)
                    : const Value.absent()),
          quietHoursEnd: clearQuietHours
              ? const Value(null)
              : (quietHoursEnd != null
                    ? Value(quietHoursEnd)
                    : const Value.absent()),
          updatedAt: Value(now),
          version: Value(existing.version + 1),
          syncState: Value(nextSync),
        ),
      );
    });

    final updated = await loadActiveAccount();
    if (updated == null) {
      throw StateError('Updated preferences could not be reloaded.');
    }
    return updated;
  }

  Future<ActiveAccountData> setPinLock({
    required String userId,
    required String pin,
  }) async {
    await _pinService.setPin(userId, pin);
    await _setPinEnabledColumn(userId: userId, enabled: true);
    final updated = await loadActiveAccount();
    if (updated == null) {
      throw StateError('Account could not be reloaded after enabling PIN.');
    }
    return updated;
  }

  Future<ActiveAccountData> disablePinLock({required String userId}) async {
    await _setPinEnabledColumn(userId: userId, enabled: false);
    try {
      await _pinService.clearPin(userId);
    } catch (_) {
      // Flag is already disabled so startup won't lock; digest cleanup can retry later.
    }
    final updated = await loadActiveAccount();
    if (updated == null) {
      throw StateError('Account could not be reloaded after disabling PIN.');
    }
    return updated;
  }

  Future<bool> verifyPin({required String userId, required String pin}) {
    return _pinService.verifyPin(userId, pin);
  }

  Future<void> _setPinEnabledColumn({
    required String userId,
    required bool enabled,
  }) async {
    await _db.transaction(() async {
      final existing = await (_db.select(
        _db.userProfiles,
      )..where((t) => t.id.equals(userId))).getSingle();
      final now = _nowUtcMs();

      await (_db.update(
        _db.userProfiles,
      )..where((t) => t.id.equals(userId))).write(
        UserProfilesCompanion(
          pinEnabled: Value(enabled),
          updatedAt: Value(now),
          version: Value(existing.version + 1),
        ),
      );
    });
  }

  String? _normalizeOptionalEmail(String? email) {
    final trimmed = email?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  int _nowUtcMs() => DateTime.now().toUtc().millisecondsSinceEpoch;

  static String themeModeToStorage(ThemeMode mode) => switch (mode) {
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
    ThemeMode.system => 'system',
  };

  static ThemeMode themeModeFromStorage(String raw) => switch (raw) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
}
