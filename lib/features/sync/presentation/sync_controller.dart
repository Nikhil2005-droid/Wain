import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/local/database_provider.dart';
import '../../../data/remote/cloud_sync_remote.dart';
import '../../../data/remote/supabase_config.dart';
import '../../account/presentation/account_controller.dart';
import '../data/sync_engine.dart';

/// Controls whether debounced, lifecycle, and connectivity auto-sync runs.
final autoSyncEnabledProvider = Provider<bool>((ref) => true);

final supabaseConfigProvider = Provider<SupabaseConfig>((ref) {
  return SupabaseConfig.fromEnvironment();
});

final cloudSyncRemoteProvider = Provider<CloudSyncRemote>((ref) {
  final config = ref.watch(supabaseConfigProvider);
  return SupabaseCloudSyncRemote(isConfigured: config.isConfigured);
});

final syncEngineProvider = Provider<SyncEngine>((ref) {
  return SyncEngine(
    database: ref.watch(appDatabaseProvider),
    remote: ref.watch(cloudSyncRemoteProvider),
    secretStore: ref.watch(secretStoreProvider),
  );
});

@immutable
class SyncStatusState {
  const SyncStatusState({
    required this.isConfigured,
    required this.isCloudLinked,
    this.isSyncing = false,
    this.pendingCount = 0,
    this.lastSyncedAtUtcMs,
    this.lastError,
  });

  final bool isConfigured;
  final bool isCloudLinked;
  final bool isSyncing;
  final int pendingCount;
  final int? lastSyncedAtUtcMs;
  final String? lastError;

  String get badgeLabel {
    if (!isCloudLinked) return 'Offline';
    if (isSyncing) return 'Syncing';
    if (lastError != null) return 'Sync Error';
    if (pendingCount > 0) return 'Pending ($pendingCount)';
    return 'Synced';
  }

  SyncStatusState copyWith({
    bool? isConfigured,
    bool? isCloudLinked,
    bool? isSyncing,
    int? pendingCount,
    int? lastSyncedAtUtcMs,
    Object? lastError = _sentinel,
  }) {
    return SyncStatusState(
      isConfigured: isConfigured ?? this.isConfigured,
      isCloudLinked: isCloudLinked ?? this.isCloudLinked,
      isSyncing: isSyncing ?? this.isSyncing,
      pendingCount: pendingCount ?? this.pendingCount,
      lastSyncedAtUtcMs: lastSyncedAtUtcMs ?? this.lastSyncedAtUtcMs,
      lastError: identical(lastError, _sentinel)
          ? this.lastError
          : lastError as String?,
    );
  }
}

const Object _sentinel = Object();

class SyncController extends Notifier<SyncStatusState> {
  bool _operationInFlight = false;
  Timer? _debounceTimer;
  Timer? _pollTimer;
  StreamSubscription<int>? _pendingSub;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  bool _wasOffline = false;

