import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// Provides the singleton local-first Drift database and closes it on dispose.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Exposes a lightweight startup check confirming local SQLite readiness.
final databaseHealthProvider = FutureProvider<bool>((ref) {
  return ref.watch(appDatabaseProvider).healthCheck();
});
