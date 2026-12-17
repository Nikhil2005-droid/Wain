import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/local/database_provider.dart';
import '../../../data/remote/cloud_sync_remote.dart';
import '../../../data/remote/supabase_config.dart';
import '../../account/presentation/account_controller.dart';
import '../data/sync_engine.dart';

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

  @override
  SyncStatusState build() {
    final remote = ref.watch(cloudSyncRemoteProvider);
    final userId = ref.watch(activeUserIdProvider);
    final linked = ref.watch(
      accountControllerProvider.select(
        (s) => s.value?.account?.profile.accountMode == 'cloudLinked',
      ),
    );

    if (userId != null && linked) {
      Future.microtask(() => refreshStatus(userId: userId));
    }

    return SyncStatusState(
      isConfigured: remote.isConfigured,
      isCloudLinked: linked,
    );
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

  Future<void> syncNow() async {
    final uid = ref.read(activeUserIdProvider);
    if (uid == null ||
        !state.isCloudLinked ||
        _operationInFlight ||
        state.isSyncing) {
      return;
    }

    _operationInFlight = true;
    final engine = ref.read(syncEngineProvider);
    state = state.copyWith(isSyncing: true, lastError: null);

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
