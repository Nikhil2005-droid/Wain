import 'package:supabase_flutter/supabase_flutter.dart';

/// Authenticated cloud identity returned by [CloudSyncRemote].
class CloudAuthUser {
  const CloudAuthUser({required this.id, this.email});

  final String id;
  final String? email;
}

/// Exception thrown by cloud auth or sync transport operations.
class CloudSyncException implements Exception {
  const CloudSyncException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Remote backend abstraction for Supabase Auth and incremental table sync.
abstract interface class CloudSyncRemote {
  bool get isConfigured;
  CloudAuthUser? get currentUser;

  Future<CloudAuthUser> signIn({
    required String email,
    required String password,
  });

  Future<CloudAuthUser> signUp({
    required String email,
    required String password,
  });

  Future<void> signOut();

  Future<void> upsertRows({
    required String table,
    required List<Map<String, dynamic>> rows,
  });

  Future<List<Map<String, dynamic>>> fetchChangesSince({
    required String table,
    required String userId,
    required int sinceUpdatedAtMs,
  });
}

/// Live Supabase implementation using [SupabaseClient] + PostgREST + Auth.
class SupabaseCloudSyncRemote implements CloudSyncRemote {
  SupabaseCloudSyncRemote({required bool isConfigured, SupabaseClient? client})
    : _isConfigured = isConfigured,
      _clientOverride = client;

  final bool _isConfigured;
  final SupabaseClient? _clientOverride;

  @override
  bool get isConfigured => _isConfigured;

  SupabaseClient get _client {
    if (!_isConfigured) {
      throw const CloudSyncException(
        'Supabase is not configured. Pass SUPABASE_URL and SUPABASE_ANON_KEY via --dart-define.',
      );
    }
    return _clientOverride ?? Supabase.instance.client;
  }

  @override
  CloudAuthUser? get currentUser {
    if (!_isConfigured) return null;
    final user = _client.auth.currentUser;
    if (user == null) return null;
    return CloudAuthUser(id: user.id, email: user.email);
  }

  @override
  Future<CloudAuthUser> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final res = await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final user = res.user;
      if (user == null) {
        throw const CloudSyncException('Sign-in succeeded without user info.');
      }
      return CloudAuthUser(id: user.id, email: user.email);
    } on AuthException catch (e) {
      throw CloudSyncException(e.message);
    }
  }

  @override
  Future<CloudAuthUser> signUp({
    required String email,
    required String password,
  }) async {
    try {
      final res = await _client.auth.signUp(
        email: email.trim(),
        password: password,
      );
      final user = res.user;
      if (user == null || res.session == null) {
        throw const CloudSyncException(
          'Sign-up requires email confirmation before linking. Check your email, then sign in.',
        );
      }
      return CloudAuthUser(id: user.id, email: user.email);
    } on AuthException catch (e) {
      throw CloudSyncException(e.message);
    }
  }

  @override
  Future<void> signOut() async {
    if (!_isConfigured) return;
    await _client.auth.signOut();
  }

  @override
  Future<void> upsertRows({
    required String table,
    required List<Map<String, dynamic>> rows,
  }) async {
    if (rows.isEmpty) return;
    try {
      await _client.from(table).upsert(rows, onConflict: 'id');
    } on PostgrestException catch (e) {
      throw CloudSyncException('Sync push failed on $table: ${e.message}');
    }
  }

  @override
  Future<List<Map<String, dynamic>>> fetchChangesSince({
    required String table,
    required String userId,
    required int sinceUpdatedAtMs,
  }) async {
    try {
      const pageSize = 1000;
      final userCol = table == 'user_profiles' ? 'id' : 'user_id';
      final rowsById = <String, Map<String, dynamic>>{};
      var lastUpdatedAt = sinceUpdatedAtMs;
      String? lastId;

      while (true) {
        final baseQuery = _client.from(table).select().eq(userCol, userId);
        final filteredQuery = lastId == null
            // Replay the boundary timestamp: another device may commit a row
            // with the same millisecond after the previous pull completed.
            ? baseQuery.gte('updated_at', lastUpdatedAt)
            : baseQuery.or(
                'updated_at.gt.$lastUpdatedAt,and(updated_at.eq.$lastUpdatedAt,id.gt.$lastId)',
              );
        final data = await filteredQuery
            .order('updated_at', ascending: true)
            .order('id', ascending: true)
            .limit(pageSize);
        final batch = List<Map<String, dynamic>>.from(
          (data as List).map((e) => Map<String, dynamic>.from(e as Map)),
        );
        if (batch.isEmpty) break;
        for (final row in batch) {
          final id = row['id'] as String?;
          if (id != null) {
            rowsById.remove(id);
            rowsById[id] = row;
          }
        }
        final tail = batch.last;
        lastUpdatedAt = (tail['updated_at'] as int?) ?? lastUpdatedAt;
        lastId = tail['id'] as String?;
        if (batch.length < pageSize || lastId == null) break;
      }

      return rowsById.values.toList();
    } on PostgrestException catch (e) {
      throw CloudSyncException('Sync pull failed on $table: ${e.message}');
    }
  }
}

/// Deterministic in-memory cloud remote used for multi-device & offline sync tests.
class InMemoryCloudSyncRemote implements CloudSyncRemote {
  InMemoryCloudSyncRemote({this.configured = true});

  final bool configured;
  bool failNetwork = false;
  CloudAuthUser? _user;
  final Map<String, String> _passwords = {};
  final Map<String, String> _userIdsByEmail = {};
  final Map<String, Map<String, Map<String, dynamic>>> tables = {};

  @override
  bool get isConfigured => configured;

  @override
  CloudAuthUser? get currentUser => _user;

  @override
  Future<CloudAuthUser> signUp({
    required String email,
    required String password,
  }) async {
    final norm = email.trim().toLowerCase();
    if (_passwords.containsKey(norm)) {
      throw const CloudSyncException('Account already exists.');
    }
    final id = 'cloud-${_passwords.length + 1}';
    _passwords[norm] = password;
    _userIdsByEmail[norm] = id;
    _user = CloudAuthUser(id: id, email: norm);
    return _user!;
  }

  @override
  Future<CloudAuthUser> signIn({
    required String email,
    required String password,
  }) async {
    final norm = email.trim().toLowerCase();
    if (_passwords[norm] != password) {
      throw const CloudSyncException('Invalid email or password.');
    }
    _user = CloudAuthUser(id: _userIdsByEmail[norm]!, email: norm);
    return _user!;
  }

  @override
  Future<void> signOut() async {
    _user = null;
  }

  @override
  Future<void> upsertRows({
    required String table,
    required List<Map<String, dynamic>> rows,
  }) async {
    if (failNetwork) {
      throw const CloudSyncException('Simulated offline network error.');
    }
    final store = tables.putIfAbsent(table, () => {});
    for (final row in rows) {
      final id = row['id'] as String;
      store[id] = Map<String, dynamic>.from(row);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> fetchChangesSince({
    required String table,
    required String userId,
    required int sinceUpdatedAtMs,
  }) async {
    if (failNetwork) {
      throw const CloudSyncException('Simulated offline network error.');
    }
    final store = tables[table] ?? const {};
    final userCol = table == 'user_profiles' ? 'id' : 'user_id';
    final result =
        store.values
            .where(
              (row) =>
                  row[userCol] == userId &&
                  (row['updated_at'] as int) >= sinceUpdatedAtMs,
            )
            .map((row) => Map<String, dynamic>.from(row))
            .toList()
          ..sort(
            (a, b) =>
                (a['updated_at'] as int).compareTo(b['updated_at'] as int),
          );
    return result;
  }
}
