import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/theme_controller.dart';
import '../../../core/services/workspace_backup_service.dart';
import '../../../data/local/database_provider.dart';
import '../data/account_repository.dart';
import '../data/pin_service.dart';

enum AccountGateStatus { needsOnboarding, locked, ready }

@immutable
class AccountSessionState {
  const AccountSessionState({required this.status, this.account});

  const AccountSessionState.needsOnboarding()
    : status = AccountGateStatus.needsOnboarding,
      account = null;

  const AccountSessionState.locked(ActiveAccountData this.account)
    : status = AccountGateStatus.locked;

  const AccountSessionState.ready(ActiveAccountData this.account)
    : status = AccountGateStatus.ready;

  final AccountGateStatus status;
  final ActiveAccountData? account;
}

final secretStoreProvider = Provider<KeyValueSecretStore>((ref) {
  return const SecureSecretStore();
});

final pinServiceProvider = Provider<PinService>((ref) {
  return PinService(ref.watch(secretStoreProvider));
});

final accountRepositoryProvider = Provider<AccountRepository>((ref) {
  return AccountRepository(
    database: ref.watch(appDatabaseProvider),
    pinService: ref.watch(pinServiceProvider),
  );
});

final workspaceBackupServiceProvider = Provider<WorkspaceBackupService>((ref) {
  return WorkspaceBackupService(ref.watch(appDatabaseProvider));
});

class AccountController extends AsyncNotifier<AccountSessionState> {
  Future<void> _preferenceWriteQueue = Future<void>.value();

  @override
  Future<AccountSessionState> build() async {
    final repo = ref.watch(accountRepositoryProvider);
    final active = await repo.loadActiveAccount();
    if (active == null) {
      return const AccountSessionState.needsOnboarding();
    }

    _syncTheme(active.preferences.themeMode);

    if (active.profile.pinEnabled) {
      return AccountSessionState.locked(active);
    }
    return AccountSessionState.ready(active);
  }

  Future<void> completeOnboarding({
    required String displayName,
    String? email,
    required ThemeMode themeMode,
    required bool use24hClock,
    required int weekStartDay,
    String? pin,
  }) async {
    final repo = ref.read(accountRepositoryProvider);
    final created = await repo.createLocalAccount(
      displayName: displayName,
      email: email,
      themeMode: themeMode,
      use24hClock: use24hClock,
      weekStartDay: weekStartDay,
      pin: pin,
    );
    _syncTheme(created.preferences.themeMode);
    state = AsyncData(AccountSessionState.ready(created));
  }

  Future<bool> unlockWithPin(String pin) async {
    final current = state.value?.account;
    if (current == null) return false;

    final valid = await ref
        .read(accountRepositoryProvider)
        .verifyPin(userId: current.profile.id, pin: pin);
    if (!valid) return false;

    state = AsyncData(AccountSessionState.ready(current));
    return true;
  }

  Future<void> updateProfile({
    required String displayName,
    String? email,
  }) async {
    final current = state.value?.account;
    if (current == null) return;

    final updated = await ref
        .read(accountRepositoryProvider)
        .updateProfile(
          userId: current.profile.id,
          displayName: displayName,
          email: email,
        );
    state = AsyncData(AccountSessionState.ready(updated));
  }

  Future<void> updatePreferences({
    ThemeMode? themeMode,
    bool? use24hClock,
    int? weekStartDay,
    int? quietHoursStart,
    int? quietHoursEnd,
    bool clearQuietHours = false,
  }) {
    final targetUserId = state.value?.account?.profile.id;
    final previousThemeMode = ref.read(themeModeProvider);
    if (themeMode != null) {
      ref.read(themeModeProvider.notifier).setThemeMode(themeMode);
    }

    final run = _preferenceWriteQueue.then((_) async {
      final current = state.value?.account;
      if (current == null ||
          (targetUserId != null && current.profile.id != targetUserId)) {
        return;
      }

      try {
        final updated = await ref
            .read(accountRepositoryProvider)
            .updatePreferences(
              userId: current.profile.id,
              themeMode: themeMode,
              use24hClock: use24hClock,
              weekStartDay: weekStartDay,
              quietHoursStart: quietHoursStart,
              quietHoursEnd: quietHoursEnd,
              clearQuietHours: clearQuietHours,
            );
        _syncTheme(updated.preferences.themeMode);
        state = AsyncData(AccountSessionState.ready(updated));
      } catch (_) {
        if (themeMode != null) {
          ref.read(themeModeProvider.notifier).setThemeMode(previousThemeMode);
        }
        rethrow;
      }
    });
    _preferenceWriteQueue = run.catchError((_) {});
    return run;
  }

  Future<void> enablePin(String pin) async {
    final current = state.value?.account;
    if (current == null) return;

    final updated = await ref
        .read(accountRepositoryProvider)
        .setPinLock(userId: current.profile.id, pin: pin);
    state = AsyncData(AccountSessionState.ready(updated));
  }

  Future<void> disablePin() async {
    final current = state.value?.account;
    if (current == null) return;

    final updated = await ref
        .read(accountRepositoryProvider)
        .disablePinLock(userId: current.profile.id);
    state = AsyncData(AccountSessionState.ready(updated));
  }

  Future<String> exportBackup() {
    return ref.read(workspaceBackupServiceProvider).exportJson();
  }

  Future<void> importBackup(String rawJson) {
    final run = _preferenceWriteQueue.then((_) async {
      await ref.read(workspaceBackupServiceProvider).importJson(rawJson);
      await reloadSession();
    });
    _preferenceWriteQueue = run.catchError((_) {});
    return run;
  }

  /// Reloads the active account and preferences from local Drift storage.
  Future<void> reloadSession() async {
    final wasLocked = state.value?.status == AccountGateStatus.locked;
    final reloaded = await ref
        .read(accountRepositoryProvider)
        .loadActiveAccount();
    if (reloaded == null) {
      state = const AsyncData(AccountSessionState.needsOnboarding());
      return;
    }
    _syncTheme(reloaded.preferences.themeMode);
    state = AsyncData(
      wasLocked && reloaded.profile.pinEnabled
          ? AccountSessionState.locked(reloaded)
          : AccountSessionState.ready(reloaded),
    );
  }

  void _syncTheme(String storageThemeMode) {
    ref
        .read(themeModeProvider.notifier)
        .setThemeMode(AccountRepository.themeModeFromStorage(storageThemeMode));
  }
}

final accountControllerProvider =
    AsyncNotifierProvider<AccountController, AccountSessionState>(
      AccountController.new,
    );

/// Exposes only the active user ID so preference updates don't reset DB streams.
final activeUserIdProvider = Provider<String?>((ref) {
  return ref.watch(
    accountControllerProvider.select((s) => s.value?.account?.profile.id),
  );
});
