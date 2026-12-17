/// Shared helpers for sync-ready local records.
abstract final class SyncFields {
  static int nowUtcMs() => DateTime.now().toUtc().millisecondsSinceEpoch;

  static String upsertState(String accountMode) =>
      accountMode == 'cloudLinked' ? 'pendingUpsert' : 'localOnly';

  static String deleteState(String accountMode) =>
      accountMode == 'cloudLinked' ? 'pendingDelete' : 'localOnly';
}

/// Maps task priority integers (0..3) to labels used across Tasks & Today views.
abstract final class TaskPriority {
  static const int urgent = 0;
  static const int high = 1;
  static const int medium = 2;
  static const int low = 3;

  static String label(int value) => switch (value) {
    urgent => 'Urgent',
    high => 'High',
    medium => 'Medium',
    low => 'Low',
    _ => 'Medium',
  };
}
