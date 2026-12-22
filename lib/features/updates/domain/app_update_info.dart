import 'package:flutter/foundation.dart';

enum AppUpdateStatus { upToDate, optionalUpdate, forceUpdate }

@immutable
class AppReleaseInfo {
  const AppReleaseInfo({
    required this.platform,
    required this.latestVersion,
    required this.minSupportedVersion,
    required this.downloadUrl,
    this.releaseNotes,
  });

  factory AppReleaseInfo.fromMap(Map<String, dynamic> map) {
    return AppReleaseInfo(
      platform: (map['platform'] as String?) ?? 'android',
      latestVersion: (map['latest_version'] as String?) ?? '0.0.0',
      minSupportedVersion: (map['min_supported_version'] as String?) ?? '0.0.0',
      downloadUrl: (map['download_url'] as String?) ?? '',
      releaseNotes: map['release_notes'] as String?,
    );
  }

  final String platform;
  final String latestVersion;
  final String minSupportedVersion;
  final String downloadUrl;
  final String? releaseNotes;
}

@immutable
class AppUpdateResult {
  const AppUpdateResult({
    required this.status,
    required this.currentVersion,
    required this.release,
  });

  final AppUpdateStatus status;
  final String currentVersion;
  final AppReleaseInfo release;

  bool get hasUpdate => status != AppUpdateStatus.upToDate;
}

/// Compares semantic versions (`major.minor.patch`, ignoring `+build` or leading `v`).
/// Returns `-1` if [a] < [b], `0` if equal/unparseable, `1` if [a] > [b].
int compareSemver(String a, String b) {
  final pa = _parseSemverParts(a);
  final pb = _parseSemverParts(b);
  if (pa == null || pb == null) return 0;

  for (var i = 0; i < 3; i++) {
    if (pa[i] != pb[i]) return pa[i] < pb[i] ? -1 : 1;
  }
  return 0;
}

List<int>? _parseSemverParts(String raw) {
  var cleaned = raw.trim();
  if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
    cleaned = cleaned.substring(1);
  }
  final core = cleaned.split('+').first.split('-').first;
  final segments = core.split('.');
  if (segments.isEmpty) return null;

  final parts = <int>[];
  for (var i = 0; i < 3; i++) {
    if (i < segments.length) {
      final parsed = int.tryParse(segments[i]);
      if (parsed == null || parsed < 0) return null;
      parts.add(parsed);
    } else {
      parts.add(0);
    }
  }
  return parts;
}

/// Evaluates whether [currentVersion] requires an optional or mandatory update.
AppUpdateResult evaluateAppUpdate({
  required String currentVersion,
  required AppReleaseInfo release,
}) {
  if (compareSemver(currentVersion, release.minSupportedVersion) < 0) {
    return AppUpdateResult(
      status: AppUpdateStatus.forceUpdate,
      currentVersion: currentVersion,
      release: release,
    );
  }
  if (compareSemver(currentVersion, release.latestVersion) < 0) {
    return AppUpdateResult(
      status: AppUpdateStatus.optionalUpdate,
      currentVersion: currentVersion,
      release: release,
    );
  }
  return AppUpdateResult(
    status: AppUpdateStatus.upToDate,
    currentVersion: currentVersion,
    release: release,
  );
}
