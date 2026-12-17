/// Deterministic conflict resolution & row-casing mappers for Supabase sync.
enum ConflictWinner { local, remote }

class SyncRecordMetadata {
  const SyncRecordMetadata({
    required this.updatedAt,
    required this.version,
    required this.deletedAt,
  });

  final int updatedAt;
  final int version;
  final int? deletedAt;
}

/// Resolves conflicts deterministically between a local record and remote row.
///
/// Rules:
/// 1. Newer UTC `updatedAt` wins (preserving tombstones so deleted items don't resurrect).
/// 2. On identical `updatedAt`, higher `version` wins.
/// 3. On identical `updatedAt` and `version`, deleted tombstone wins over active.
ConflictWinner resolveSyncConflict({
  required SyncRecordMetadata local,
  required SyncRecordMetadata remote,
}) {
  if (remote.updatedAt != local.updatedAt) {
    return remote.updatedAt > local.updatedAt
        ? ConflictWinner.remote
        : ConflictWinner.local;
  }
  if (remote.version != local.version) {
    return remote.version > local.version
        ? ConflictWinner.remote
        : ConflictWinner.local;
  }
  if (remote.deletedAt != null && local.deletedAt == null) {
    return ConflictWinner.remote;
  }
  return ConflictWinner.local;
}

const Map<String, String> _camelToSnakeOverrides = {
  'use24hClock': 'use_24h_clock',
};

const Map<String, String> _snakeToCamelOverrides = {
  'use_24h_clock': 'use24hClock',
};

/// Converts a Drift `toJson()` map (camelCase) into a Supabase row (snake_case),
/// stripping local-only fields such as `syncState`.
Map<String, dynamic> driftJsonToRemoteRow(Map<String, dynamic> json) {
  final out = <String, dynamic>{};
  for (final entry in json.entries) {
    if (entry.key == 'syncState') continue;
    out[_toSnakeCase(entry.key)] = entry.value;
  }
  return out;
}

/// Converts a Supabase Postgres row (snake_case) back into Drift `fromJson()` format.
Map<String, dynamic> remoteRowToDriftJson(
  Map<String, dynamic> row, {
  String syncState = 'synced',
}) {
  final out = <String, dynamic>{};
  for (final entry in row.entries) {
    out[_toCamelCase(entry.key)] = entry.value;
  }
  out['syncState'] = syncState;
  return out;
}

String _toSnakeCase(String input) {
  final override = _camelToSnakeOverrides[input];
  if (override != null) return override;
  return input.replaceAllMapped(
    RegExp(r'([a-z0-9])([A-Z])'),
    (m) => '${m[1]}_${m[2]!.toLowerCase()}',
  );
}

String _toCamelCase(String input) {
  final override = _snakeToCamelOverrides[input];
  if (override != null) return override;
  return input.replaceAllMapped(
    RegExp(r'_([a-z0-9])'),
    (m) => m[1]!.toUpperCase(),
  );
}