  void _cancelListeners() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _pollTimer?.cancel();
    _pollTimer = null;
    _pendingSub?.cancel();
    _pendingSub = null;
    _connectivitySub?.cancel();
    _connectivitySub = null;
  }

  @override
  SyncStatusState build() {
    final remote = ref.watch(cloudSyncRemoteProvider);
    final userId = ref.watch(activeUserIdProvider);
    final autoSync = ref.watch(autoSyncEnabledProvider);
    final linked = ref.watch(
      accountControllerProvider.select(
        (s) => s.value?.account?.profile.accountMode == 'cloudLinked',
      ),
    );

    _cancelListeners();
    ref.onDispose(_cancelListeners);

    if (userId != null && linked) {
      Future.microtask(() => refreshStatus(userId: userId));

      if (autoSync && remote.isConfigured) {
        // Pull even when this device has no local edits, and retry transient
        // failures without requiring a connectivity change or an app restart.
        Future.microtask(() => syncNow(silent: true));
        _pollTimer = Timer.periodic(const Duration(minutes: 1), (_) {
          unawaited(syncNow(silent: true));
        });
        final engine = ref.read(syncEngineProvider);
        _pendingSub = engine.watchPendingChangeCount(userId).listen((count) {
          if (state.pendingCount != count) {
            state = state.copyWith(pendingCount: count);
          }
          if (count > 0 && !_operationInFlight) {
            _scheduleDebouncedSync();
          }
        }, onError: (_) {});

        try {
          _connectivitySub = Connectivity().onConnectivityChanged.listen((
            results,
          ) {
            final offline = results.every((r) => r == ConnectivityResult.none);
            if (offline) {
              _wasOffline = true;
            } else if (_wasOffline) {
              _wasOffline = false;
              unawaited(syncNow(silent: true));
            }
          }, onError: (_) {});
        } catch (_) {
          // Connectivity plugin may be unavailable in headless/test hosts.
        }
      }
    }

    return SyncStatusState(
      isConfigured: remote.isConfigured,
      isCloudLinked: linked,
    );
  }

  void _scheduleDebouncedSync() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(seconds: 3), () {
      if (state.isCloudLinked && state.isConfigured && !_operationInFlight) {
        unawaited(syncNow(silent: true));
      }
    });
  }

  /// Called by `WainApp`'s `AppLifecycleListener` for automatic resume/close sync.
  void onAppLifecycleChanged(AppLifecycleState lifecycleState) {
    if (!ref.read(autoSyncEnabledProvider) ||
        !state.isCloudLinked ||
        !state.isConfigured) {
      return;
    }

    switch (lifecycleState) {
      case AppLifecycleState.resumed:
        unawaited(syncNow(silent: true));
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _debounceTimer?.cancel();
        _debounceTimer = null;
        if (state.pendingCount > 0 || !_operationInFlight) {
          unawaited(syncNow(silent: true));
        }
      case AppLifecycleState.hidden:
        break;
    }
  }

  Future<void> refreshStatus({String? userId}) async {
    final uid = userId ?? ref.read(activeUserIdProvider);
    if (uid == null) return;
    final engine = ref.read(syncEngineProvider);
    final pending = await engine.countPendingChanges(uid);
    final lastSynced = await engine.getLastSyncedAtMs(uid);
    state = state.copyWith(
      pendingCount: pending,
      lastSyncedAtUtcMs: lastSynced,
    );
  }

  Future<void> connectWithEmail({
    required String email,
    required String password,
    required bool isSignUp,
  }) async {
    final current = ref.read(accountControllerProvider).value?.account;
    if (current == null || _operationInFlight || state.isSyncing) return;

    _operationInFlight = true;
    final remote = ref.read(cloudSyncRemoteProvider);
    final engine = ref.read(syncEngineProvider);
    state = state.copyWith(isSyncing: true, lastError: null);

    try {
      final cloudUser = isSignUp
          ? await remote.signUp(email: email, password: password)
          : await remote.signIn(email: email, password: password);

      final result = await engine.linkLocalAccountToCloud(
        localUserId: current.profile.id,
        cloudUser: cloudUser,
      );

      final pending = await engine.countPendingChanges(cloudUser.id);
      await ref.read(accountControllerProvider.notifier).reloadSession();
      state = SyncStatusState(
        isConfigured: remote.isConfigured,
        isCloudLinked: true,
        isSyncing: false,
        pendingCount: pending,
        lastSyncedAtUtcMs: result.syncedAtUtcMs,
      );
    } on CloudSyncException catch (e) {
      // Linking commits the local ownership migration before attempting the
      // network. Reflect that migration even if the initial sync is offline.
      await ref.read(accountControllerProvider.notifier).reloadSession();
      state = state.copyWith(isSyncing: false, lastError: e.message);
      rethrow;
    } catch (e) {
      await ref.read(accountControllerProvider.notifier).reloadSession();
      state = state.copyWith(isSyncing: false, lastError: '$e');
      rethrow;
    } finally {
      _operationInFlight = false;
      if (state.isSyncing) {
        state = state.copyWith(isSyncing: false);
      }
    }
  }

  /// Authenticates during first-launch onboarding, pulls any existing cloud
  /// workspace first, and creates a cloud-linked profile only if none exists.
  Future<void> signInAndInitializeFromOnboarding({
    required String email,
    required String password,
    required bool isSignUp,
    required String displayName,
    required ThemeMode themeMode,
    required bool use24hClock,
    required int weekStartDay,
  }) async {
    if (_operationInFlight || state.isSyncing) return;

    _operationInFlight = true;
    final remote = ref.read(cloudSyncRemoteProvider);
    final engine = ref.read(syncEngineProvider);
    state = state.copyWith(isSyncing: true, lastError: null);

    try {
      final cloudUser = isSignUp
          ? await remote.signUp(email: email, password: password)
          : await remote.signIn(email: email, password: password);

      // Pull any existing cloud workspace before creating a new local profile.
      await engine.syncNow(userId: cloudUser.id);
      final accountRepo = ref.read(accountRepositoryProvider);
      final existing = await accountRepo.loadActiveAccount();

      if (existing == null) {
        final fallbackName = displayName.trim().isNotEmpty
            ? displayName.trim()
            : (cloudUser.email?.split('@').first ?? 'Wain User');
        final created = await accountRepo.createLocalAccount(
          displayName: fallbackName,
          email: cloudUser.email ?? email,
          themeMode: themeMode,
          use24hClock: use24hClock,
          weekStartDay: weekStartDay,
        );
        await engine.linkLocalAccountToCloud(
          localUserId: created.profile.id,
          cloudUser: cloudUser,
        );
      }

      final pending = await engine.countPendingChanges(cloudUser.id);
      final lastSynced = await engine.getLastSyncedAtMs(cloudUser.id);
      await ref.read(accountControllerProvider.notifier).reloadSession();
      state = SyncStatusState(
        isConfigured: remote.isConfigured,
        isCloudLinked: true,
        isSyncing: false,
        pendingCount: pending,
        lastSyncedAtUtcMs: lastSynced,
      );
    } on CloudSyncException catch (e) {
      state = state.copyWith(isSyncing: false, lastError: e.message);
      rethrow;
    } catch (e) {
      state = state.copyWith(isSyncing: false, lastError: '$e');
      rethrow;
    } finally {
      _operationInFlight = false;
      if (state.isSyncing) {
        state = state.copyWith(isSyncing: false);
      }
    }
  }

  Future<void> syncNow({bool silent = false}) async {
    final uid = ref.read(activeUserIdProvider);
    if (uid == null ||
        !state.isCloudLinked ||
        _operationInFlight ||
        state.isSyncing) {
      return;
    }

    _debounceTimer?.cancel();
    _debounceTimer = null;
    _operationInFlight = true;
    final engine = ref.read(syncEngineProvider);
    if (!silent) {
      state = state.copyWith(isSyncing: true, lastError: null);
    }

    try {
      final result = await engine.syncNow(userId: uid);
      final pending = await engine.countPendingChanges(uid);
      await ref.read(accountControllerProvider.notifier).reloadSession();
      state = state.copyWith(
        isSyncing: false,
        pendingCount: pending,
        lastSyncedAtUtcMs: result.syncedAtUtcMs,
        lastError: null,
      );
    } on CloudSyncException catch (e) {
      var pending = state.pendingCount;
      try {
        pending = await engine.countPendingChanges(uid);
      } catch (_) {}
      state = state.copyWith(
        isSyncing: false,
        pendingCount: pending,
        lastError: e.message,
      );
    } catch (e) {
      state = state.copyWith(isSyncing: false, lastError: '$e');
    } finally {
      _operationInFlight = false;
      if (state.isSyncing) {
        state = state.copyWith(isSyncing: false);
      }
    }
  }

  Future<void> switchToOfflineOnly() async {
    final uid = ref.read(activeUserIdProvider);
    if (uid == null || _operationInFlight || state.isSyncing) return;

    _cancelListeners();
    _operationInFlight = true;
    state = state.copyWith(isSyncing: true, lastError: null);

    try {
      await ref.read(syncEngineProvider).switchToOfflineOnly(uid);
      await ref.read(accountControllerProvider.notifier).reloadSession();
      state = SyncStatusState(
        isConfigured: ref.read(cloudSyncRemoteProvider).isConfigured,
        isCloudLinked: false,
      );
    } on CloudSyncException catch (e) {
      state = state.copyWith(isSyncing: false, lastError: e.message);
    } catch (e) {
      state = state.copyWith(isSyncing: false, lastError: '$e');
    } finally {
      _operationInFlight = false;
      if (state.isSyncing) {
        state = state.copyWith(isSyncing: false);
      }
    }
  }
}

final syncControllerProvider =
    NotifierProvider<SyncController, SyncStatusState>(SyncController.new);
